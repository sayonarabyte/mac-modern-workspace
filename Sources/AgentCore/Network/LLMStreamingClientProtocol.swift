import Foundation

/// Protocol abstracting streaming chat completion providers.
public protocol LLMStreamingClientProtocol: Sendable {
    /// Optional API key used for Bearer token authentication.
    var apiKey: String? { get }

    /// Streams tokens and tool call fragments from the LLM provider.
    ///
    /// - Parameters:
    ///   - messages: The conversation history leading up to the current turn.
    ///   - tools: Optional list of available tools and schemas exposed to the model.
    /// - Returns: An asynchronous throwing stream of token chunks.
    func streamChat(
        messages: [ChatMessage],
        tools: [ToolDefinition]?
    ) async throws -> AsyncThrowingStream<String, Error>
}

public extension LLMStreamingClientProtocol {
    var apiKey: String? { nil }
}
