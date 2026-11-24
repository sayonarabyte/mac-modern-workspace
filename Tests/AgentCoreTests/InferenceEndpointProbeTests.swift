import XCTest
@testable import AgentCore

final class InferenceEndpointProbeTests: XCTestCase {

    func testValidateAndNormalizeBaseURL() {
        let probe = InferenceEndpointProbe()

        // 1. Valid OpenAI standard with trailing slash
        let res1 = probe.validateAndNormalizeBaseURL("http://localhost:11434/v1/")
        XCTAssertTrue(res1.isValid)
        XCTAssertEqual(res1.completionsURL?.absoluteString, "http://localhost:11434/v1/chat/completions")
        XCTAssertEqual(res1.openAIProbeURL?.absoluteString, "http://localhost:11434/v1/models")
        XCTAssertEqual(res1.ollamaProbeURL?.absoluteString, "http://localhost:11434/api/tags")

        // 2. Valid URL without /v1 suffix
        let res2 = probe.validateAndNormalizeBaseURL("http://localhost:11434")
        XCTAssertTrue(res2.isValid)
        XCTAssertEqual(res2.completionsURL?.absoluteString, "http://localhost:11434/v1/chat/completions")
        XCTAssertEqual(res2.openAIProbeURL?.absoluteString, "http://localhost:11434/v1/models")
        XCTAssertEqual(res2.ollamaProbeURL?.absoluteString, "http://localhost:11434/api/tags")

        // 3. Valid HTTPS remote server with custom path
        let res3 = probe.validateAndNormalizeBaseURL("https://api.openai.com/v1")
        XCTAssertTrue(res3.isValid)
        XCTAssertEqual(res3.completionsURL?.absoluteString, "https://api.openai.com/v1/chat/completions")
        XCTAssertEqual(res3.openAIProbeURL?.absoluteString, "https://api.openai.com/v1/models")

        // 4. Invalid schemes or empty strings
        let res4 = probe.validateAndNormalizeBaseURL("")
        XCTAssertFalse(res4.isValid)

        let res5 = probe.validateAndNormalizeBaseURL("ftp://not-supported.org")
        XCTAssertFalse(res5.isValid)

        let res6 = probe.validateAndNormalizeBaseURL("just a string without url")
        XCTAssertFalse(res6.isValid)
    }

    func testOpenAIModelCatalogParsing() throws {
        let json = """
        {
            "object": "list",
            "data": [
                {"id": "gpt-4o", "object": "model"},
                {"id": "qwen2.5-coder-32b", "object": "model"}
            ]
        }
        """
        let data = Data(json.utf8)
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let items = root?["data"] as? [[String: Any]] ?? []
        let ids = items.compactMap { $0["id"] as? String }

        XCTAssertTrue(ids.contains("qwen2.5-coder-32b"))
        XCTAssertTrue(ids.contains("gpt-4o"))
        XCTAssertFalse(ids.contains("gemma4:latest"))
    }

    func testOllamaTagCatalogParsing() throws {
        let json = """
        {
            "models": [
                {"name": "gemma4:latest", "model": "gemma4:latest", "size": 5000000},
                {"name": "llama3.2:latest", "model": "llama3.2:latest", "size": 2000000}
            ]
        }
        """
        let data = Data(json.utf8)
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let models = root?["models"] as? [[String: Any]] ?? []
        let names = models.compactMap { $0["name"] as? String }

        XCTAssertTrue(names.contains("gemma4:latest"))
        XCTAssertTrue(names.contains("llama3.2:latest"))
        XCTAssertFalse(names.contains("gpt-4o"))
    }

    func testProbeInvalidURLReturnsUnreachable() async {
        let probe = InferenceEndpointProbe()
        let status = await probe.probe(baseURL: "invalid-url", model: "any-model")
        XCTAssertEqual(status, DiagnosticStatus.unreachable(code: 400, reason: "Invalid Base URL: Must be http:// or https:// with valid host."))
    }
}
