import Foundation

/// Stateless, thread-safe domain storage service managing `docs/architecture/graph.json`
/// and associated node specification documents in `docs/architecture/nodes/<slug>.md`.
public final class ArchitectureFileSystem: Sendable {
    public let projectRootURL: URL

    public var architectureDirectoryURL: URL {
        projectRootURL.appendingPathComponent("docs/architecture", isDirectory: true)
    }

    public var graphManifestURL: URL {
        architectureDirectoryURL.appendingPathComponent("graph.json")
    }

    public var nodesDirectoryURL: URL {
        architectureDirectoryURL.appendingPathComponent("nodes", isDirectory: true)
    }

    public var backupDirectoryURL: URL {
        projectRootURL.appendingPathComponent(".agent/backups/architecture", isDirectory: true)
    }

    public init(projectRootURL: URL) {
        self.projectRootURL = projectRootURL
    }

    // MARK: - Manifest I/O

    /// Loads the `CanvasManifest` from disk.
    /// Differentiates nonexistent file (`ENOENT`) from corruption/decode errors.
    /// In case of corruption, moves corrupt file to backups and surfaces an error.
    public func loadManifest() async throws -> CanvasManifest {
        let fileManager = FileManager.default
        let url = graphManifestURL

        guard fileManager.fileExists(atPath: url.path) else {
            // Default envelope if missing
            return CanvasManifest(schemaVersion: "1.0.0", revision: 1, nodes: [], edges: [])
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw error
        }

        do {
            let decoder = JSONDecoder()
            let manifest = try decoder.decode(CanvasManifest.self, from: data)
            return manifest
        } catch {
            // Quarantine corrupted file
            try? quarantineCorruptedFile(at: url)
            throw error
        }
    }

    /// Saves the manifest to disk with atomicity and formatting after passing validation.
    public func saveManifest(_ manifest: CanvasManifest) async throws {
        // Enforce invariants prior to persistence
        try GraphValidator.validate(manifest: manifest)

        let fileManager = FileManager.default
        try fileManager.createDirectory(at: architectureDirectoryURL, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(manifest)

        let tempURL = architectureDirectoryURL.appendingPathComponent("graph.json.tmp.\(UUID().uuidString)")
        try data.write(to: tempURL, options: .atomic)

        _ = try? fileManager.removeItem(at: graphManifestURL)
        try fileManager.moveItem(at: tempURL, to: graphManifestURL)
    }

    // MARK: - Specification Documents

    /// Seeds an EGM boilerplate specification markdown file on demand if absent.
    public func ensureNodeDocument(slug: String, title: String) async throws -> URL {
        let sanitized = sanitizeSlug(slug)
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: nodesDirectoryURL, withIntermediateDirectories: true)

        let fileURL = nodesDirectoryURL.appendingPathComponent("\(sanitized).md")
        if !fileManager.fileExists(atPath: fileURL.path) {
            let content = generateBoilerplate(title: title)
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
        }
        return fileURL
    }

    /// Sanitizes slug to lowercase alphanumeric with hyphens.
    public func sanitizeSlug(_ input: String) -> String {
        let lower = input.lowercased()
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = lower.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let result = String(cleaned)
            .replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return result.isEmpty ? "component" : result
    }

    private func generateBoilerplate(title: String) -> String {
        return """
        # \(title)

        ## Purpose & Responsibilities
        Technical design specification for \(title).

        ## Boundary Ports & Interfaces
        - Input:
        - Output:

        ## Invariants & Design Notes
        - Tier: Subsystem component
        """
    }

    private func quarantineCorruptedFile(at url: URL) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: backupDirectoryURL, withIntermediateDirectories: true)
        let timestamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let destination = backupDirectoryURL.appendingPathComponent("corrupt-\(timestamp).json")
        try fileManager.copyItem(at: url, to: destination)
    }
}
