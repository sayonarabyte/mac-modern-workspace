import Foundation

/// Represents a file or directory item within a workspace.
public struct FileEntry: Sendable, Hashable, Codable, Identifiable {
    public var id: String { relativePath }
    public let name: String
    public let relativePath: String
    public let isDirectory: Bool
    public let size: Int64

    public init(name: String, relativePath: String, isDirectory: Bool, size: Int64) {
        self.name = name
        self.relativePath = relativePath
        self.isDirectory = isDirectory
        self.size = size
    }
}
