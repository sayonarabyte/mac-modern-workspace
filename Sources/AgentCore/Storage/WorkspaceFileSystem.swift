import Foundation

/// Stateless, thread-safe service providing secure file operations anchored to a workspace root.
public final class WorkspaceFileSystem: Sendable {
    public let projectRootURL: URL

    public init(projectRootURL: URL) {
        self.projectRootURL = projectRootURL.resolvingSymlinksInPath().standardizedFileURL
    }

    /// Resolves and validates a relative path against workspace root boundaries.
    public func resolveSecureURL(for relativePath: String) throws -> URL {
        let cleanRelPath = (relativePath as NSString).standardizingPath
        if cleanRelPath.isEmpty || cleanRelPath == "." {
            return projectRootURL
        }

        let targetURL = projectRootURL.appendingPathComponent(cleanRelPath).standardizedFileURL
        let root = projectRootURL.resolvingSymlinksInPath().standardizedFileURL
        let ancestor = targetURL.deletingLastPathComponent().resolvingSymlinksInPath()

        let rootComponents = root.pathComponents.map { $0.lowercased() }
        let ancestorComponents = ancestor.pathComponents.map { $0.lowercased() }

        guard ancestorComponents.starts(with: rootComponents) else {
            throw FileSystemError.accessDenied("Ancestor escapes workspace boundary: \(relativePath)")
        }

        if FileManager.default.fileExists(atPath: targetURL.path) {
            let resolvedTarget = targetURL.resolvingSymlinksInPath()
            let targetComponents = resolvedTarget.pathComponents.map { $0.lowercased() }
            guard targetComponents.starts(with: rootComponents) else {
                throw FileSystemError.accessDenied("Symlink target escapes workspace boundary: \(relativePath)")
            }
        }

        return targetURL
    }

    /// Reads the complete text content of a file at the specified relative path.
    public func readFile(at relativePath: String) throws -> String {
        let targetURL = try resolveSecureURL(for: relativePath)
        guard FileManager.default.fileExists(atPath: targetURL.path) else {
            throw FileSystemError.fileNotFound("File not found at '\(relativePath)'")
        }
        do {
            return try String(contentsOf: targetURL, encoding: .utf8)
        } catch {
            throw FileSystemError.accessDenied("Failed to read '\(relativePath)': \(error.localizedDescription)")
        }
    }

    /// Creates a new file (when oldString is empty) or modifies an existing file via single-match replacement.
    public func editFile(at relativePath: String, oldString: String, newString: String) throws -> String {
        let targetURL = try resolveSecureURL(for: relativePath)
        let fileManager = FileManager.default

        // File creation protocol: oldString is empty
        if oldString.isEmpty {
            if fileManager.fileExists(atPath: targetURL.path) {
                throw FileSystemError.fileAlreadyExists("Cannot create '\(relativePath)': file already exists")
            }
            let parentDir = targetURL.deletingLastPathComponent()
            try fileManager.createDirectory(at: parentDir, withIntermediateDirectories: true)
            try newString.write(to: targetURL, atomically: true, encoding: .utf8)
            return "Created new file '\(relativePath)' (\(newString.utf8.count) bytes)."
        }

        // Single-match modification protocol: oldString must match exactly once
        guard fileManager.fileExists(atPath: targetURL.path) else {
            throw FileSystemError.fileNotFound("Cannot edit '\(relativePath)': file does not exist")
        }

        let existingContent = try String(contentsOf: targetURL, encoding: .utf8)

        // Count occurrences
        let occurrences = existingContent.components(separatedBy: oldString).count - 1
        if occurrences == 0 {
            throw FileSystemError.fileNotFound("Target string not found in '\(relativePath)'")
        }
        if occurrences > 1 {
            throw FileSystemError.ambiguousMatch("Target string matches \(occurrences) locations in '\(relativePath)'. Please provide more context to disambiguate.")
        }

        // Create backup in .agent/backups/
        try createBackup(for: targetURL)

        guard let matchRange = existingContent.range(of: oldString) else {
            throw FileSystemError.fileNotFound("Target string not found in '\(relativePath)'")
        }

        var updatedContent = existingContent
        updatedContent.replaceSubrange(matchRange, with: newString)
        try updatedContent.write(to: targetURL, atomically: true, encoding: .utf8)

        return "Successfully updated '\(relativePath)'."
    }

    /// Lists directory entries anchored to the workspace root.
    public func listFiles(at relativePath: String = "") throws -> [FileEntry] {
        let targetURL = try resolveSecureURL(for: relativePath)
        let fileManager = FileManager.default

        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: targetURL.path, isDirectory: &isDir), isDir.boolValue else {
            throw FileSystemError.fileNotFound("Directory not found at '\(relativePath)'")
        }

        let contents = try fileManager.contentsOfDirectory(
            at: targetURL,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )

        let rootPath = projectRootURL.path
        var entries: [FileEntry] = []

        for url in contents {
            let resourceValues = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            let isItemDir = resourceValues?.isDirectory ?? false
            let fileSize = Int64(resourceValues?.fileSize ?? 0)

            var itemRelPath = url.path
            if itemRelPath.hasPrefix(rootPath) {
                itemRelPath = String(itemRelPath.dropFirst(rootPath.count))
                if itemRelPath.hasPrefix("/") {
                    itemRelPath = String(itemRelPath.dropFirst())
                }
            }

            entries.append(FileEntry(
                name: url.lastPathComponent,
                relativePath: itemRelPath,
                isDirectory: isItemDir,
                size: fileSize
            ))
        }

        return entries.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory && !rhs.isDirectory
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    /// Restores the most recent backup of the specified file from .agent/backups/.
    public func rollbackLastEdit(for relativePath: String) throws {
        let targetURL = try resolveSecureURL(for: relativePath)
        let backupDir = projectRootURL.appendingPathComponent(".agent/backups", isDirectory: true)
        let fileManager = FileManager.default

        guard fileManager.fileExists(atPath: backupDir.path) else {
            throw FileSystemError.fileNotFound("No backups directory found at '.agent/backups'")
        }

        let filename = targetURL.lastPathComponent
        let allBackups = try fileManager.contentsOfDirectory(at: backupDir, includingPropertiesForKeys: [.contentModificationDateKey])

        let matching = allBackups.filter { url in
            url.lastPathComponent.hasPrefix(filename + ".") && url.lastPathComponent.hasSuffix(".bak")
        }

        guard let mostRecent = matching.sorted(by: { lhs, rhs in
            let dateL = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            let dateR = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            return dateL > dateR
        }).first else {
            throw FileSystemError.fileNotFound("No backup found for '\(relativePath)' in .agent/backups")
        }

        let backupData = try Data(contentsOf: mostRecent)
        try backupData.write(to: targetURL, options: .atomic)
    }

    // MARK: - Private Helpers

    private func createBackup(for fileURL: URL) throws {
        let fileManager = FileManager.default
        let backupDir = projectRootURL.appendingPathComponent(".agent/backups", isDirectory: true)
        try fileManager.createDirectory(at: backupDir, withIntermediateDirectories: true)

        let timestamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backupFilename = "\(fileURL.lastPathComponent).\(timestamp).bak"
        let destinationURL = backupDir.appendingPathComponent(backupFilename)

        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: fileURL, to: destinationURL)
    }
}
