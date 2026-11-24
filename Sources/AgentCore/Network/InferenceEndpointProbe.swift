import Foundation

/// Connectivity and health diagnosis state for local and remote LLM endpoints.
public enum DiagnosticStatus: Sendable, Equatable {
    case idle
    case testing
    case connected(latencyMs: Int, modelFound: Bool)
    case unreachable(code: Int?, reason: String)
}

/// Headless service validating URL syntax, deriving route endpoints, and performing asynchronous health probes.
public final class InferenceEndpointProbe: Sendable {
    public init() {}

    /// Validates URL syntax and returns derived endpoints for completions, OpenAI models probe, and Ollama tags probe.
    public static func validateAndNormalizeBaseURL(_ raw: String) -> (isValid: Bool, completionsURL: URL?, openAIProbeURL: URL?, ollamaProbeURL: URL?) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              components.host != nil else {
            return (false, nil, nil, nil)
        }

        var normalizedString = trimmed
        while normalizedString.hasSuffix("/") {
            normalizedString.removeLast()
        }

        guard let baseURL = URL(string: normalizedString) else {
            return (false, nil, nil, nil)
        }

        let completionsURL: URL
        let openAIProbeURL: URL
        if baseURL.path.hasSuffix("/v1") {
            completionsURL = baseURL.appendingPathComponent("chat/completions")
            openAIProbeURL = baseURL.appendingPathComponent("models")
        } else {
            completionsURL = baseURL.appendingPathComponent("v1/chat/completions")
            openAIProbeURL = baseURL.appendingPathComponent("v1/models")
        }

        let rootURL: URL
        if baseURL.path.hasSuffix("/v1") {
            rootURL = baseURL.deletingLastPathComponent()
        } else {
            rootURL = baseURL
        }
        let ollamaProbeURL = rootURL.appendingPathComponent("api/tags")

        return (true, completionsURL, openAIProbeURL, ollamaProbeURL)
    }

    /// Instance wrapper for syntactic URL validation and route derivation.
    public func validateAndNormalizeBaseURL(_ raw: String) -> (isValid: Bool, completionsURL: URL?, openAIProbeURL: URL?, ollamaProbeURL: URL?) {
        Self.validateAndNormalizeBaseURL(raw)
    }

    /// Performs a non-blocking asynchronous health check probe against the configured base URL.
    public func probe(
        baseURL: String,
        model: String,
        apiKey: String? = nil,
        timeout: TimeInterval = 5.0
    ) async -> DiagnosticStatus {
        let (isValid, _, openAIProbeURL, ollamaProbeURL) = Self.validateAndNormalizeBaseURL(baseURL)
        guard isValid, let openAIURL = openAIProbeURL, let ollamaURL = ollamaProbeURL else {
            return .unreachable(code: 400, reason: "Invalid Base URL: Must be http:// or https:// with valid host.")
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        let session = URLSession(configuration: config)

        let startTime = DispatchTime.now()

        // 1. Probe OpenAI format endpoint (/models)
        do {
            var request = URLRequest(url: openAIURL)
            request.httpMethod = "GET"
            if let key = apiKey, !key.isEmpty {
                request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            }

            let (data, response) = try await session.data(for: request)
            let endTime = DispatchTime.now()
            let latencyMs = Int(Double(endTime.uptimeNanoseconds - startTime.uptimeNanoseconds) / 1_000_000)

            if let httpResponse = response as? HTTPURLResponse {
                if (200...299).contains(httpResponse.statusCode) {
                    let modelFound = parseOpenAIModels(data: data, targetModel: model)
                    return .connected(latencyMs: max(1, latencyMs), modelFound: modelFound)
                } else if httpResponse.statusCode == 404 {
                    // Fall back to Ollama /api/tags
                    return await probeOllama(session: session, url: ollamaURL, model: model, startTime: startTime)
                } else {
                    return .unreachable(code: httpResponse.statusCode, reason: "HTTP \(httpResponse.statusCode)")
                }
            }
        } catch {
            // Try Ollama probe on error as fallback
            return await probeOllama(session: session, url: ollamaURL, model: model, startTime: startTime)
        }

        return .unreachable(code: nil, reason: "Connection failed")
    }

    private func probeOllama(
        session: URLSession,
        url: URL,
        model: String,
        startTime: DispatchTime
    ) async -> DiagnosticStatus {
        do {
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            let (data, response) = try await session.data(for: request)
            let endTime = DispatchTime.now()
            let latencyMs = Int(Double(endTime.uptimeNanoseconds - startTime.uptimeNanoseconds) / 1_000_000)

            if let httpResponse = response as? HTTPURLResponse {
                if (200...299).contains(httpResponse.statusCode) {
                    let modelFound = parseOllamaModels(data: data, targetModel: model)
                    return .connected(latencyMs: max(1, latencyMs), modelFound: modelFound)
                } else {
                    return .unreachable(code: httpResponse.statusCode, reason: "HTTP \(httpResponse.statusCode) from /api/tags")
                }
            }
        } catch let err as URLError {
            if err.code == .timedOut {
                return .unreachable(code: nil, reason: "Connection timed out (5.0s)")
            } else if err.code == .cannotConnectToHost {
                return .unreachable(code: nil, reason: "Cannot connect to host")
            }
            return .unreachable(code: nil, reason: err.localizedDescription)
        } catch {
            return .unreachable(code: nil, reason: error.localizedDescription)
        }
        return .unreachable(code: nil, reason: "Endpoint unreachable")
    }

    private func parseOpenAIModels(data: Data, targetModel: String) -> Bool {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataArray = json["data"] as? [[String: Any]] else {
            return false
        }
        return dataArray.contains { dict in
            if let id = dict["id"] as? String {
                return id == targetModel || id.contains(targetModel)
            }
            return false
        }
    }

    private func parseOllamaModels(data: Data, targetModel: String) -> Bool {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let modelsArray = json["models"] as? [[String: Any]] else {
            return false
        }
        return modelsArray.contains { dict in
            if let name = dict["name"] as? String {
                return name == targetModel || name.hasPrefix("\(targetModel):") || targetModel.hasPrefix("\(name):")
            }
            return false
        }
    }
}
