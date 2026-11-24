import XCTest
@testable import AgentCore

final class SkillManifestTests: XCTestCase {
    func testValidSkillManifestParsing() throws {
        let yamlMarkdown = """
        ---
        name: code-auditor
        description: Audits code for security risks
        ---
        # Instructions
        Check all file inputs for boundary escapes and buffer overflows.
        """

        let manifest = try SkillManifest.parse(yamlMarkdown: yamlMarkdown)
        XCTAssertEqual(manifest.name, "code-auditor")
        XCTAssertEqual(manifest.description, "Audits code for security risks")
        XCTAssertTrue(manifest.instructions.contains("Check all file inputs"))
    }

    func testMissingFenceThrows() {
        let malformed = """
        name: broken
        description: no fences
        # Instructions
        """

        XCTAssertThrowsError(try SkillManifest.parse(yamlMarkdown: malformed)) { error in
            guard case SkillParseError.missingFence = error else {
                XCTFail("Expected missingFence error, got: \(error)")
                return
            }
        }
    }

    func testMissingRequiredNameThrows() {
        let missingName = """
        ---
        description: missing name field
        ---
        Some body
        """

        XCTAssertThrowsError(try SkillManifest.parse(yamlMarkdown: missingName)) { error in
            guard case SkillParseError.missingField(let field) = error, field == "name" else {
                XCTFail("Expected missingField('name') error, got: \(error)")
                return
            }
        }
    }

    func testSkillRegistryShadowing() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SkillRegTest_\(UUID().uuidString)", isDirectory: true)
        let projectSkillsDir = tempDir.appendingPathComponent(".agent/skills/custom", isDirectory: true)
        try FileManager.default.createDirectory(at: projectSkillsDir, withIntermediateDirectories: true)

        let projectSkillContent = """
        ---
        name: reviewer
        description: Project-level reviewer
        ---
        Project specific review rules.
        """
        try projectSkillContent.write(
            to: projectSkillsDir.appendingPathComponent("SKILL.md"),
            atomically: true,
            encoding: .utf8
        )

        let registry = SkillRegistry()
        let loaded = try registry.loadSkills(workspaceURL: tempDir)

        XCTAssertTrue(loaded.contains(where: { $0.name == "reviewer" && $0.description == "Project-level reviewer" }))

        let promptAddition = registry.activePromptInstructions(for: loaded)
        XCTAssertTrue(promptAddition.contains("Project-level reviewer"))

        try? FileManager.default.removeItem(at: tempDir)
    }
}
