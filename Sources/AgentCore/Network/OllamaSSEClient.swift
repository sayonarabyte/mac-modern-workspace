import Foundation

/// Asynchronous client streaming Server-Sent Events from local Ollama or OpenAI-compatible endpoints.
public final class OllamaSSEClient: LLMStreamingClientProtocol {
    public let endpoint: URL
    public let model: String
    public let apiKey: String?
    private let session: URLSession

    public init(
        endpoint: URL = URL(string: "http://localhost:11434/v1/chat/completions")!,
        model: String = "gemma4:latest",
        apiKey: String? = nil,
        session: URLSession = .shared
    ) {
        self.endpoint = endpoint
        self.model = model
        self.apiKey = apiKey
        self.session = session
    }

    public convenience init(
        baseURL: URL,
        model: String = "gemma4:latest",
        apiKey: String? = nil,
        session: URLSession = .shared
    ) {
        let completionsURL: URL
        if baseURL.path.hasSuffix("/v1") {
            completionsURL = baseURL.appendingPathComponent("chat/completions")
        } else {
            completionsURL = baseURL.appendingPathComponent("v1/chat/completions")
        }
        self.init(endpoint: completionsURL, model: model, apiKey: apiKey, session: session)
    }

    public func streamChat(
        messages: [ChatMessage],
        tools: [ToolDefinition]?
    ) async throws -> AsyncThrowingStream<String, Error> {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let key = apiKey, !key.isEmpty {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }

        // Build request payload
        var payload: [String: Any] = [
            "model": model,
            "stream": true,
            "messages": messages.map { msg -> [String: Any] in
                var dict: [String: Any] = [
                    "role": msg.role.rawValue,
                    "content": msg.content
                ]
                if let invocation = msg.toolInvocation {
                    dict["tool_calls"] = [[
                        "id": "call_\(msg.id.uuidString.prefix(8))",
                        "type": "function",
                        "function": [
                            "name": invocation.name,
                            "arguments": invocation.argumentsJSON
                        ]
                    ]]
                }
                return dict
            }
        ]

        if let tools = tools, !tools.isEmpty {
            payload["tools"] = tools.compactMap { tool -> [String: Any]? in
                var functionDict: [String: Any] = [
                    "name": tool.name,
                    "description": tool.description
                ]
                if let data = tool.parametersJSON.data(using: .utf8),
                   let jsonObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    functionDict["parameters"] = jsonObject
                }
                return [
                    "type": "function",
                    "function": functionDict
                ]
            }
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (bytes, response) = try await session.bytes(for: request)

        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "HTTP \(statusCode) from \(endpoint)"])
        }

        return AsyncThrowingStream<String, Error> { continuation in
            let task = Task {
                do {
                    for try await line in bytes.lines {
                        if Task.isCancelled {
                            continuation.finish()
                            return
                        }

                        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { continue }

                        if trimmed == "data: [DONE]" {
                            break
                        }

                        guard trimmed.hasPrefix("data:") else { continue }
                        let jsonString = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                        guard let jsonData = jsonString.data(using: .utf8),
                              let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
                              let choices = json["choices"] as? [[String: Any]],
                              let firstChoice = choices.first,
                              let delta = firstChoice["delta"] as? [String: Any] else {
                            continue
                        }

                        if let textDelta = delta["content"] as? String, !textDelta.isEmpty {
                            continuation.yield(textDelta)
                        }

                        // Also detect tool_calls fragments in delta
                        if let toolCalls = delta["tool_calls"] as? [[String: Any]] {
                            for call in toolCalls {
                                if let function = call["function"] as? [String: Any] {
                                    if let name = function["name"] as? String {
                                        continuation.yield("\n[TOOL:\(name)]\n")
                                    }
                                    if let args = function["arguments"] as? String {
                                        continuation.yield(args)
                                    }
                                }
                            }
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }
}
