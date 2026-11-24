import SwiftUI
import Foundation
import AgentCore

@Observable
@MainActor
public final class WorkspaceViewModel {
    public var workspaceURL: URL
    public var promptText: String = ""
    public var isExecuting: Bool = false
    public var currentTurn: Int = 0
    public var messages: [ChatMessage] = []
    public var toolLogs: [String] = []
    public var statusText: String = "Ready"
    public var activeToolName: String?
    public var fileEntries: [FileEntry] = []
    public var selectedFileURL: URL?
    public var currentFileContent: String = ""
    public var pendingProposal: DiffProposal?
    public var layoutState: WorkspaceLayoutState
    public var terminalRunner: WorkspaceTerminalRunner

    private var engine: AgentEngine
    @ObservationIgnored
    private var eventListeningTask: Task<Void, Never>?

    public init(workspaceURL: URL, llmClient: (any LLMStreamingClientProtocol)? = nil) {
        self.workspaceURL = workspaceURL
        let client: any LLMStreamingClientProtocol
        if let custom = llmClient {
            client = custom
        } else {
            let settings = AppSettingsStore.shared.load().inference
            let apiKey = AppSettingsStore.shared.getApiKey()
            let baseURL = URL(string: settings.baseURL) ?? URL(string: "http://localhost:11434/v1")!
            client = OllamaSSEClient(baseURL: baseURL, model: settings.model, apiKey: apiKey)
        }
        self.engine = AgentEngine(projectRoot: workspaceURL, llmClient: client)
        self.layoutState = WorkspaceLayoutState()
        self.terminalRunner = WorkspaceTerminalRunner(workspaceURL: workspaceURL)
        startListening()
        refreshFiles()
    }

    public func updateWorkspace(url: URL) {
        self.workspaceURL = url
        let settings = AppSettingsStore.shared.load().inference
        let apiKey = AppSettingsStore.shared.getApiKey()
        let baseURL = URL(string: settings.baseURL) ?? URL(string: "http://localhost:11434/v1")!
        let client = OllamaSSEClient(baseURL: baseURL, model: settings.model, apiKey: apiKey)
        self.engine = AgentEngine(projectRoot: url, llmClient: client)
        self.terminalRunner = WorkspaceTerminalRunner(workspaceURL: url)
        self.messages.removeAll()
        self.toolLogs.removeAll()
        self.pendingProposal = nil
        self.selectedFileURL = nil
        self.currentFileContent = ""
        startListening()
        refreshFiles()
    }

    public func selectFile(url: URL) {
        self.selectedFileURL = url
        Task {
            do {
                let fs = WorkspaceFileSystem(projectRootURL: workspaceURL)
                let relativePath = url.path.replacingOccurrences(of: workspaceURL.path + "/", with: "")
                let content = try fs.readFile(at: relativePath.isEmpty ? url.lastPathComponent : relativePath)
                self.currentFileContent = content
            } catch {
                self.currentFileContent = "(Unable to read file: \(error.localizedDescription))"
            }
        }
    }

    public func approvePendingChange() {
        guard let proposal = pendingProposal else { return }
        let id = proposal.id
        self.pendingProposal = nil
        self.statusText = "Applying approved changes..."
        Task {
            await engine.submitApproval(id: id, decision: .approved)
            self.refreshFiles()
            if let selected = self.selectedFileURL {
                self.selectFile(url: selected)
            }
        }
    }

    public func rejectPendingChange(reason: String = "Rejected by user") {
        guard let proposal = pendingProposal else { return }
        let id = proposal.id
        self.pendingProposal = nil
        self.statusText = "Proposed change rejected."
        Task {
            await engine.submitApproval(id: id, decision: .rejected(reason: reason))
        }
    }

    public func refreshFiles() {
        Task {
            do {
                let fs = WorkspaceFileSystem(projectRootURL: workspaceURL)
                let entries = try fs.listFiles(at: "")
                self.fileEntries = entries
            } catch {
                self.toolLogs.append("File scan error: \(error.localizedDescription)")
            }
        }
    }

