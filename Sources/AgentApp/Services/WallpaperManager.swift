import AppKit
import CoreGraphics
import ImageIO
import Foundation
import AgentCore

/// Reference-type wrapper around `CGImage` for storage in `NSCache`.
private final class CGImageCostBox: @unchecked Sendable {
    let cgImage: CGImage
    let byteCost: Int

    init(cgImage: CGImage) {
        self.cgImage = cgImage
        self.byteCost = cgImage.bytesPerRow * cgImage.height
    }
}

/// Actor-isolated wallpaper ingestion, decoding, and caching manager.
/// Enforces the <75MB process resident memory budget via decode-time downsampling and 15MB cache bounds.
@MainActor
public final class WallpaperManager {
    public static let shared = WallpaperManager()

    private let fileManager = FileManager.default
    private let wallpapersDirectory: URL
    private let thumbnailsDirectory: URL

    private let textureCache = NSCache<NSString, CGImageCostBox>()
    private let thumbnailCache = NSCache<NSString, NSImage>()

    private init() {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appendingPathComponent("AgentApp", isDirectory: true)
        let wallpapers = appDir.appendingPathComponent("Wallpapers", isDirectory: true)
        let thumbnails = wallpapers.appendingPathComponent("Thumbnails", isDirectory: true)

        self.wallpapersDirectory = wallpapers
        self.thumbnailsDirectory = thumbnails

        // Set strict 15MB memory ceiling on active decoded viewport textures
        textureCache.totalCostLimit = 15 * 1024 * 1024
        thumbnailCache.totalCostLimit = 5 * 1024 * 1024

        ensureDirectoriesExist()
    }

    private func ensureDirectoriesExist() {
        try? fileManager.createDirectory(at: wallpapersDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: thumbnailsDirectory, withIntermediateDirectories: true)
    }

    /// Concurrency-safe, non-isolated downsampling image decoder using ImageIO.
    /// Never decompresses native 4K/5K/8K bitmaps into memory.
    nonisolated public static func decodeDownsampledCGImage(from url: URL, maxPixelSize: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Imports a user wallpaper from an arbitrary local URL into Application Support.
    public func importWallpaper(from sourceURL: URL) async throws -> WallpaperItem {
        ensureDirectoriesExist()

        // 1. Enforce 50MB upper limit on disk file size
        let attributes = try fileManager.attributesOfItem(atPath: sourceURL.path)
        let fileSize = attributes[.size] as? Int64 ?? 0
        guard fileSize <= 50 * 1024 * 1024 else {
            throw NSError(domain: "WallpaperManager", code: 413, userInfo: [
                NSLocalizedDescriptionKey: "Wallpaper file size exceeds 50MB limit (\(fileSize / 1024 / 1024)MB)."
            ])
        }

        // 2. Validate image headers via CGImageSource
        guard let testSource = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              CGImageSourceGetCount(testSource) > 0 else {
            throw NSError(domain: "WallpaperManager", code: 415, userInfo: [
                NSLocalizedDescriptionKey: "Unsupported or corrupt image format."
            ])
        }

        // 3. Create unique UUID identifier and destination paths
        let id = UUID().uuidString
        var ext = sourceURL.pathExtension.lowercased()
        if ext.isEmpty { ext = "png" }
        let destFileURL = wallpapersDirectory.appendingPathComponent("\(id).\(ext)")
        let thumbFileURL = thumbnailsDirectory.appendingPathComponent("\(id).jpg")

        // 4. Copy original file to disk
        try fileManager.copyItem(at: sourceURL, to: destFileURL)

        // 5. Generate and persist 200x120 thumbnail (maxPixelSize: 240)
        if let thumbCG = Self.decodeDownsampledCGImage(from: destFileURL, maxPixelSize: 240) {
            let bitmapRep = NSBitmapImageRep(cgImage: thumbCG)
            if let jpegData = bitmapRep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) {
                try? jpegData.write(to: thumbFileURL, options: .atomic)
            }
            let nsImage = NSImage(cgImage: thumbCG, size: NSSize(width: thumbCG.width, height: thumbCG.height))
            thumbnailCache.setObject(nsImage, forKey: id as NSString)
        }

        // 6. Preload downsampled viewport texture (maxPixelSize: 1920) into NSCache
        if let viewportCG = Self.decodeDownsampledCGImage(from: destFileURL, maxPixelSize: 1920) {
            let box = CGImageCostBox(cgImage: viewportCG)
            textureCache.setObject(box, forKey: id as NSString, cost: box.byteCost)
        }

        let title = sourceURL.deletingPathExtension().lastPathComponent
        return WallpaperItem(
            id: id,
            title: title,
            fileURL: destFileURL,
            thumbnailURL: thumbFileURL,
            isDefault: false
        )
    }

