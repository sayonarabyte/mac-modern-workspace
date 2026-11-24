import XCTest
@testable import AgentCore

final class ChatMessageTests: XCTestCase {
    func testChatMessageSerialization() throws {
        let invocation = ChatMessage.ToolInvocation(
            name: "edit_file",
            argumentsJSON: "{\"path\": \"main.swift\", \"old_str\": \"\", \"new_str\": \"print(\\\"hello\\\")\"}"
        )
        let message = ChatMessage(
            role: .assistant,
            content: "Editing file...",
            toolInvocation: invocation
        )

        let encoder = JSONEncoder()
        let data = try encoder.encode(message)
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(ChatMessage.self, from: data)

        XCTAssertEqual(message.id, decoded.id)
        XCTAssertEqual(message.role, decoded.role)
        XCTAssertEqual(message.content, decoded.content)
        XCTAssertEqual(message.toolInvocation, decoded.toolInvocation)
    }

    func testAgentEventEquality() {
        let event1 = AgentEvent.toolExecuting(name: "read_file", argumentsJSON: "{\"path\": \"test.txt\"}")
        let event2 = AgentEvent.toolExecuting(name: "read_file", argumentsJSON: "{\"path\": \"test.txt\"}")
        let event3 = AgentEvent.turnFinished
        let event4 = AgentEvent.turnStarted(turn: 1, maxTurns: 25)
        let event5 = AgentEvent.turnStarted(turn: 1, maxTurns: 25)

        XCTAssertEqual(event1, event2)
        XCTAssertNotEqual(event1, event3)
        XCTAssertEqual(event4, event5)
        XCTAssertNotEqual(event4, event3)
    }
}
