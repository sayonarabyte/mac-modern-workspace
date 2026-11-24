import Foundation

/// Represents an individual message within the agent conversation history.
public struct ChatMessage: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let role: Role
    public let content: String
    public var toolInvocation: ToolInvocation?
    public var toolResult: String?

    public init(
        role: Role,
        content: String,
        toolInvocation: ToolInvocation? = nil,
        toolResult: String? = nil,
        id: UUID = UUID()
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.toolInvocation = toolInvocation
        self.toolResult = toolResult
    }

    /// Role of the message participant.
    public enum Role: String, Codable, Sendable, Equatable {
        case system
        case user
        case assistant
        case tool
    }

    /// Structured representation of a tool call initiated by the LLM.
    public struct ToolInvocation: Codable, Sendable, Equatable {
        public let name: String
        public let argumentsJSON: String
        public var executionState: ToolExecutionState

        public init(
            name: String,
            argumentsJSON: String,
            executionState: ToolExecutionState = .pending
        ) {
            self.name = name
            self.argumentsJSON = argumentsJSON
            self.executionState = executionState
        }
    }

    /// State of execution for an associated tool invocation.
    public enum ToolExecutionState: String, Codable, Sendable, Equatable {
        case pending
        case executing
        case completed
        case failed
    }
}