    /// Loads the active wallpaper texture for rendering in PS2CosmicBackgroundView.
    public func loadWallpaperTexture(id: String?) async -> CGImage? {
        guard let id = id, !id.isEmpty else { return nil }

        // Check memory cache
        if let cached = textureCache.object(forKey: id as NSString) {
            return cached.cgImage
        }

        // Locate file on disk
        guard let fileURL = findWallpaperFile(for: id) else { return nil }

        // Decode downsampled texture off the main thread if needed
        let texture = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            WallpaperManager.decodeDownsampledCGImage(from: fileURL, maxPixelSize: 1920)
        }.value

        if let cgImage = texture {
            let box = CGImageCostBox(cgImage: cgImage)
            textureCache.setObject(box, forKey: id as NSString, cost: box.byteCost)
            return cgImage
        }

        return nil
    }

    /// Loads the thumbnail for a given wallpaper ID.
    public func loadThumbnail(id: String) async -> NSImage? {
        if let cached = thumbnailCache.object(forKey: id as NSString) {
            return cached
        }

        let thumbURL = thumbnailsDirectory.appendingPathComponent("\(id).jpg")
        if fileManager.fileExists(atPath: thumbURL.path),
           let thumbCG = Self.decodeDownsampledCGImage(from: thumbURL, maxPixelSize: 240) {
            let img = NSImage(cgImage: thumbCG, size: NSSize(width: thumbCG.width, height: thumbCG.height))
            thumbnailCache.setObject(img, forKey: id as NSString)
            return img
        }

        // Fallback: decode directly from original wallpaper file if thumbnail file missing
        if let origURL = findWallpaperFile(for: id),
           let thumbCG = Self.decodeDownsampledCGImage(from: origURL, maxPixelSize: 240) {
            let img = NSImage(cgImage: thumbCG, size: NSSize(width: thumbCG.width, height: thumbCG.height))
            thumbnailCache.setObject(img, forKey: id as NSString)
            return img
        }

        return nil
    }

    /// Deletes a wallpaper asset and its thumbnail, evicting both from RAM.
    public func deleteWallpaper(id: String) async throws {
        textureCache.removeObject(forKey: id as NSString)
        thumbnailCache.removeObject(forKey: id as NSString)

        if let fileURL = findWallpaperFile(for: id) {
            try? fileManager.removeItem(at: fileURL)
        }

        let thumbURL = thumbnailsDirectory.appendingPathComponent("\(id).jpg")
        if fileManager.fileExists(atPath: thumbURL.path) {
            try? fileManager.removeItem(at: thumbURL)
        }

        if ThemeState.shared.wallpaper.selectedWallpaperID == id {
            ThemeState.shared.wallpaper.selectedWallpaperID = nil
        }
    }

    /// Lists all imported wallpapers currently stored on disk.
    public func listWallpapers() async -> [WallpaperItem] {
        ensureDirectoriesExist()

        guard let contents = try? fileManager.contentsOfDirectory(
            at: wallpapersDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [WallpaperItem] = []
        for url in contents {
            if url.hasDirectoryPath || url.lastPathComponent == "Thumbnails" {
                continue
            }
            let id = url.deletingPathExtension().lastPathComponent
            let thumbURL = thumbnailsDirectory.appendingPathComponent("\(id).jpg")
            let title = url.deletingPathExtension().lastPathComponent

            items.append(
                WallpaperItem(
                    id: id,
                    title: title,
                    fileURL: url,
                    thumbnailURL: thumbURL,
                    isDefault: false
                )
            )
        }

        return items.sorted { $0.id < $1.id }
    }

    private func findWallpaperFile(for id: String) -> URL? {
        guard let files = try? fileManager.contentsOfDirectory(at: wallpapersDirectory, includingPropertiesForKeys: nil) else {
            return nil
        }
        return files.first { $0.deletingPathExtension().lastPathComponent == id && $0.lastPathComponent != "Thumbnails" }
    }
}
