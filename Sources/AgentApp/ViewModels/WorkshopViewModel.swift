import SwiftUI
import Foundation
import AgentCore

@Observable
@MainActor
public final class WorkshopViewModel {
    public var workspaceURL: URL
    public var availableSkills: [SkillManifest] = []
    public var selectedSkill: SkillManifest?
    public var editName: String = ""
    public var editDescription: String = ""
    public var editInstructions: String = ""
    public var statusMessage: String = ""

    private let registry = SkillRegistry()

    public init(workspaceURL: URL) {
        self.workspaceURL = workspaceURL
        loadSkills()
    }

    public func updateWorkspace(url: URL) {
        self.workspaceURL = url
        loadSkills()
    }

    public func loadSkills() {
        do {
            let loaded = try registry.loadSkills(workspaceURL: workspaceURL)
            self.availableSkills = loaded
            if selectedSkill == nil, let first = loaded.first {
                selectSkill(first)
            }
        } catch {
            statusMessage = "Failed to load skills: \(error.localizedDescription)"
        }
    }

    public func selectSkill(_ skill: SkillManifest) {
        self.selectedSkill = skill
        self.editName = skill.name
        self.editDescription = skill.description
        self.editInstructions = skill.instructions
    }

    public func createNewSkillTemplate() {
        self.selectedSkill = nil
        self.editName = "new-skill"
        self.editDescription = "Custom agent skill description"
        self.editInstructions = "# Instructions\nEnter prompt additions and guidelines here..."
    }

    public func saveSkill() {
        let name = editName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            statusMessage = "Skill name cannot be empty."
            return
        }

        let skillDir = workspaceURL.appendingPathComponent(".agent/skills/\(name)", isDirectory: true)
        let skillFile = skillDir.appendingPathComponent("SKILL.md")

        let content = """
        ---
        name: \(name)
        description: \(editDescription)
        ---
        \(editInstructions)
        """

        do {
            try FileManager.default.createDirectory(at: skillDir, withIntermediateDirectories: true)
            try content.write(to: skillFile, atomically: true, encoding: .utf8)
            statusMessage = "Successfully saved skill '\(name)'."
            loadSkills()
            if let saved = availableSkills.first(where: { $0.name == name }) {
                selectSkill(saved)
            }
        } catch {
            statusMessage = "Error saving skill: \(error.localizedDescription)"
        }
    }
}
