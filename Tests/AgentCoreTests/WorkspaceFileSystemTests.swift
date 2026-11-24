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
}
