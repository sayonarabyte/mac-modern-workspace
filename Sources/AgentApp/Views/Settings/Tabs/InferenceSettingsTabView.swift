import SwiftUI
import AgentCore

/// Inference settings tab for local and remote LLM endpoint management with live non-blocking health checks.
public struct InferenceSettingsTabView: View {
    @Bindable var coordinator: LLMInferenceCoordinator
    @Environment(\.themeState) private var themeState
    @Environment(\.zoomState) private var zoomState

    @State private var baseURLInput: String = ""
    @State private var modelInput: String = ""
    @State private var apiKeyInput: String = ""
    @State private var maxTurnsInput: String = "25"
    @State private var saveNotice: String?

    public init(coordinator: LLMInferenceCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: max(14, round(20 * zoomState.scale))) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("LLM INFERENCE ENDPOINTS")
                        .font(.system(size: zoomState.fontSize(13), design: .monospaced).bold())
                        .foregroundColor(Color(hex: themeState.tokens.accentGlowHex))
                    Text("Configure local Ollama daemons, remote vLLM servers, or OpenAI-compatible gateways. Turn updates take effect seamlessly on the next prompt.")
                        .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                        .foregroundColor(.white.opacity(0.6))
                }

                // Configuration Form Card
                VStack(alignment: .leading, spacing: max(10, round(16 * zoomState.scale))) {
                    // Base URL Input
                    VStack(alignment: .leading, spacing: 6) {
                        Text("BASE URL")
                            .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                            .foregroundColor(.white.opacity(0.85))

                        TextField("http://localhost:11434/v1", text: $baseURLInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: zoomState.fontSize(12), design: .monospaced))
                            .foregroundColor(.white)
                            .padding(max(7, round(10 * zoomState.scale)))
                            .background(Color.black.opacity(0.5))
                            .cornerRadius(6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(PS2Theme.cardBorder, lineWidth: 1)
                            )
                        Text("Supports OpenAI standard (/v1) and Ollama endpoints.")
                            .font(.system(size: zoomState.fontSize(9.5), design: .monospaced))
                            .foregroundColor(.white.opacity(0.45))
                    }

                    // Model Identifier Input
                    VStack(alignment: .leading, spacing: 6) {
                        Text("MODEL NAME")
                            .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                            .foregroundColor(.white.opacity(0.85))

                        TextField("gemma4:latest", text: $modelInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: zoomState.fontSize(12), design: .monospaced))
                            .foregroundColor(.white)
                            .padding(max(7, round(10 * zoomState.scale)))
                            .background(Color.black.opacity(0.5))
                            .cornerRadius(6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(PS2Theme.cardBorder, lineWidth: 1)
                            )
                    }

                    // API Key Input
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("API KEY (OPTIONAL)")
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                                .foregroundColor(.white.opacity(0.85))
                            Spacer()
                            Text("Secured in macOS Keychain")
                                .font(.system(size: zoomState.fontSize(9.5), design: .monospaced))
                                .foregroundColor(.white.opacity(0.45))
                        }

                        SecureField("Bearer token for authenticated gateways...", text: $apiKeyInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: zoomState.fontSize(12), design: .monospaced))
                            .foregroundColor(.white)
                            .padding(max(7, round(10 * zoomState.scale)))
                            .background(Color.black.opacity(0.5))
                            .cornerRadius(6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(PS2Theme.cardBorder, lineWidth: 1)
                            )
                    }

                    // Agent Chat Turn Limit Input
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("AGENT CHAT TURN LIMIT")
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                                .foregroundColor(.white.opacity(0.85))
                            Spacer()
                            Text("Default: 25 turns")
                                .font(.system(size: zoomState.fontSize(9.5), design: .monospaced))
                                .foregroundColor(.white.opacity(0.45))
                        }

                        HStack(spacing: 10) {
                            TextField("25", text: $maxTurnsInput)
                                .textFieldStyle(.plain)
                                .font(.system(size: zoomState.fontSize(12), design: .monospaced))
                                .foregroundColor(.white)
                                .padding(max(7, round(10 * zoomState.scale)))
                                .background(Color.black.opacity(0.5))
                                .cornerRadius(6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(PS2Theme.cardBorder, lineWidth: 1)
                                )
                                .frame(width: max(100, round(120 * zoomState.scale)))

                            Stepper(
                                "",
                                value: Binding(
                                    get: { Int(maxTurnsInput) ?? coordinator.maxTurns },
                                    set: { maxTurnsInput = String(max(1, $0)) }
                                ),
                                in: 1...1000
                            )
                            .labelsHidden()

                            Text("turns per prompt")
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                                .foregroundColor(.white.opacity(0.6))

                            Spacer()
                        }

                        Text("Sets the maximum number of autonomous tool execution loop cycles before halting. Enter any number to set above or below 25.")
                            .font(.system(size: zoomState.fontSize(9.5), design: .monospaced))
                            .foregroundColor(.white.opacity(0.45))
                    }
                }
                .padding(max(12, round(18 * zoomState.scale)))
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(hex: themeState.tokens.cardBackgroundHex).opacity(0.75))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(PS2Theme.cardBorder, lineWidth: 1)
                )

                // Diagnostic Health Indicator
                diagnosticStatusBadge

                // Action Buttons
                HStack(spacing: max(8, round(12 * zoomState.scale))) {
                    Button(action: {
                        Task {
                            saveNotice = nil
                            await coordinator.testConnection(
                                baseURL: baseURLInput,
                                model: modelInput,
                                apiKey: apiKeyInput
                            )
                        }
                    }) {
                        HStack(spacing: 6) {
                            if case .testing = coordinator.probeStatus {
                                ProgressView()
                                    .scaleEffect(0.7)
                            } else {
                                Image(systemName: "network")
                            }
                            Text("Test Connection")
                        }
                    }
                    .buttonStyle(PS2ButtonStyle(isProminent: false))

                    Button(action: {
                        let parsedTurns = max(1, Int(maxTurnsInput.trimmingCharacters(in: .whitespaces)) ?? coordinator.maxTurns)
                        maxTurnsInput = String(parsedTurns)
                        coordinator.saveSettings(
                            baseURL: baseURLInput,
                            model: modelInput,
                            apiKey: apiKeyInput,
                            maxTurns: parsedTurns
                        )
                        saveNotice = "Configuration saved successfully."
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Save Configuration")
                        }
                    }
                    .buttonStyle(PS2ButtonStyle(isProminent: true))

                    Spacer()

                    if let notice = saveNotice {
                        Text(notice)
                            .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                            .foregroundColor(PS2Theme.emerald)
                            .transition(.opacity)
                    }
                }
            }
            .padding(max(16, round(24 * zoomState.scale)))
        }
        .onAppear {
            baseURLInput = coordinator.baseURL
            modelInput = coordinator.model
            apiKeyInput = coordinator.apiKey
            maxTurnsInput = String(coordinator.maxTurns)
        }
    }

    @ViewBuilder
    private var diagnosticStatusBadge: some View {
        HStack(spacing: 10) {
            switch coordinator.probeStatus {
            case .idle:
                Circle().fill(Color.gray).frame(width: max(6, round(8 * zoomState.scale)), height: max(6, round(8 * zoomState.scale)))
                Text("Diagnostics: Not Tested")
                    .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                    .foregroundColor(.white.opacity(0.6))

            case .testing:
                ProgressView()
                    .scaleEffect(0.6)
                Text("Testing endpoint connectivity (5.0s timeout)...")
                    .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                    .foregroundColor(.yellow)

            case .connected(let latency, let modelFound):
                Circle().fill(PS2Theme.emerald).frame(width: max(6, round(8 * zoomState.scale)), height: max(6, round(8 * zoomState.scale)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connected (\(latency)ms)")
                        .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                        .foregroundColor(PS2Theme.emerald)
                    Text(modelFound ? "Model '\(modelInput)' verified in catalog." : "⚠️ Warning: Model '\(modelInput)' not found in endpoint catalog.")
                        .font(.system(size: zoomState.fontSize(10), design: .monospaced))
                        .foregroundColor(modelFound ? .white.opacity(0.75) : .yellow)
                }

            case .unreachable(let code, let reason):
                Circle().fill(Color.red).frame(width: max(6, round(8 * zoomState.scale)), height: max(6, round(8 * zoomState.scale)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Unreachable\(code != nil ? " (HTTP \(code!))" : "")")
                        .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                        .foregroundColor(.red)
                    Text(reason)
                        .font(.system(size: zoomState.fontSize(10), design: .monospaced))
                        .foregroundColor(.white.opacity(0.6))
                }
            }
            Spacer()
        }
        .padding(max(8, round(12 * zoomState.scale)))
        .background(Color.black.opacity(0.35))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(PS2Theme.cardBorder, lineWidth: 1)
        )
    }
}
