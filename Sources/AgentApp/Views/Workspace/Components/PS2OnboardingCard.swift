import SwiftUI
import AgentCore

/// Interactive onboarding card displayed in the workspace conversation stream when a newly initialized project is opened.
public struct PS2OnboardingCard: View {
    @Bindable var viewModel: WorkspaceViewModel
    @Environment(\.zoomState) private var zoomState

    public init(viewModel: WorkspaceViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        switch viewModel.onboardingState {
        case .awaitingDesignChoice(let projectName, let projectDescription):
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.system(size: zoomState.fontSize(18)))
                        .foregroundColor(PS2Theme.cyanGlow)
                        .shadow(color: PS2Theme.cyanGlow.opacity(0.8), radius: 6)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("PROJECT ONBOARDING: \(projectName.uppercased())")
                            .font(.system(size: zoomState.fontSize(12), design: .monospaced).weight(.bold))
                            .foregroundColor(.white)
                        Text("Repository initialized with foundational README.md")
                            .font(.system(size: zoomState.fontSize(10), design: .monospaced))
                            .foregroundColor(PS2Theme.cyanGlow.opacity(0.9))
                    }

                    Spacer()
                }

                Divider().background(PS2Theme.cardBorder)

                Text("Would you like the autonomous agent to draft a formal technical architecture specification into 'docs/designs/spec.md' before writing code, or skip design and enter the workspace directly?")
                    .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                    .foregroundColor(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)

                if !projectDescription.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("INITIAL CHARTER:")
                            .font(.system(size: zoomState.fontSize(9), design: .monospaced).bold())
                            .foregroundColor(.white.opacity(0.5))
                        Text(projectDescription)
                            .font(.system(size: zoomState.fontSize(10), design: .monospaced))
                            .foregroundColor(.white.opacity(0.75))
                            .lineLimit(3)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.3))
                    .cornerRadius(4)
                }

                Divider().background(PS2Theme.cardBorder)

                HStack(spacing: 12) {
                    Button(action: {
                        viewModel.startArchitectureSpecification(
                            projectName: projectName,
                            description: projectDescription
                        )
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "pencil.and.outline")
                            Text("DRAFT ARCHITECTURE SPEC")
                        }
                    }
                    .buttonStyle(PS2ButtonStyle(isProminent: true))

                    Button(action: {
                        viewModel.dismissOnboardingToIdle()
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.forward")
                            Text("START CODING DIRECTLY")
                        }
                    }
                    .buttonStyle(PS2ButtonStyle(isProminent: false))
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(red: 0x08 / 255.0, green: 0x0E / 255.0, blue: 0x22 / 255.0).opacity(0.94))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(
                        LinearGradient(
                            colors: [PS2Theme.cyanGlow.opacity(0.8), PS2Theme.royalBlue.opacity(0.5)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.2
                    )
            )
            .shadow(color: PS2Theme.cyanGlow.opacity(0.2), radius: 8)

        case .specCompleted(let specPath, _):
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: zoomState.fontSize(18)))
                        .foregroundColor(PS2Theme.emerald)
                        .shadow(color: PS2Theme.emerald.opacity(0.8), radius: 6)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("SPECIFICATION READY FOR REVIEW")
                            .font(.system(size: zoomState.fontSize(12), design: .monospaced).weight(.bold))
                            .foregroundColor(.white)
                        Text(specPath)
                            .font(.system(size: zoomState.fontSize(10), design: .monospaced))
                            .foregroundColor(PS2Theme.emerald)
                    }

                    Spacer()
                }

                Divider().background(PS2Theme.cardBorder)

                Text("The agent has drafted the formal technical specification and linked it from README.md. The document is open in the Code Viewer pane for inspection. Would you like the agent to begin Milestone 1 implementation, or remain idle?")
                    .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                    .foregroundColor(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)

                Divider().background(PS2Theme.cardBorder)

                HStack(spacing: 12) {
                    Button(action: {
                        viewModel.confirmStartImplementation()
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                            Text("START IMPLEMENTATION")
                        }
                    }
                    .buttonStyle(PS2ButtonStyle(isProminent: true))

                    Button(action: {
                        viewModel.dismissOnboardingToIdle()
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "pause.fill")
                            Text("REVIEW & KEEP IDLE")
                        }
                    }
                    .buttonStyle(PS2ButtonStyle(isProminent: false))
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(red: 0x06 / 255.0, green: 0x14 / 255.0, blue: 0x18 / 255.0).opacity(0.94))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(
                        LinearGradient(
                            colors: [PS2Theme.emerald.opacity(0.8), PS2Theme.cyanGlow.opacity(0.5)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.2
                    )
            )
            .shadow(color: PS2Theme.emerald.opacity(0.25), radius: 8)

        default:
            EmptyView()
        }
    }
}