    /// Recursively lists files in subdirectories for the expandable tree view.
    public func listSubdirectoryFiles(at relativePath: String) -> [FileEntry] {
        do {
            let fs = WorkspaceFileSystem(projectRootURL: workspaceURL)
            return try fs.listFiles(at: relativePath)
        } catch {
            return []
        }
    }

    public func submitPrompt() {
        let text = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isExecuting else { return }

        isExecuting = true
        currentTurn = 1
        statusText = "Agent is thinking..."
        messages.append(ChatMessage(role: .user, content: text))
        promptText = ""

        Task {
            let settings = AppSettingsStore.shared.load().inference
            let apiKey = AppSettingsStore.shared.getApiKey()
            let baseURL = URL(string: settings.baseURL) ?? URL(string: "http://localhost:11434/v1")!
            let updatedClient = OllamaSSEClient(baseURL: baseURL, model: settings.model, apiKey: apiKey)
            await engine.updateLLMClient(updatedClient)

            do {
                try await engine.submitPrompt(text)
                await syncMessages()
            } catch {
                currentTurn = 0
                statusText = "Error: \(error.localizedDescription)"
                toolLogs.append("Execution error: \(error.localizedDescription)")
            }
            isExecuting = false
            currentTurn = 0
            refreshFiles()
        }
    }

    public func cancel() {
        Task {
            await engine.cancel()
            isExecuting = false
            currentTurn = 0
            statusText = "Cancelled by user"
        }
    }

    private func syncMessages() async {
        let currentMessages = await engine.messages
        self.messages = currentMessages
    }

    private func startListening() {
        eventListeningTask?.cancel()
        let stream = engine.eventStream

        eventListeningTask = Task { [weak self] in
            for await event in stream {
                guard let self = self else { return }
                switch event {
                case .tokenStreamed(let token):
                    self.statusText = "Agent is typing..."
                    if let last = self.messages.last, last.role == .assistant {
                        let updated = last
                        self.messages[self.messages.count - 1] = ChatMessage(
                            role: .assistant,
                            content: updated.content + token,
                            toolInvocation: updated.toolInvocation,
                            toolResult: updated.toolResult,
                            id: updated.id
                        )
                    } else {
                        self.messages.append(ChatMessage(role: .assistant, content: token))
                    }

                case .turnStarted(let turn, let maxTurns):
                    self.currentTurn = turn
                    self.statusText = "Agent is working (call \(turn)/\(maxTurns))..."

                case .toolExecuting(let name, let argumentsJSON):
                    self.activeToolName = name
                    self.statusText = "Agent is working: running \(name)..."
                    self.toolLogs.append("[RUN] \(name): \(argumentsJSON)")

                case .toolCompleted(let name, let result):
                    self.activeToolName = nil
                    self.statusText = "Tool \(name) finished"
                    self.toolLogs.append("[DONE] \(name) -> \(result.prefix(120))")

                case .approvalRequired(let proposal):
                    self.pendingProposal = proposal
                    self.statusText = "Approval required for \(proposal.relativePath)"
                    let targetURL = self.workspaceURL.appendingPathComponent(proposal.relativePath)
                    self.selectFile(url: targetURL)

                case .turnFinished:
                    self.currentTurn = 0
                    self.statusText = "Ready"
                    self.isExecuting = false
                    await self.syncMessages()

                case .maxTurnsReached(let maxTurns):
                    self.currentTurn = 0
                    self.statusText = "Halted: Reached max turns (\(maxTurns))"
                    self.isExecuting = false
                    self.toolLogs.append("[HALT] Exceeded turn limit: \(maxTurns)")

                case .errorEncountered(let error):
                    self.currentTurn = 0
                    self.statusText = "Error encountered: \(error)"
                    self.isExecuting = false
                    self.toolLogs.append("[ERROR] \(error)")
                }
            }
        }
    }
}
