import Foundation

/// A single contiguous chunk of modified lines between the original and proposed file contents.
public struct DiffChunk: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let startLine: Int
    public let originalLines: [String]
    public let proposedLines: [String]

    public init(id: UUID = UUID(), startLine: Int, originalLines: [String], proposedLines: [String]) {
        self.id = id
        self.startLine = startLine
        self.originalLines = originalLines
        self.proposedLines = proposedLines
    }
}

/// A complete file modification proposal requiring human approval before committing to disk.
public struct DiffProposal: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let relativePath: String
    public let originalContent: String
    public let proposedContent: String
    public let diffChunks: [DiffChunk]

    public init(
        id: UUID = UUID(),
        relativePath: String,
        originalContent: String,
        proposedContent: String,
        diffChunks: [DiffChunk]
    ) {
        self.id = id
        self.relativePath = relativePath
        self.originalContent = originalContent
        self.proposedContent = proposedContent
        self.diffChunks = diffChunks
    }
}

/// User approval decision for a pending file modification proposal.
public enum ApprovalDecision: Sendable, Equatable {
    case approved
    case rejected(reason: String)
}
