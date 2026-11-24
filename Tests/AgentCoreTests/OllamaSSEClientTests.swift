import XCTest
@testable import AgentCore

final class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var responseData: Data = Data()
    nonisolated(unsafe) static var responseStatusCode: Int = 200

    override class func canInit(with request: URLRequest) -> Bool {
        return true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        return request
    }

    override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: Self.responseStatusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "text/event-stream"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.responseData)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class OllamaSSEClientTests: XCTestCase {
    var session: URLSession!

    override func setUp() {
        super.setUp()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        session = URLSession(configuration: config)
    }

    func testStreamChatYieldsTokens() async throws {
        let ssePayload = """
        data: {"choices":[{"delta":{"content":"Hello"}}]}
        data: {"choices":[{"delta":{"content":" world"}}]}
        data: [DONE]
        """
        MockURLProtocol.responseData = ssePayload.data(using: .utf8)!
        MockURLProtocol.responseStatusCode = 200

        let client = OllamaSSEClient(session: session)
        let stream = try await client.streamChat(
            messages: [ChatMessage(role: .user, content: "Hi")],
            tools: nil
        )

        var collected: [String] = []
        for try await token in stream {
            collected.append(token)
        }

        XCTAssertEqual(collected.joined(), "Hello world")
    }

    func testStreamChatYieldsToolCalls() async throws {
        let ssePayload = """
        data: {"choices":[{"delta":{"tool_calls":[{"function":{"name":"read_file","arguments":"{\\"path\\": \\"main.swift\\"}"}}]}}]}
        data: [DONE]
        """
        MockURLProtocol.responseData = ssePayload.data(using: .utf8)!
        MockURLProtocol.responseStatusCode = 200

        let client = OllamaSSEClient(session: session)
        let stream = try await client.streamChat(
            messages: [ChatMessage(role: .user, content: "Read main")],
            tools: nil
        )

        var collected: [String] = []
        for try await token in stream {
            collected.append(token)
        }

        let fullOutput = collected.joined()
        XCTAssertTrue(fullOutput.contains("[TOOL:read_file]"))
        XCTAssertTrue(fullOutput.contains("main.swift"))
    }
}
