import Foundation

/// Generates structured `DiffProposal` models by decomposing differences between original and proposed content.
public struct DiffProposalGenerator: Sendable {
    public static func generate(
        relativePath: String,
        originalContent: String,
        proposedContent: String,
        targetOldString: String? = nil,
        replacementNewString: String? = nil
    ) -> DiffProposal {
        let id = UUID()

        // Case 1: Direct target and replacement string provided
        if let oldStr = targetOldString, let newStr = replacementNewString {
            if oldStr.isEmpty {
                // New file creation or full file rewrite
                let proposedLines = proposedContent.components(separatedBy: "\n")
                let chunk = DiffChunk(startLine: 1, originalLines: [], proposedLines: proposedLines)
                return DiffProposal(
                    id: id,
                    relativePath: relativePath,
                    originalContent: originalContent,
                    proposedContent: proposedContent,
                    diffChunks: [chunk]
                )
            } else if let range = originalContent.range(of: oldStr) {
                let prefix = originalContent[..<range.lowerBound]
                let startLine = prefix.filter { $0 == "\n" }.count + 1
                let originalLines = oldStr.components(separatedBy: "\n")
                let proposedLines = newStr.components(separatedBy: "\n")
                let chunk = DiffChunk(startLine: startLine, originalLines: originalLines, proposedLines: proposedLines)
                return DiffProposal(
                    id: id,
                    relativePath: relativePath,
                    originalContent: originalContent,
                    proposedContent: proposedContent,
                    diffChunks: [chunk]
                )
            }
        }

        // Case 2: Line-by-line diff decomposition
        let origLines = originalContent.isEmpty ? [] : originalContent.components(separatedBy: "\n")
        let propLines = proposedContent.isEmpty ? [] : proposedContent.components(separatedBy: "\n")

        if origLines.isEmpty {
            let chunk = DiffChunk(startLine: 1, originalLines: [], proposedLines: propLines)
            return DiffProposal(
                id: id,
                relativePath: relativePath,
                originalContent: originalContent,
                proposedContent: proposedContent,
                diffChunks: [chunk]
            )
        }

        // Find first and last differing lines
        var firstDiff = 0
        while firstDiff < origLines.count && firstDiff < propLines.count && origLines[firstDiff] == propLines[firstDiff] {
            firstDiff += 1
        }

        var origEnd = origLines.count - 1
        var propEnd = propLines.count - 1
        while origEnd >= firstDiff && propEnd >= firstDiff && origLines[origEnd] == propLines[propEnd] {
            origEnd -= 1
            propEnd -= 1
        }

        let diffOrigLines: [String] = (firstDiff <= origEnd) ? Array(origLines[firstDiff...origEnd]) : []
        let diffPropLines: [String] = (firstDiff <= propEnd) ? Array(propLines[firstDiff...propEnd]) : []

        let chunk = DiffChunk(
            startLine: firstDiff + 1,
            originalLines: diffOrigLines,
            proposedLines: diffPropLines
        )

        return DiffProposal(
            id: id,
            relativePath: relativePath,
            originalContent: originalContent,
            proposedContent: proposedContent,
            diffChunks: [chunk]
        )
    }
}
