import SwiftUI
import Foundation
import AgentCore

/// UI Coordinator for LLM inference endpoint configuration and health diagnostics.
/// Dispatches asynchronous network probes via `InferenceEndpointProbe` without blocking user persistence.
@Observable
@MainActor
public final class LLMInferenceCoordinator {
    public var probeStatus: DiagnosticStatus = .idle
    public var activeModel: String
    public var baseURL: String
    public var model: String
    public var apiKey: String
    public var maxTurns: Int

    public init() {
        let store = AppSettingsStore.shared
        let settings = store.load().inference
        self.activeModel = settings.model
        self.baseURL = settings.baseURL
        self.model = settings.model
        self.apiKey = store.getApiKey() ?? ""
        self.maxTurns = settings.maxTurns
    }

    /// Asynchronously runs a 5.0-second ephemeral diagnostic check against the specified endpoint.
    public func testConnection(baseURL: String, model: String, apiKey: String?) async {
        guard probeStatus != .testing else { return }
        self.probeStatus = .testing
        let probe = InferenceEndpointProbe()
        let cleanKey = (apiKey?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? apiKey : nil
        let status = await probe.probe(baseURL: baseURL, model: model, apiKey: cleanKey)
        self.probeStatus = status
    }

    /// Persists the inference configuration immediately without blocking on network connectivity.
    public func saveSettings(baseURL: String, model: String, apiKey: String?, maxTurns: Int = 25) {
        let store = AppSettingsStore.shared
        let trimmedURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasCustomKey = !(cleanKey?.isEmpty ?? true)
        let validTurns = max(1, maxTurns)

        let inference = LLMInferenceSettings(
            baseURL: trimmedURL,
            model: trimmedModel,
            hasCustomApiKey: hasCustomKey,
            maxTurns: validTurns
        )
        store.saveInference(inference)
        try? store.saveApiKey(hasCustomKey ? cleanKey : nil)

        self.activeModel = trimmedModel
        self.baseURL = trimmedURL
        self.model = trimmedModel
        self.apiKey = cleanKey ?? ""
        self.maxTurns = validTurns

        // If probe succeeded, record as last known good configuration
        if case .connected = probeStatus {
            var all = store.load()
            all.lastKnownGoodInference = inference
            // store updated
        }
    }
}
