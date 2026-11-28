import SwiftUI
import Foundation
import AgentCore

public enum WorkspaceOnboardingState: Sendable, Equatable {
    case idle
    case awaitingDesignChoice(projectName: String, projectDescription: String)
    case generatingSpecification
    case specCompleted(specPath: String, summary: String)
    case implementing
}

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
    public var pendingGraphProposal: GraphDiffProposal?
    public var layoutState: WorkspaceLayoutState
    public var terminalRunner: WorkspaceTerminalRunner
    public var onboardingState: WorkspaceOnboardingState = .idle
    public var editorSpaceVM: EditorSpaceViewModel

    private var engine: AgentEngine
    @ObservationIgnored
    private var eventListeningTask: Task<Void, Never>?

    public init(workspaceURL: URL, llmClient: (any LLMStreamingClientProtocol)? = nil) {
        self.workspaceURL = workspaceURL
        let settings = AppSettingsStore.shared.load().inference
        let client: any LLMStreamingClientProtocol
        if let custom = llmClient {
            client = custom
        } else {
            let apiKey = AppSettingsStore.shared.getApiKey()
            let baseURL = URL(string: settings.baseURL) ?? URL(string: "http://localhost:11434/v1")!
            client = OllamaSSEClient(baseURL: baseURL, model: settings.model, apiKey: apiKey)
        }
        self.engine = AgentEngine(projectRoot: workspaceURL, llmClient: client, maxTurns: settings.maxTurns)
        self.layoutState = WorkspaceLayoutState()
        self.terminalRunner = WorkspaceTerminalRunner(workspaceURL: workspaceURL)
        self.editorSpaceVM = EditorSpaceViewModel(projectRootURL: workspaceURL)
        startListening()
        refreshFiles()
    }

    public func updateWorkspace(url: URL) {
        self.workspaceURL = url
        let settings = AppSettingsStore.shared.load().inference
        let apiKey = AppSettingsStore.shared.getApiKey()
        let baseURL = URL(string: settings.baseURL) ?? URL(string: "http://localhost:11434/v1")!
        let client = OllamaSSEClient(baseURL: baseURL, model: settings.model, apiKey: apiKey)
        self.engine = AgentEngine(projectRoot: url, llmClient: client, maxTurns: settings.maxTurns)
        self.terminalRunner = WorkspaceTerminalRunner(workspaceURL: url)
        self.editorSpaceVM = EditorSpaceViewModel(projectRootURL: url)
        self.messages.removeAll()
        self.toolLogs.removeAll()
        self.pendingProposal = nil
        self.pendingGraphProposal = nil
        self.selectedFileURL = nil
        self.currentFileContent = ""
        startListening()
        refreshFiles()
    }

    public func approveGraphProposal(_ proposal: GraphDiffProposal) {
        self.pendingGraphProposal = nil
        self.statusText = "Applying architectural proposal..."
        editorSpaceVM.applyGraphDiff(proposal)
        Task {
            await engine.submitApproval(id: proposal.id, decision: .approved)
            self.refreshFiles()
        }
    }

    public func rejectGraphProposal(_ proposal: GraphDiffProposal, reason: String = "Rejected by user") {
        self.pendingGraphProposal = nil
        self.statusText = "Architectural proposal rejected."
        Task {
            await engine.submitApproval(id: proposal.id, decision: .rejected(reason: reason))
        }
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

    public func submitPrompt(_ explicitText: String? = nil) {
        let text = (explicitText ?? promptText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isExecuting else { return }

        isExecuting = true
        currentTurn = 1
        statusText = "Agent is thinking..."
        messages.append(ChatMessage(role: .user, content: text))
        if explicitText == nil {
            promptText = ""
        }

        Task {
            let settings = AppSettingsStore.shared.load().inference
            let apiKey = AppSettingsStore.shared.getApiKey()
            let baseURL = URL(string: settings.baseURL) ?? URL(string: "http://localhost:11434/v1")!
            let updatedClient = OllamaSSEClient(baseURL: baseURL, model: settings.model, apiKey: apiKey)
            await engine.updateLLMClient(updatedClient)
            await engine.updateMaxTurns(settings.maxTurns)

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

    public func startArchitectureSpecification(projectName: String, description: String) {
        self.onboardingState = .generatingSpecification
        self.statusText = "Drafting formal architecture specification..."

        let architectPrompt = """
        You are the lead software architect.
        Review the project charter in README.md:
        Project: \(projectName)
        Description: \(description)

        Draft a comprehensive formal technical architecture specification in 'docs/designs/spec.md'.
        Include:
        1. System Overview & Invariants
        2. Component Architecture & Data Flow
        3. Storage & Schema Models
        4. Phased Implementation Milestones

        Update README.md to link to docs/designs/spec.md under a '## Architecture' section.
        Keep your response concise and stay within a 2000-token budget.
        """
        submitPrompt(architectPrompt)
    }

    public func confirmStartImplementation() {
        self.onboardingState = .implementing
        self.statusText = "Starting Milestone 1 implementation..."
        submitPrompt("Proceed with Milestone 1 of the implementation plan defined in docs/designs/spec.md.")
    }

    public func dismissOnboardingToIdle() {
        self.onboardingState = .idle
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

                case .graphApprovalRequired(let proposal):
                    self.pendingGraphProposal = proposal
                    self.statusText = "Architecture modification proposal pending approval"
                    if !self.layoutState.isPaneVisible(.editorSpace) {
                        self.layoutState.togglePane(.editorSpace)
                    }

                case .turnFinished:
                    self.currentTurn = 0
                    self.isExecuting = false
                    await self.syncMessages()
                    if self.onboardingState == .generatingSpecification {
                        self.refreshFiles()
                        let specURL = self.workspaceURL.appendingPathComponent("docs/designs/spec.md")
                        if FileManager.default.fileExists(atPath: specURL.path) {
                            self.selectFile(url: specURL)
                            self.onboardingState = .specCompleted(specPath: "docs/designs/spec.md", summary: "Formal specification generated in docs/designs/spec.md.")
                        } else {
                            let readmeURL = self.workspaceURL.appendingPathComponent("README.md")
                            self.selectFile(url: readmeURL)
                            self.onboardingState = .specCompleted(specPath: "README.md", summary: "Formal specification generated in README.md.")
                        }
                        self.statusText = "Specification ready for review"
                    } else {
                        self.statusText = "Ready"
                    }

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
