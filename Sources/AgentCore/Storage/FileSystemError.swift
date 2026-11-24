import Foundation

/// Specific error cases encountered during filesystem operations.
public enum FileSystemError: Error, Sendable, Equatable, LocalizedError {
    case fileAlreadyExists(String)
    case accessDenied(String)
    case fileNotFound(String)
    case ambiguousMatch(String)

    public var errorDescription: String? {
        switch self {
        case .fileAlreadyExists(let message):
            return "File already exists: \(message)"
        case .accessDenied(let message):
            return "Access denied: \(message)"
        case .fileNotFound(let message):
            return "File not found: \(message)"
        case .ambiguousMatch(let message):
            return "Ambiguous match: \(message)"
        }
    }
}
