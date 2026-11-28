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

    func testUpdateMaxTurnsDynamicThreshold() async throws {
        let mockLLM = MockStreamingClient(responses: ["Done."])
        let engine = AgentEngine(projectRoot: tempDirectoryURL, llmClient: mockLLM, maxTurns: 25)
        let initialTurns = await engine.maxTurns
        XCTAssertEqual(initialTurns, 25)

        await engine.updateMaxTurns(10)
        let lowerTurns = await engine.maxTurns
        XCTAssertEqual(lowerTurns, 10)

        await engine.updateMaxTurns(50)
        let higherTurns = await engine.maxTurns
        XCTAssertEqual(higherTurns, 50)

        // Lower than 1 clamps to 1
        await engine.updateMaxTurns(0)
        let clampedTurns = await engine.maxTurns
        XCTAssertEqual(clampedTurns, 1)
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

    func testGraphProposalHaltsForApprovalAndResumesOnApproval() async throws {
        let proposalJSON = """
        [TOOL:propose_graph_edits]
        {"justification": "Add Rate Limiter subsystem", "added_nodes": [{"id": "rate_limiter", "title": "Rate Limiter", "tier": 0}]}
        """

        let mockLLM = MockStreamingClient(responses: [
            proposalJSON,
            "Architecture proposal was accepted and applied."
        ])

        let engine = AgentEngine(projectRoot: tempDirectoryURL, llmClient: mockLLM, maxTurns: 5)
        let collector = EventCollector()

        let proposalExpectation = expectation(description: "Graph approval required event received")
        let turnFinishedExpectation = expectation(description: "Turn finished after proposal approval")

        let task = Task {
            for await event in engine.eventStream {
                await collector.append(event)
                if case .graphApprovalRequired(let proposal) = event {
                    XCTAssertEqual(proposal.justification, "Add Rate Limiter subsystem")
                    XCTAssertEqual(proposal.addedNodes.count, 1)
                    XCTAssertEqual(proposal.addedNodes.first?.title, "Rate Limiter")
                    proposalExpectation.fulfill()

                    // Submit approval
                    await engine.submitApproval(id: proposal.id, decision: .approved)
                }

                if event == .turnFinished {
                    turnFinishedExpectation.fulfill()
                    break
                }
            }
        }

        try await engine.submitPrompt("Design rate limiter")
        await fulfillment(of: [proposalExpectation, turnFinishedExpectation], timeout: 5.0)
        task.cancel()

        let messages = await engine.messages
        let toolMessage = messages.first { $0.role == .tool }
        XCTAssertNotNil(toolMessage)
        XCTAssertTrue(toolMessage?.content.contains("Successfully applied architectural graph proposal") ?? false)
    }

    func testGraphProposalHaltsAndAbortsOnRejection() async throws {
        let proposalJSON = """
        [TOOL:propose_graph_edits]
        {"justification": "Add unneeded service", "added_nodes": [{"id": "bad_node", "title": "Bad Node"}]}
        """

        let mockLLM = MockStreamingClient(responses: [
            proposalJSON,
            "Understood, proposal was rejected."
        ])

        let engine = AgentEngine(projectRoot: tempDirectoryURL, llmClient: mockLLM, maxTurns: 5)
        let collector = EventCollector()

        let proposalExpectation = expectation(description: "Graph approval required event received")
        let turnFinishedExpectation = expectation(description: "Turn finished after proposal rejection")

        let task = Task {
            for await event in engine.eventStream {
                await collector.append(event)
                if case .graphApprovalRequired(let proposal) = event {
                    proposalExpectation.fulfill()

                    // Submit rejection
                    await engine.submitApproval(id: proposal.id, decision: .rejected(reason: "Unnecessary dependency"))
                }

                if event == .turnFinished {
                    turnFinishedExpectation.fulfill()
                    break
                }
            }
        }

        try await engine.submitPrompt("Add service")
        await fulfillment(of: [proposalExpectation, turnFinishedExpectation], timeout: 5.0)
        task.cancel()

        let messages = await engine.messages
        let toolMessage = messages.first { $0.role == .tool }
        XCTAssertNotNil(toolMessage)
        XCTAssertTrue(toolMessage?.content.contains("User rejected proposed architectural graph changes") ?? false)
    }

    func testGraphProposalParsesAlternativeKeys() async throws {
        let proposalJSON = """
        [TOOL:propose_graph_edits]
        {"added_edges":[{"added_edge_id":"parse_to_handle","source_id":"CLIParser","target_id":"InputHandler","type":"passes_raw_args"},{"added_edge_id":"handle_to_calc","source_id":"InputHandler","target_id":"CalculationEngine","type":"passes_validated_ints"},{"added_edge_id":"calc_to_output","source_id":"CalculationEngine","target_id":"OutputWriter","type":"passes_result"}],"added_nodes":[{"description":"Handles retrieving and validating command-line arguments (sys.argv).","node_id":"CLIParser","node_type":"System Component"},{"description":"Converts raw string arguments into native integer types. Handles type conversion errors.","node_id":"InputHandler","node_type":"Data Transformation Layer"},{"description":"Implements the core arithmetic logic (e.g., addition).","node_id":"CalculationEngine","node_type":"Business Logic Core"},{"description":"Formats and prints the final result to standard output.","node_id":"OutputWriter","node_type":"Presentation Layer"}],"justification":"Designing a simple command-line calculator flow, establishing the clear separation of concerns for argument parsing, data handling, calculation, and output."}
        """

        let mockLLM = MockStreamingClient(responses: [
            proposalJSON,
            "Graph changes proposed and applied."
        ])

        let engine = AgentEngine(projectRoot: tempDirectoryURL, llmClient: mockLLM, maxTurns: 5)
        let collector = EventCollector()

        let proposalExpectation = expectation(description: "Graph approval required event received")
        let turnFinishedExpectation = expectation(description: "Turn finished after proposal approval")

        var receivedProposal: GraphDiffProposal?

        let task = Task {
            for await event in engine.eventStream {
                await collector.append(event)
                if case .graphApprovalRequired(let proposal) = event {
                    receivedProposal = proposal
                    proposalExpectation.fulfill()

                    // Approve proposal
                    await engine.submitApproval(id: proposal.id, decision: .approved)
                }

                if event == .turnFinished {
                    turnFinishedExpectation.fulfill()
                    break
                }
            }
        }

        try await engine.submitPrompt("Create calculator system")
        await fulfillment(of: [proposalExpectation, turnFinishedExpectation], timeout: 5.0)
        task.cancel()

        guard let proposal = receivedProposal else {
            XCTFail("Expected GraphDiffProposal")
            return
        }

        XCTAssertEqual(proposal.addedNodes.count, 4)
        let nodeTitles = proposal.addedNodes.map { $0.title }
        XCTAssertEqual(nodeTitles, ["CLIParser", "InputHandler", "CalculationEngine", "OutputWriter"])
        let nodeIds = proposal.addedNodes.map { $0.id }
        XCTAssertEqual(nodeIds, ["CLIParser", "InputHandler", "CalculationEngine", "OutputWriter"])

        XCTAssertEqual(proposal.addedEdges.count, 3)
        let edge1 = proposal.addedEdges[0]
        XCTAssertEqual(edge1.id, "parse_to_handle")
        if case .nodePort(let nodeId, let portId) = edge1.source {
            XCTAssertEqual(nodeId, "CLIParser")
            XCTAssertEqual(portId, "CLIParser_out")
        } else {
            XCTFail("Expected nodePort for edge1 source")
        }
        if case .nodePort(let nodeId, let portId) = edge1.target {
            XCTAssertEqual(nodeId, "InputHandler")
            XCTAssertEqual(portId, "InputHandler_in")
        } else {
            XCTFail("Expected nodePort for edge1 target")
        }

        let edge2 = proposal.addedEdges[1]
        XCTAssertEqual(edge2.id, "handle_to_calc")
        if case .nodePort(let nodeId, _) = edge2.source {
            XCTAssertEqual(nodeId, "InputHandler")
        } else {
            XCTFail("Expected nodePort for edge2 source")
        }
        if case .nodePort(let nodeId, _) = edge2.target {
            XCTAssertEqual(nodeId, "CalculationEngine")
        } else {
            XCTFail("Expected nodePort for edge2 target")
        }

        let edge3 = proposal.addedEdges[2]
        XCTAssertEqual(edge3.id, "calc_to_output")
        if case .nodePort(let nodeId, _) = edge3.source {
            XCTAssertEqual(nodeId, "CalculationEngine")
        } else {
            XCTFail("Expected nodePort for edge3 source")
        }
        if case .nodePort(let nodeId, _) = edge3.target {
            XCTAssertEqual(nodeId, "OutputWriter")
        } else {
            XCTFail("Expected nodePort for edge3 target")
        }
    }
}
