import Foundation

/// Errors that can occur when parsing a SKILL.md file.
public enum SkillParseError: Error, Sendable, Equatable, LocalizedError {
    case missingFence
    case missingField(String)
    case invalidFormat(String)

    public var errorDescription: String? {
        switch self {
        case .missingFence:
            return "SKILL.md is missing opening or closing '---' YAML frontmatter fences."
        case .missingField(let field):
            return "SKILL.md frontmatter is missing required field: '\(field)'."
        case .invalidFormat(let details):
            return "Invalid SKILL.md format: \(details)"
        }
    }
}

/// Represents a skill loaded from a declarative SKILL.md manifest.
public struct SkillManifest: Sendable, Equatable, Hashable, Identifiable {
    public var id: String { name }
    public let name: String
    public let description: String
    public let instructions: String

    public init(name: String, description: String, instructions: String) {
        self.name = name
        self.description = description
        self.instructions = instructions
    }

    /// Zero-dependency pure Swift line scanner that parses YAML frontmatter and Markdown body.
    public static func parse(yamlMarkdown: String) throws -> SkillManifest {
        let lines = yamlMarkdown.components(separatedBy: .newlines)

        var fenceIndices: [Int] = []
        for (index, line) in lines.enumerated() {
            if line.trimmingCharacters(in: .whitespaces) == "---" {
                fenceIndices.append(index)
                if fenceIndices.count == 2 {
                    break
                }
            }
        }

        guard fenceIndices.count == 2 else {
            throw SkillParseError.missingFence
        }

        let frontmatterLines = lines[(fenceIndices[0] + 1)..<fenceIndices[1]]
        let bodyLines = lines[(fenceIndices[1] + 1)...]

        var parsedFields: [String: String] = [:]
        for line in frontmatterLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }

            guard let colonIndex = trimmed.firstIndex(of: ":") else { continue }
            let key = String(trimmed[..<colonIndex]).trimmingCharacters(in: .whitespaces)
            var value = String(trimmed[trimmed.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)

            // Strip enclosing quotes if present
            if (value.hasPrefix("\"") && value.hasSuffix("\"")) ||
               (value.hasPrefix("'") && value.hasSuffix("'")) {
                value = String(value.dropFirst().dropLast())
            }

            parsedFields[key] = value
        }

        guard let name = parsedFields["name"], !name.isEmpty else {
            throw SkillParseError.missingField("name")
        }

        let description = parsedFields["description"] ?? ""
        let instructions = bodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)

        return SkillManifest(
            name: name,
            description: description,
            instructions: instructions
        )
    }
}
