import Foundation

/// Events emitted over `AsyncStream<AgentEvent>` during agent execution.
public enum AgentEvent: Sendable, Equatable {
    /// A single delta token streamed from the LLM.
    case tokenStreamed(String)

    /// The agent has started executing a turn in this action loop.
    case turnStarted(turn: Int, maxTurns: Int)

    /// A tool execution has started with its raw arguments JSON string.
    case toolExecuting(name: String, argumentsJSON: String)

    /// A tool execution has completed with its string result or error output.
    case toolCompleted(name: String, result: String)

    /// A file modification requires human approval before committing to disk.
    case approvalRequired(DiffProposal)

    /// An architectural graph proposal requires human approval before applying.
    case graphApprovalRequired(GraphDiffProposal)

    /// A full turn has completed and the agent is awaiting user interaction.
    case turnFinished

    /// Execution terminated early because the max turns threshold was reached.
    case maxTurnsReached(Int)

    /// An unrecoverable runtime error occurred during the turn.
    case errorEncountered(String)
}
