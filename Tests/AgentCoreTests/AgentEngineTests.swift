import XCTest
@testable import AgentCore

actor MockStreamingClient: LLMStreamingClientProtocol {
    private var responses: [String]
    private var callIndex: Int = 0

    init(responses: [String]) {
        self.responses = responses
    }

    func streamChat(
        messages: [ChatMessage],
        tools: [ToolDefinition]?
    ) async throws -> AsyncThrowingStream<String, Error> {
        let response = callIndex < responses.count ? responses[callIndex] : "Default response"
        callIndex += 1

        return AsyncThrowingStream { continuation in
            continuation.yield(response)
            continuation.finish()
        }
    }
}

actor EventCollector {
    private(set) var events: [AgentEvent] = []

    func append(_ event: AgentEvent) {
        events.append(event)
    }

    func contains(where predicate: @Sendable (AgentEvent) -> Bool) -> Bool {
        events.contains(where: predicate)
    }
}

final class AgentEngineTests: XCTestCase {
    var tempDirectoryURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgentEngineTest_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectoryURL = tempDirectoryURL {
            try? FileManager.default.removeItem(at: tempDirectoryURL)
        }
        try super.tearDownWithError()
    }

    func testAutonomousToolExecutionLoop() async throws {
        // Pre-create file to be read
        let filePath = tempDirectoryURL.appendingPathComponent("hello.txt")
        try "Content from disk".write(to: filePath, atomically: true, encoding: .utf8)

        let mockLLM = MockStreamingClient(responses: [
            "[TOOL:read_file]\n{\"path\": \"hello.txt\"}",
            "The file contents are: Content from disk"
        ])

        let engine = AgentEngine(projectRoot: tempDirectoryURL, llmClient: mockLLM, maxTurns: 5)
        let collector = EventCollector()

        let eventExpectation = expectation(description: "Turn finished")

        let task = Task {
            for await event in engine.eventStream {
                await collector.append(event)
                if event == .turnFinished {
                    eventExpectation.fulfill()
                    break
                }
            }
        }

        try await engine.submitPrompt("Read hello.txt please")
        await fulfillment(of: [eventExpectation], timeout: 5.0)
        task.cancel()

        // Verify event sequence via collector
        let hasToolExecuting = await collector.contains(where: {
            if case .toolExecuting(let name, _) = $0 { return name == "read_file" }
            return false
        })
        XCTAssertTrue(hasToolExecuting)

        let hasToolCompleted = await collector.contains(where: {
            if case .toolCompleted(let name, let res) = $0 {
                return name == "read_file" && res == "Content from disk"
            }
            return false
        })
        XCTAssertTrue(hasToolCompleted)

        let hasTurnFinished = await collector.contains(where: { $0 == .turnFinished })
        XCTAssertTrue(hasTurnFinished)

        // Check messages count (user -> assistant with tool -> tool result -> assistant terminal)
        let messages = await engine.messages
        XCTAssertEqual(messages.count, 4)
        XCTAssertEqual(messages[0].role, .user)
        XCTAssertEqual(messages[1].role, .assistant)
        XCTAssertEqual(messages[2].role, .tool)
        XCTAssertEqual(messages[2].toolResult, "Content from disk")
        XCTAssertEqual(messages[3].role, .assistant)
    }

    func testCycleDetectionAbortsLoop() async throws {
        let filePath = tempDirectoryURL.appendingPathComponent("cycle.txt")
        try "static content".write(to: filePath, atomically: true, encoding: .utf8)

        // Model loops endlessly calling the same tool with the same params
        let mockLLM = MockStreamingClient(responses: [
            "[TOOL:read_file]\n{\"path\": \"cycle.txt\"}",
            "[TOOL:read_file]\n{\"path\": \"cycle.txt\"}",
            "[TOOL:read_file]\n{\"path\": \"cycle.txt\"}"
        ])

        let engine = AgentEngine(projectRoot: tempDirectoryURL, llmClient: mockLLM, maxTurns: 10)
        let collector = EventCollector()

        let cycleExpectation = expectation(description: "Cycle detected error")

        let task = Task {
            for await event in engine.eventStream {
                await collector.append(event)
                if case .errorEncountered(let msg) = event, msg.contains("Cycle detected") {
                    cycleExpectation.fulfill()
                    break
                }
            }
        }

        try await engine.submitPrompt("Loop test")
        await fulfillment(of: [cycleExpectation], timeout: 5.0)
        task.cancel()

        let hasCycleError = await collector.contains(where: {
            if case .errorEncountered(let msg) = $0 { return msg.contains("Cycle detected") }
            return false
        })
        XCTAssertTrue(hasCycleError)
    }

    func testMaxTurnsThreshold() async throws {
        let mockLLM = MockStreamingClient(responses: [
            "[TOOL:list_files]\n{\"path\": \"\"}",
            "[TOOL:list_files]\n{\"path\": \"sub1\"}",
            "[TOOL:list_files]\n{\"path\": \"sub2\"}"
        ])

        let engine = AgentEngine(projectRoot: tempDirectoryURL, llmClient: mockLLM, maxTurns: 2)
        let collector = EventCollector()

        let maxTurnsExpectation = expectation(description: "Max turns reached")

        let task = Task {
            for await event in engine.eventStream {
                await collector.append(event)
                if case .maxTurnsReached(let limit) = event, limit == 2 {
                    maxTurnsExpectation.fulfill()
                    break
                }
            }
        }

        try await engine.submitPrompt("Keep going")
        await fulfillment(of: [maxTurnsExpectation], timeout: 5.0)
        task.cancel()

        let hasMaxTurns = await collector.contains(where: {
            if case .maxTurnsReached(let limit) = $0 { return limit == 2 }
            return false
        })
        XCTAssertTrue(hasMaxTurns)
    }

    func testFileEditHaltsForApprovalAndResumesOnApproval() async throws {
        let filePath = tempDirectoryURL.appendingPathComponent("code.swift")
        try "let a = 1\n".write(to: filePath, atomically: true, encoding: .utf8)

        let mockLLM = MockStreamingClient(responses: [
            "[TOOL:edit_file]\n{\"path\": \"code.swift\", \"old_str\": \"let a = 1\", \"new_str\": \"let a = 2\"}",
            "I have updated code.swift successfully."
        ])

        let engine = AgentEngine(projectRoot: tempDirectoryURL, llmClient: mockLLM, maxTurns: 5)
        let collector = EventCollector()

        let approvalExpectation = expectation(description: "Approval required event received")
        let turnFinishedExpectation = expectation(description: "Turn finished after approval")

        let task = Task {
            for await event in engine.eventStream {
                await collector.append(event)
                if case .approvalRequired(let proposal) = event {
                    XCTAssertEqual(proposal.relativePath, "code.swift")
                    XCTAssertEqual(proposal.diffChunks.count, 1)
                    approvalExpectation.fulfill()

                    // Verify file on disk is NOT yet modified before approval
                    let contentBefore = try? String(contentsOf: filePath, encoding: .utf8)
                    XCTAssertEqual(contentBefore, "let a = 1\n")

                    // Submit approval
                    await engine.submitApproval(id: proposal.id, decision: .approved)
                }

                if event == .turnFinished {
                    turnFinishedExpectation.fulfill()
                    break
                }
            }
        }

        try await engine.submitPrompt("Update code.swift")
        await fulfillment(of: [approvalExpectation, turnFinishedExpectation], timeout: 5.0)
        task.cancel()

        // Verify file on disk is now modified
        let contentAfter = try String(contentsOf: filePath, encoding: .utf8)
        XCTAssertEqual(contentAfter, "let a = 2\n")
    }

    func testFileEditHaltsForApprovalAndAbortsOnRejection() async throws {
        let filePath = tempDirectoryURL.appendingPathComponent("safety.swift")
        try "original code".write(to: filePath, atomically: true, encoding: .utf8)

        let mockLLM = MockStreamingClient(responses: [
            "[TOOL:edit_file]\n{\"path\": \"safety.swift\", \"old_str\": \"original code\", \"new_str\": \"corrupted code\"}",
            "Understood, I will not modify safety.swift."
        ])

        let engine = AgentEngine(projectRoot: tempDirectoryURL, llmClient: mockLLM, maxTurns: 5)
        let collector = EventCollector()

        let approvalExpectation = expectation(description: "Approval required event received")
        let turnFinishedExpectation = expectation(description: "Turn finished after rejection")

        let task = Task {
            for await event in engine.eventStream {
                await collector.append(event)
                if case .approvalRequired(let proposal) = event {
                    approvalExpectation.fulfill()

                    // Submit rejection
                    await engine.submitApproval(id: proposal.id, decision: .rejected(reason: "Safety policy rejection"))
                }

                if event == .turnFinished {
                    turnFinishedExpectation.fulfill()
                    break
                }
            }
        }

        try await engine.submitPrompt("Modify safety.swift")
        await fulfillment(of: [approvalExpectation, turnFinishedExpectation], timeout: 5.0)
        task.cancel()

        // Verify file on disk remains completely untouched
        let contentAfter = try String(contentsOf: filePath, encoding: .utf8)
        XCTAssertEqual(contentAfter, "original code")

        // Verify tool result reported user rejection
        let messages = await engine.messages
        let toolMessage = messages.first { $0.role == .tool }
        XCTAssertNotNil(toolMessage)
        XCTAssertTrue(toolMessage?.content.contains("User rejected proposed change") ?? false)
    }
}
