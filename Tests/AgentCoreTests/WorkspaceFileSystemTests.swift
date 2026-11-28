import XCTest
@testable import AgentCore

final class WorkspaceFileSystemTests: XCTestCase {
    var tempDirectoryURL: URL!
    var fileSystem: WorkspaceFileSystem!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgentFSTest_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
        fileSystem = WorkspaceFileSystem(projectRootURL: tempDirectoryURL)
    }

    override func tearDownWithError() throws {
        if let tempDirectoryURL = tempDirectoryURL {
            try? FileManager.default.removeItem(at: tempDirectoryURL)
        }
        try super.tearDownWithError()
    }

    func testCreateNewFileAndRead() throws {
        let result = try fileSystem.editFile(at: "hello.txt", oldString: "", newString: "Hello, world!")
        XCTAssertTrue(result.contains("Created new file"))

        let content = try fileSystem.readFile(at: "hello.txt")
        XCTAssertEqual(content, "Hello, world!")
    }

    func testCreateFileAlreadyExistsThrows() throws {
        _ = try fileSystem.editFile(at: "duplicate.txt", oldString: "", newString: "Initial")

        XCTAssertThrowsError(try fileSystem.editFile(at: "duplicate.txt", oldString: "", newString: "Clobber")) { error in
            guard case FileSystemError.fileAlreadyExists = error else {
                XCTFail("Expected fileAlreadyExists error, got: \(error)")
                return
            }
        }
    }

    func testEditFileSingleMatchAndRollback() throws {
        _ = try fileSystem.editFile(at: "code.swift", oldString: "", newString: "let x = 10\nlet y = 20\n")

        let editResult = try fileSystem.editFile(at: "code.swift", oldString: "let y = 20", newString: "let y = 42")
        XCTAssertTrue(editResult.contains("Successfully updated"))

        let modified = try fileSystem.readFile(at: "code.swift")
        XCTAssertEqual(modified, "let x = 10\nlet y = 42\n")

        // Test Rollback
        try fileSystem.rollbackLastEdit(for: "code.swift")
        let rolledBack = try fileSystem.readFile(at: "code.swift")
        XCTAssertEqual(rolledBack, "let x = 10\nlet y = 20\n")
    }

    func testEditFileAmbiguousMatchThrows() throws {
        _ = try fileSystem.editFile(at: "ambiguous.txt", oldString: "", newString: "repeat repeat repeat")

        XCTAssertThrowsError(try fileSystem.editFile(at: "ambiguous.txt", oldString: "repeat", newString: "once")) { error in
            guard case FileSystemError.ambiguousMatch = error else {
                XCTFail("Expected ambiguousMatch error, got: \(error)")
                return
            }
        }
    }

    func testPathTraversalRejection() {
        XCTAssertThrowsError(try fileSystem.readFile(at: "../../../etc/passwd")) { error in
            guard case FileSystemError.accessDenied = error else {
                XCTFail("Expected accessDenied for path traversal, got: \(error)")
                return
            }
        }

        XCTAssertThrowsError(try fileSystem.editFile(at: "../escape.txt", oldString: "", newString: "leak")) { error in
            guard case FileSystemError.accessDenied = error else {
                XCTFail("Expected accessDenied for path traversal, got: \(error)")
                return
            }
        }
    }

    func testListFiles() throws {
        _ = try fileSystem.editFile(at: "src/main.swift", oldString: "", newString: "print(1)")
        _ = try fileSystem.editFile(at: "README.md", oldString: "", newString: "# Readme")

        let entries = try fileSystem.listFiles(at: "")
        XCTAssertTrue(entries.contains(where: { $0.name == "src" && $0.isDirectory }))
        XCTAssertTrue(entries.contains(where: { $0.name == "README.md" && !$0.isDirectory }))

        let subEntries = try fileSystem.listFiles(at: "src")
        XCTAssertEqual(subEntries.count, 1)
        XCTAssertEqual(subEntries.first?.name, "main.swift")
    }

    func testValidateDestination_NewFolder() {
        let parentDir = tempDirectoryURL!
        let result = WorkspaceFileSystem.validateDestination(parentDirectory: parentDir, projectName: "NewProject123")
        XCTAssertEqual(result, .clean(isNewFolder: true))
    }

    func testValidateDestination_ExistingEmptyFolder() throws {
        let parentDir = tempDirectoryURL!
        let emptyFolder = parentDir.appendingPathComponent("EmptyFolder")
        try FileManager.default.createDirectory(at: emptyFolder, withIntermediateDirectories: true)

        let result = WorkspaceFileSystem.validateDestination(parentDirectory: parentDir, projectName: "EmptyFolder")
        XCTAssertEqual(result, .clean(isNewFolder: false))
    }

    func testValidateDestination_IgnoredSystemArtifacts() throws {
        let parentDir = tempDirectoryURL!
        let folder = parentDir.appendingPathComponent("ArtifactFolder")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent(".DS_Store"))
        try Data().write(to: folder.appendingPathComponent(".gitignore"))

        let result = WorkspaceFileSystem.validateDestination(parentDirectory: parentDir, projectName: "ArtifactFolder")
        XCTAssertEqual(result, .clean(isNewFolder: false))
    }

    func testValidateDestination_NonEmptyFolder() throws {
        let parentDir = tempDirectoryURL!
        let folder = parentDir.appendingPathComponent("OccupiedFolder")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "print(1)".write(to: folder.appendingPathComponent("main.swift"), atomically: true, encoding: .utf8)

        let result = WorkspaceFileSystem.validateDestination(parentDirectory: parentDir, projectName: "OccupiedFolder")
        guard case .nonEmpty(let count, let items) = result else {
            XCTFail("Expected .nonEmpty, got \(result)")
            return
        }
        XCTAssertEqual(count, 1)
        XCTAssertEqual(items, ["main.swift"])
    }

    func testValidateDestination_InvalidName() {
        let parentDir = tempDirectoryURL!
        XCTAssertEqual(WorkspaceFileSystem.validateDestination(parentDirectory: parentDir, projectName: ""), .invalidPath("Project name cannot be empty."))
        XCTAssertEqual(WorkspaceFileSystem.validateDestination(parentDirectory: parentDir, projectName: "foo/bar"), .invalidPath("Project name contains invalid characters."))
    }

    func testInitializeProject_SeedsReadme() throws {
        let parentDir = tempDirectoryURL!
        let targetURL = try WorkspaceFileSystem.initializeProject(
            parentDirectory: parentDir,
            projectName: "SeedTestProject",
            projectDescription: "A test project description"
        )

        let readmeURL = targetURL.appendingPathComponent("README.md")
        XCTAssertTrue(FileManager.default.fileExists(atPath: readmeURL.path))
        let readmeContent = try String(contentsOf: readmeURL, encoding: .utf8)
        XCTAssertTrue(readmeContent.contains("# SeedTestProject"))
        XCTAssertTrue(readmeContent.contains("A test project description"))
    }

    func testValidateDestination_FolderWithTextFile_ReturnsNonEmpty() throws {
        let tempDir = tempDirectoryURL!.appendingPathComponent("NonEmptyFolder")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        try "Sample text file content".write(to: tempDir.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)

        let result = WorkspaceFileSystem.validateDestination(destinationURL: tempDir)
        guard case .nonEmpty(let count, let items) = result else {
            XCTFail("Expected .nonEmpty, got \(result)")
            return
        }
        XCTAssertEqual(count, 1)
        XCTAssertEqual(items, ["notes.txt"])
    }

    func testValidateDestination_EmptyFolder_ReturnsClean() throws {
        let tempDir = tempDirectoryURL!.appendingPathComponent("TrulyEmptyFolder")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let result = WorkspaceFileSystem.validateDestination(destinationURL: tempDir)
        XCTAssertEqual(result, .clean(isNewFolder: false))
    }

    func testInitializeProject_InNonEmptyFolder_Throws() throws {
        let tempDir = tempDirectoryURL!.appendingPathComponent("CannotOverwriteFolder")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        try "Some existing notes".write(to: tempDir.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try WorkspaceFileSystem.initializeProject(
            destinationURL: tempDir,
            projectName: "FailedProject",
            projectDescription: "Description"
        ))
    }

    func testInitializeProject_InEmptyFolder_Succeeds() throws {
        let tempDir = tempDirectoryURL!.appendingPathComponent("SucceedEmptyFolder")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let targetURL = try WorkspaceFileSystem.initializeProject(
            destinationURL: tempDir,
            projectName: "MySuccessProject",
            projectDescription: "Created in empty folder"
        )

        let readmeURL = targetURL.appendingPathComponent("README.md")
        XCTAssertTrue(FileManager.default.fileExists(atPath: readmeURL.path))
        let content = try String(contentsOf: readmeURL, encoding: .utf8)
        XCTAssertTrue(content.contains("# MySuccessProject"))
        XCTAssertTrue(content.contains("Created in empty folder"))
    }
}
