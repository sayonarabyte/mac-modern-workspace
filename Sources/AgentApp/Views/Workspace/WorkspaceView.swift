import SwiftUI
import AgentCore

/// Interactive, modular multi-pane workspace with human-in-the-loop file approval and terminal drawer.
public struct WorkspaceView: View {
    @Bindable var viewModel: WorkspaceViewModel
    @Environment(\.zoomState) private var zoomState
    public var onBack: (() -> Void)?

    public init(viewModel: WorkspaceViewModel, onBack: (() -> Void)? = nil) {
        self.viewModel = viewModel
        self.onBack = onBack
    }

    public var body: some View {
        ZStack {
            // Cosmic smoky background
            PS2CosmicBackgroundView()

            VStack(spacing: 0) {
                // Workspace Top Bar
                HStack(spacing: max(10, round(12 * zoomState.scale))) {
                    if let onBack = onBack {
                        Button(action: onBack) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: zoomState.fontSize(13), weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .buttonStyle(.borderless)

                        Text("|")
                            .font(.system(size: zoomState.fontSize(13)))
                            .foregroundColor(.white.opacity(0.35))
                            .padding(.horizontal, 4)
                    }

                    // Project indicator
                    Text(viewModel.workspaceURL.lastPathComponent)
                        .font(.system(size: zoomState.fontSize(13)))
                        .foregroundColor(.white)

                    Spacer()

                    // View Menu
                    Menu {
                        Section("Panes") {
                            Button(action: { viewModel.layoutState.togglePane(.fileTree) }) {
                                Label("Directory", systemImage: viewModel.layoutState.isPaneVisible(.fileTree) ? "checkmark" : "")
                            }

                            Button(action: { viewModel.layoutState.togglePane(.codeViewer) }) {
                                Label("Code Viewer", systemImage: viewModel.layoutState.isPaneVisible(.codeViewer) ? "checkmark" : "")
                            }

                            Button(action: { viewModel.layoutState.togglePane(.chatStream) }) {
                                Label("Agent Chat", systemImage: viewModel.layoutState.isPaneVisible(.chatStream) ? "checkmark" : "")
                            }

                            Button(action: { viewModel.layoutState.togglePane(.editorSpace) }) {
                                Label("Editor Space", systemImage: viewModel.layoutState.isPaneVisible(.editorSpace) ? "checkmark" : "")
                            }
                        }

                        Section("Drawers") {
                            Button(action: { viewModel.layoutState.isTerminalOpen.toggle() }) {
                                Label("Terminal Drawer", systemImage: viewModel.layoutState.isTerminalOpen ? "checkmark" : "")
                            }
                        }

                        Divider()

                        Button("Reset Default Layout") {
                            viewModel.layoutState.resetToDefault()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "macwindow.on.rectangle")
                            Text("VIEW")
                            Image(systemName: "chevron.down")
                                .font(.system(size: zoomState.fontSize(9)))
                        }
                        .font(.system(size: zoomState.fontSize(13)))
                        .foregroundColor(.white)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    // Quick Terminal toggle button
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            viewModel.layoutState.isTerminalOpen.toggle()
                        }
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "terminal.fill")
                                .foregroundColor(viewModel.layoutState.isTerminalOpen ? PS2Theme.cyanGlow : .white)
                            Text("TERMINAL")
                                .foregroundColor(viewModel.layoutState.isTerminalOpen ? PS2Theme.cyanGlow : .white)
                        }
                        .font(.system(size: zoomState.fontSize(13)))
                    }
                    .buttonStyle(.borderless)
                    .fixedSize()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, max(8, round(10 * zoomState.scale)))
                .background(Color.black.opacity(0.45))

                Divider().background(PS2Theme.cardBorder)

                // Modular Panes Canvas
                if viewModel.layoutState.visiblePanes.isEmpty {
                    VStack(spacing: 16) {
                        Spacer()
                        Image(systemName: "macwindow.badge.plus")
                            .font(.system(size: 42))
                            .foregroundColor(.white.opacity(0.3))
                        Text("All panes are closed.")
                            .font(.system(size: 14, design: .monospaced).bold())
                            .foregroundColor(.white.opacity(0.7))
                        Button("Restore Default Layout") {
                            viewModel.layoutState.resetToDefault()
                        }
                        .buttonStyle(PS2ButtonStyle(isProminent: true))
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    HSplitView {
                        ForEach(viewModel.layoutState.visiblePanes) { pane in
                            switch pane {
                            case .fileTree:
                                FileTreePaneView(viewModel: viewModel)
                            case .codeViewer:
                                CodeViewerPaneView(viewModel: viewModel)
                            case .chatStream:
                                ChatStreamPaneView(viewModel: viewModel)
                            case .editorSpace:
                                EditorSpaceView(viewModel: viewModel.editorSpaceVM, workspaceViewModel: viewModel)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // Collapsible Bottom Terminal Drawer
                if viewModel.layoutState.isTerminalOpen {
                    Divider().background(PS2Theme.cyanGlow.opacity(0.6))
                    TerminalPaneView(runner: viewModel.terminalRunner, onClose: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            viewModel.layoutState.isTerminalOpen = false
                        }
                    })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }
}
