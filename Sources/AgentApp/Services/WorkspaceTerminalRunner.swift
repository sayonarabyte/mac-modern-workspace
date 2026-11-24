import Foundation

/// Manages interactive command execution in an embedded terminal session.
@Observable
@MainActor
public final class WorkspaceTerminalRunner {
    public let workspaceURL: URL
    public private(set) var outputHistory: [String] = []
    public private(set) var commandHistory: [String] = []
    public private(set) var isRunning: Bool = false

    private var activeProcess: Process?

    public init(workspaceURL: URL) {
        self.workspaceURL = workspaceURL
        self.outputHistory.append("PS2 Command Terminal ready. Target: \(workspaceURL.path)")
        self.outputHistory.append("Type commands (e.g. 'swift test', 'ls -la', 'git status') and press Enter.")
    }

    /// Executes a shell command inside the workspace directory.
    public func runCommand(_ command: String) {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if commandHistory.last != trimmed {
            commandHistory.append(trimmed)
        }

        // Built-in clear command
        if trimmed == "clear" || trimmed == "cls" {
            clear()
            return
        }

        outputHistory.append("$ \(trimmed)")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-c", trimmed]
        process.currentDirectoryURL = workspaceURL

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = outputPipe

        self.activeProcess = process
        self.isRunning = true

        let fileHandle = outputPipe.fileHandleForReading

        fileHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }

            // Handle terminal clear screen escape codes
            if text.contains("\u{1B}[2J") || text.contains("\u{1B}[H") || text.contains("[H[2J") {
                Task { @MainActor [weak self] in
                    self?.clear()
                }
                return
            }

            // Strip raw ANSI escape sequences
            let sanitized = text.replacingOccurrences(
                of: #"\x1B\[[0-?]*[ -/]*[@-~]"#,
                with: "",
                options: .regularExpression
            )

            let lines = sanitized.components(separatedBy: .newlines).filter { !$0.isEmpty }
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                for line in lines {
                    self.outputHistory.append(line)
                }
            }
        }

        process.terminationHandler = { [weak self] proc in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                fileHandle.readabilityHandler = nil
                self.isRunning = false
                self.activeProcess = nil
                let status = proc.terminationStatus
                if status != 0 {
                    self.outputHistory.append("[Process exited with code \(status)]")
                }
            }
        }

        do {
            try process.run()
        } catch {
            outputHistory.append("Failed to execute command: \(error.localizedDescription)")
            self.isRunning = false
            self.activeProcess = nil
        }
    }

    /// Clears the terminal output buffer.
    public func clear() {
        outputHistory.removeAll()
    }

    /// Terminates the actively running process if any.
    public func terminate() {
        if let proc = activeProcess, proc.isRunning {
            proc.terminate()
            outputHistory.append("[Execution halted by user]")
        }
        isRunning = false
        activeProcess = nil
    }
}
