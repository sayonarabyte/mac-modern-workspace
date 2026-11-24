import SwiftUI
import AgentCore

public enum SettingsTab: String, CaseIterable, Identifiable {
    case appearance = "Appearance & Theme"
    case inference = "LLM Inference"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .appearance: return "paintbrush.fill"
        case .inference: return "cpu.fill"
        }
    }
}

/// Dedicated Settings Surface for visual personalization, wallpaper library, and LLM endpoint routing.
public struct SettingsView: View {
    let coordinator: LLMInferenceCoordinator
    let onBack: () -> Void

    @Environment(\.themeState) private var themeState
    @Environment(\.zoomState) private var zoomState
    @State private var activeTab: SettingsTab = .appearance

    public init(coordinator: LLMInferenceCoordinator, onBack: @escaping () -> Void) {
        self.coordinator = coordinator
        self.onBack = onBack
    }

    public var body: some View {
        ZStack {
            // Ambient PS2 Cosmic Background
            PS2CosmicBackgroundView()

            VStack(spacing: 0) {
                // Top Header with Navigation Tabs and Back Button
                HStack(spacing: max(10, round(16 * zoomState.scale))) {
                    Button(action: onBack) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: zoomState.fontSize(12), weight: .bold))
                            Text("HOME DECK")
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                        }
                    }
                    .buttonStyle(PS2ButtonStyle(isProminent: false))

                    Divider()
                        .frame(height: max(16, round(20 * zoomState.scale)))
                        .background(PS2Theme.cardBorder)

                    // Tab Switcher
                    HStack(spacing: max(6, round(8 * zoomState.scale))) {
                        ForEach(SettingsTab.allCases) { tab in
                            let isSelected = activeTab == tab
                            Button(action: {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    activeTab = tab
                                }
                            }) {
                                HStack(spacing: 6) {
                                    Image(systemName: tab.iconName)
                                        .font(.system(size: zoomState.fontSize(12)))
                                    Text(tab.rawValue.uppercased())
                                        .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                                }
                                .padding(.horizontal, max(10, round(14 * zoomState.scale)))
                                .padding(.vertical, max(5, round(7 * zoomState.scale)))
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(isSelected ? PS2Theme.royalBlue.opacity(0.6) : Color.white.opacity(0.06))
                                )
                                .foregroundColor(isSelected ? Color(hex: themeState.tokens.accentGlowHex) : .white.opacity(0.65))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(isSelected ? Color(hex: themeState.tokens.accentGlowHex) : Color.clear, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Spacer()

                    Text("SYSTEM SETTINGS")
                        .font(.system(size: zoomState.fontSize(13), design: .monospaced).bold())
                        .foregroundColor(.white.opacity(0.85))
                }
                .padding(.horizontal, max(16, round(24 * zoomState.scale)))
                .padding(.vertical, max(8, round(12 * zoomState.scale)))
                .background(Color.black.opacity(0.4))

                Divider().background(PS2Theme.cardBorder)

                // Tab Content
                Group {
                    switch activeTab {
                    case .appearance:
                        AppearanceSettingsTabView()
                    case .inference:
                        InferenceSettingsTabView(coordinator: coordinator)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
