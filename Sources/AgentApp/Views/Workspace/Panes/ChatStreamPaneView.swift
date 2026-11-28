import SwiftUI
import AgentCore

/// Interactive agent conversation stream pane with prompt entry and inline approval cards.
public struct ChatStreamPaneView: View {
    @Bindable var viewModel: WorkspaceViewModel
    @Environment(\.zoomState) private var zoomState
    @FocusState private var isPromptFocused: Bool

    public init(viewModel: WorkspaceViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .foregroundColor(PS2Theme.cyanGlow)
                    .font(.system(size: zoomState.fontSize(12)))

                Text("AGENT CHAT")
                    .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                    .foregroundColor(.white)

                Spacer()

                if viewModel.isExecuting {
                    Button("HALT") {
                        viewModel.cancel()
                    }
                    .font(.system(size: zoomState.fontSize(13)))
                    .foregroundColor(.white.opacity(0.85))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.red.opacity(0.35))
                    .cornerRadius(4)
                }

                // Shift controls
                Button(action: { viewModel.layoutState.shiftPaneLeft(.chatStream) }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.6))

                Button(action: { viewModel.layoutState.shiftPaneRight(.chatStream) }) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.6))

                // Close button
                Button(action: { viewModel.layoutState.closePane(.chatStream) }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .frame(height: max(34, round(38 * zoomState.scale)))
            .background(Color.black.opacity(0.35))

            Divider().background(PS2Theme.cardBorder)

            // Conversation transcript
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        // Project onboarding card for new projects
                        if viewModel.onboardingState != .idle {
                            PS2OnboardingCard(viewModel: viewModel)
                                .id("onboarding_card")
                        }

                        // Pending architectural graph proposal card
                        if let graphProposal = viewModel.pendingGraphProposal {
                            PS2GraphProposalCard(
                                proposal: graphProposal,
                                onApprove: {
                                    viewModel.approveGraphProposal(graphProposal)
                                },
                                onReject: { reason in
                                    viewModel.rejectGraphProposal(graphProposal, reason: reason)
                                }
                            )
                            .id("graph_proposal_card")
                        }

                        ForEach(viewModel.messages) { message in
                            PS2MessageBubble(message: message)
                                .id(message.id)
                        }

                        // Inline approval card when approval is pending
                        if let proposal = viewModel.pendingProposal {
                            PS2ApprovalCard(
                                proposal: proposal,
                                onApprove: {
                                    viewModel.approvePendingChange()
                                },
                                onReject: {
                                    viewModel.rejectPendingChange()
                                }
                            )
                            .id("approval_card_\(proposal.id)")
                        }

                        // Agent active working / typing status indicator
                        if viewModel.isExecuting && viewModel.pendingProposal == nil {
                            HStack(spacing: 10) {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(PS2Theme.cyanGlow)
                                        .frame(width: 6, height: 6)
                                        .shadow(color: PS2Theme.cyanGlow, radius: 4)
                                    Circle()
                                        .fill(PS2Theme.cyanGlow.opacity(0.65))
                                        .frame(width: 6, height: 6)
                                    Circle()
                                        .fill(PS2Theme.cyanGlow.opacity(0.35))
                                        .frame(width: 6, height: 6)
                                }

                                Text(viewModel.statusText.isEmpty ? "Agent is working..." : viewModel.statusText)
                                    .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                                    .foregroundColor(PS2Theme.cyanGlow)

                                Spacer()

                                ProgressView()
                                    .controlSize(.small)
                                    .colorScheme(.dark)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color(red: 0x0A / 255.0, green: 0x12 / 255.0, blue: 0x24 / 255.0).opacity(0.85))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(PS2Theme.cyanGlow.opacity(0.4), lineWidth: 1)
                            )
                            .shadow(color: PS2Theme.cyanGlow.opacity(0.2), radius: 6)
                            .id("agent_working_indicator")
                        }
                    }
                    .padding(16)
                }
                .onChange(of: viewModel.messages.count) { _, _ in
                    if let last = viewModel.messages.last {
                        withAnimation {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: viewModel.isExecuting) { _, isExec in
                    if isExec {
                        withAnimation {
                            proxy.scrollTo("agent_working_indicator", anchor: .bottom)
                        }
                    }
                }
                .onChange(of: viewModel.statusText) { _, _ in
                    if viewModel.isExecuting {
                        withAnimation {
                            proxy.scrollTo("agent_working_indicator", anchor: .bottom)
                        }
                    }
                }
                .onChange(of: viewModel.pendingProposal?.id) { _, newID in
                    if let newID = newID {
                        withAnimation {
                            proxy.scrollTo("approval_card_\(newID)", anchor: .bottom)
                        }
                    }
                }
            }

            Divider().background(PS2Theme.cardBorder)

            // Prompt Input Box
            HStack(spacing: 10) {
                TextField(
                    "",
                    text: $viewModel.promptText,
                    prompt: Text("Enter prompt for the agent...").foregroundColor(.white.opacity(0.45))
                )
                .focused($isPromptFocused)
                .textFieldStyle(.plain)
                .font(.system(size: zoomState.fontSize(13), design: .monospaced))
                .foregroundColor(.white)
                .tint(PS2Theme.cyanGlow)
                .padding(10)
                .background(Color.black.opacity(0.45))
                .cornerRadius(6)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(isPromptFocused ? PS2Theme.cyanGlow : PS2Theme.cardBorder, lineWidth: 1)
                )
                .onSubmit {
                    viewModel.submitPrompt()
                }

                Button("EXECUTE") {
                    viewModel.submitPrompt()
                }
                .buttonStyle(PS2ButtonStyle(isProminent: true))
                .disabled(viewModel.isExecuting || viewModel.promptText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(14)
            .background(Color.black.opacity(0.35))
        }
        .frame(minWidth: 320, maxWidth: .infinity)
        .background(PS2Theme.glassBackground.opacity(0.65))
    }
}
