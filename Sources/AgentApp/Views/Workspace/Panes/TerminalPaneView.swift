import SwiftUI

/// Embedded collapsible terminal runner pane executing local shell commands directly in the project directory.
public struct TerminalPaneView: View {
    @Bindable var runner: WorkspaceTerminalRunner
    @Environment(\.zoomState) private var zoomState
    public let onClose: () -> Void

    @State private var commandInput: String = ""
    @State private var historyIndex: Int = -1
    @FocusState private var isInputFocused: Bool

    public init(runner: WorkspaceTerminalRunner, onClose: @escaping () -> Void) {
        self.runner = runner
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Terminal Header
            HStack(spacing: 10) {
                Image(systemName: "terminal.fill")
                    .foregroundColor(PS2Theme.cyanGlow)
                    .font(.system(size: zoomState.fontSize(12)))

                Text("WORKSPACE TERMINAL")
                    .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                    .foregroundColor(.white)

                if runner.isRunning {
                    HStack(spacing: 6) {
                        ProgressView()
                            .scaleEffect(0.6)
                        Text("RUNNING")
                            .font(.system(size: zoomState.fontSize(9), design: .monospaced).bold())
                            .foregroundColor(PS2Theme.cyanGlow)
                    }
                }

                Spacer()

                Button("CLEAR") {
                    runner.clear()
                }
                .buttonStyle(PS2ButtonStyle(isProminent: false))

                if runner.isRunning {
                    Button("HALT") {
                        runner.terminate()
                    }
                    .buttonStyle(PS2ButtonStyle(isProminent: false))
                }

                Button(action: onClose) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.down")
                        Text("CLOSE")
                    }
                    .font(.system(size: 10, design: .monospaced).bold())
                    .foregroundColor(.white.opacity(0.7))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .frame(height: max(34, round(38 * zoomState.scale)))
            .background(Color.black.opacity(0.35))

            Divider().background(PS2Theme.cardBorder)

            // Console output buffer
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(runner.outputHistory.enumerated()), id: \.offset) { index, line in
                            Text(line)
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                                .foregroundColor(line.hasPrefix("$") ? PS2Theme.cyanGlow : (line.contains("error") || line.contains("failed") ? Color.red.opacity(0.9) : .white.opacity(0.85)))
                                .textSelection(.enabled)
                                .id(index)
                        }
                    }
                    .padding(10)
                }
                .background(Color.black.opacity(0.35))
                .onChange(of: runner.outputHistory.count) { _, count in
                    if count > 0 {
                        proxy.scrollTo(count - 1, anchor: .bottom)
                    }
                }
            }

            Divider().background(PS2Theme.cardBorder)

            // Interactive command prompt
            HStack(spacing: 8) {
                Text("$")
                    .font(.system(size: zoomState.fontSize(12), design: .monospaced).bold())
                    .foregroundColor(PS2Theme.cyanGlow)

                TextField("", text: $commandInput, prompt: Text("Enter command (e.g. swift test, git status)...").foregroundColor(.white.opacity(0.4)))
                    .focused($isInputFocused)
                    .textFieldStyle(.plain)
                    .font(.system(size: zoomState.fontSize(12), design: .monospaced))
                    .foregroundColor(.white)
                    .tint(PS2Theme.cyanGlow)
                    .onSubmit {
                        executeCurrentCommand()
                    }

                Button("RUN") {
                    executeCurrentCommand()
                }
                .buttonStyle(PS2ButtonStyle(isProminent: true))
                .disabled(runner.isRunning || commandInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.45))
        }
        .frame(height: max(180, round(220 * zoomState.scale)))
        .background(PS2Theme.glassBackground.opacity(0.65))
    }

    private func executeCurrentCommand() {
        let cmd = commandInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        commandInput = ""
        historyIndex = -1
        runner.runCommand(cmd)
    }
}
