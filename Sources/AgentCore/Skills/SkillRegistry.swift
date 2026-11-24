import Foundation

/// Discovers, loads, and manages SKILL.md manifests across global and workspace directories.
public final class SkillRegistry: Sendable {
    public init() {}

    /// Discovers and loads skills from `~/.agent/skills/` and `<workspace>/.agent/skills/`.
    ///
    /// Project-local skills strictly shadow global skills if they share the same skill name.
    public func loadSkills(workspaceURL: URL) throws -> [SkillManifest] {
        let fileManager = FileManager.default
        var skillsByName: [String: SkillManifest] = [:]

        // 1. Load global skills (~/.agent/skills/)
        let globalSkillsURL = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent(".agent/skills", isDirectory: true)
        loadSkillsFromDirectory(url: globalSkillsURL, into: &skillsByName)

        // 2. Load workspace skills (<workspace>/.agent/skills/) - shadows global skills
        let workspaceSkillsURL = workspaceURL
            .appendingPathComponent(".agent/skills", isDirectory: true)
        loadSkillsFromDirectory(url: workspaceSkillsURL, into: &skillsByName)

        return Array(skillsByName.values).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Formats active skill instructions into a prompt section for the AgentEngine system prompt.
    public func activePromptInstructions(for skills: [SkillManifest]) -> String {
        guard !skills.isEmpty else { return "" }

        var output = "\n\n## Active Skills & Guidelines\n"
        for skill in skills {
            output += "\n### Skill: \(skill.name)\n"
            if !skill.description.isEmpty {
                output += "*Description: \(skill.description)*\n"
            }
            output += "\(skill.instructions)\n"
        }
        return output
    }

    // MARK: - Private Helpers

    private func loadSkillsFromDirectory(url: URL, into catalog: inout [String: SkillManifest]) {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else { return }

        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        for case let fileURL as URL in enumerator {
            guard fileURL.lastPathComponent.lowercased() == "skill.md" else { continue }
            guard let content = try? String(contentsOf: fileURL, encoding: .utf8),
                  let skill = try? SkillManifest.parse(yamlMarkdown: content) else {
                continue
            }
            catalog[skill.name] = skill
        }
    }
}
