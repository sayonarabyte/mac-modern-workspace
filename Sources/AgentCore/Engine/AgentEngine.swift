import Foundation

/// Central Swift actor orchestrating the autonomous coding agent loop.
public actor AgentEngine {
    public let projectRoot: URL
    public private(set) var llmClient: any LLMStreamingClientProtocol
    public let maxTurns: Int
    public let fileSystem: WorkspaceFileSystem
    public let skillRegistry: SkillRegistry

    public private(set) var messages: [ChatMessage] = []
    public private(set) var isRunning: Bool = false

    private var activeTask: Task<Void, Never>?
    private var continuation: AsyncStream<AgentEvent>.Continuation?
    private var pendingApproval: (id: UUID, continuation: CheckedContinuation<ApprovalDecision, Never>)?

    /// Async stream of agent events observed by the presentation layer.
    public nonisolated let eventStream: AsyncStream<AgentEvent>

    public init(
        projectRoot: URL,
        llmClient: any LLMStreamingClientProtocol,
        maxTurns: Int = 25
    ) {
        self.projectRoot = projectRoot
        self.llmClient = llmClient
        self.maxTurns = maxTurns
        self.fileSystem = WorkspaceFileSystem(projectRootURL: projectRoot)
        self.skillRegistry = SkillRegistry()

        var localContinuation: AsyncStream<AgentEvent>.Continuation?
        self.eventStream = AsyncStream<AgentEvent> { streamContinuation in
            localContinuation = streamContinuation
        }
        self.continuation = localContinuation
    }

    /// Dynamically updates the active LLM streaming client.
    public func updateLLMClient(_ client: any LLMStreamingClientProtocol) {
        self.llmClient = client
    }

    /// Submits a human decision for a pending file modification proposal.
    public func submitApproval(id: UUID, decision: ApprovalDecision) {
        guard let pending = self.pendingApproval, pending.id == id else { return }
        self.pendingApproval = nil
        pending.continuation.resume(returning: decision)
    }

    /// Cancels currently active execution.
    public func cancel() {
        if let pending = pendingApproval {
            pendingApproval = nil
            pending.continuation.resume(returning: .rejected(reason: "Execution cancelled"))
        }
        activeTask?.cancel()
        activeTask = nil
        isRunning = false
    }

    /// Submits a user prompt and begins autonomous multi-turn tool execution.
    public func submitPrompt(_ text: String) async throws {
        guard !isRunning else {
            throw FileSystemError.accessDenied("Agent is currently executing a prompt.")
        }
        isRunning = true

        let userMessage = ChatMessage(role: .user, content: text)
        messages.append(userMessage)

        let task = Task { [weak self] () -> Void in
            guard let self = self else { return }
            await self.runAutonomousLoop()
        }
        activeTask = task
        await task.value
    }

    // MARK: - Autonomous Execution Loop

    private func runAutonomousLoop() async {
        // App Nap / Power assertion protection
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled],
            reason: "Agent Autonomous Tool Execution"
        )
        defer {
            ProcessInfo.processInfo.endActivity(activity)
            isRunning = false
        }

        var turnCount = 0
        var lastToolSignature: String?
        var lastToolResult: String?

        // Prepare tools
        let tools: [ToolDefinition] = [
            ToolDefinition(
                name: "read_file",
                description: "Reads the content of a file at relativePath within the workspace.",
                parametersJSON: "{\"type\":\"object\",\"properties\":{\"path\":{\"type\":\"string\"}},\"required\":[\"path\"]}"
            ),
            ToolDefinition(
                name: "edit_file",
                description: "Creates a new file (when old_str is empty) or modifies an existing file by replacing old_str with new_str.",
                parametersJSON: "{\"type\":\"object\",\"properties\":{\"path\":{\"type\":\"string\"},\"old_str\":{\"type\":\"string\"},\"new_str\":{\"type\":\"string\"}},\"required\":[\"path\",\"old_str\",\"new_str\"]}"
            ),
            ToolDefinition(
                name: "list_files",
                description: "Lists directory contents at relativePath.",
                parametersJSON: "{\"type\":\"object\",\"properties\":{\"path\":{\"type\":\"string\"}}}"
            ),
            ToolDefinition(
                name: "rollback",
                description: "Restores the most recent backup of the specified file from .agent/backups/.",
                parametersJSON: "{\"type\":\"object\",\"properties\":{\"path\":{\"type\":\"string\"}},\"required\":[\"path\"]}"
            )
        ]

        while turnCount < maxTurns {
            if Task.isCancelled { break }
            turnCount += 1
            continuation?.yield(.turnStarted(turn: turnCount, maxTurns: maxTurns))

            // Compose system prompt with skills
            let systemMessage = buildSystemMessage()
            var turnMessages = [systemMessage]
            turnMessages.append(contentsOf: messages)

            var assistantTurnContent = ""
            var parsedToolName: String?
            var parsedArgumentsJSON = ""

            do {
                let stream = try await llmClient.streamChat(messages: turnMessages, tools: tools)

                for try await token in stream {
                    if Task.isCancelled { break }
                    assistantTurnContent += token
                    continuation?.yield(.tokenStreamed(token))
                }

                if Task.isCancelled { break }

                // Check for tool invocation in the streamed output
                if let toolMatch = extractToolInvocation(from: assistantTurnContent) {
                    parsedToolName = toolMatch.name
                    parsedArgumentsJSON = toolMatch.arguments
                }

                if let toolName = parsedToolName {
                    continuation?.yield(.toolExecuting(name: toolName, argumentsJSON: parsedArgumentsJSON))

                    let currentSignature = "\(toolName):\(parsedArgumentsJSON)"
                    let toolResult = await executeTool(name: toolName, argumentsJSON: parsedArgumentsJSON)

                    // Cycle detection
                    if currentSignature == lastToolSignature && toolResult == lastToolResult {
                        continuation?.yield(.errorEncountered("Cycle detected: tool '\(toolName)' executed repeatedly without state changes."))
                        break
                    }
                    lastToolSignature = currentSignature
                    lastToolResult = toolResult

                    continuation?.yield(.toolCompleted(name: toolName, result: toolResult))

                    // Record assistant message with tool invocation
                    let invocation = ChatMessage.ToolInvocation(
                        name: toolName,
                        argumentsJSON: parsedArgumentsJSON,
                        executionState: .completed
                    )
                    messages.append(ChatMessage(
                        role: .assistant,
                        content: assistantTurnContent,
                        toolInvocation: invocation
                    ))

                    // Record tool result message
                    messages.append(ChatMessage(
                        role: .tool,
                        content: toolResult,
                        toolResult: toolResult
                    ))

                    // Continue autonomous loop to next turn
                    continue
                } else {
                    // Normal terminal response without tool call
                    messages.append(ChatMessage(
                        role: .assistant,
                        content: assistantTurnContent
                    ))
                    continuation?.yield(.turnFinished)
                    return
                }
            } catch {
                continuation?.yield(.errorEncountered(error.localizedDescription))
                return
            }
        }

        if turnCount >= maxTurns {
            continuation?.yield(.maxTurnsReached(maxTurns))
        }
    }

    // MARK: - Tool Dispatch & Execution

    private func executeTool(name: String, argumentsJSON: String) async -> String {
        guard let data = argumentsJSON.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return "Error: Invalid JSON arguments for tool '\(name)'."
        }

        let path = (json["path"] as? String) ?? ""

        do {
            switch name {
            case "read_file":
                guard !path.isEmpty else { return "Error: 'path' argument is required for read_file." }
                return try fileSystem.readFile(at: path)

            case "edit_file":
                guard !path.isEmpty else { return "Error: 'path' argument is required for edit_file." }
                let oldStr = (json["old_str"] as? String) ?? (json["oldString"] as? String) ?? ""
                let newStr = (json["new_str"] as? String) ?? (json["newString"] as? String) ?? ""

                let originalContent = (try? fileSystem.readFile(at: path)) ?? ""
                let proposedContent: String
                if oldStr.isEmpty {
                    proposedContent = newStr
                } else if originalContent.contains(oldStr) {
                    proposedContent = originalContent.replacingOccurrences(of: oldStr, with: newStr)
                } else {
                    proposedContent = newStr
                }

                let proposal = DiffProposalGenerator.generate(
                    relativePath: path,
                    originalContent: originalContent,
                    proposedContent: proposedContent,
                    targetOldString: oldStr,
                    replacementNewString: newStr
                )

                continuation?.yield(.approvalRequired(proposal))

                let decision = await withCheckedContinuation { (cont: CheckedContinuation<ApprovalDecision, Never>) in
                    self.pendingApproval = (id: proposal.id, continuation: cont)
                }

                switch decision {
                case .approved:
                    return try fileSystem.editFile(at: path, oldString: oldStr, newString: newStr)
                case .rejected(let reason):
                    return "Error: User rejected proposed change for '\(path)'. Reason: \(reason)"
                }

            case "list_files":
                let entries = try fileSystem.listFiles(at: path)
                if entries.isEmpty { return "(Empty directory)" }
                return entries.map { entry in
                    let typeTag = entry.isDirectory ? "[DIR] " : "      "
                    return "\(typeTag)\(entry.name) (\(entry.size) bytes)"
                }.joined(separator: "\n")

            case "rollback":
                guard !path.isEmpty else { return "Error: 'path' argument is required for rollback." }
                try fileSystem.rollbackLastEdit(for: path)
                return "Successfully rolled back last edit for '\(path)'."

            default:
                return "Error: Unknown tool '\(name)'."
            }
        } catch {
            return "Tool error (\(name)): \(error.localizedDescription)"
        }
    }

    // MARK: - Prompt & Tool Parsing Helpers

    private func buildSystemMessage() -> ChatMessage {
        var prompt = """
        You are an autonomous macOS coding agent.
        You have direct access to workspace tools:
        - read_file(path: String)
        - edit_file(path: String, old_str: String, new_str: String)
        - list_files(path: String)
        - rollback(path: String)

        To call a tool, format your call as:
        [TOOL:tool_name]
        {"path": "relative/path", ...}
        """

        let skills = (try? skillRegistry.loadSkills(workspaceURL: projectRoot)) ?? []
        prompt += skillRegistry.activePromptInstructions(for: skills)

        return ChatMessage(role: .system, content: prompt)
    }

    private func extractToolInvocation(from text: String) -> (name: String, arguments: String)? {
        // Check for [TOOL:name] format
        guard let toolRange = text.range(of: "[TOOL:") else { return nil }
        let afterPrefix = text[toolRange.upperBound...]
        guard let closingBracket = afterPrefix.firstIndex(of: "]") else { return nil }

        let toolName = String(afterPrefix[..<closingBracket]).trimmingCharacters(in: .whitespaces)
        let rest = String(afterPrefix[afterPrefix.index(after: closingBracket)...]).trimmingCharacters(in: .whitespacesAndNewlines)

        var jsonPayload = "{}"
        if let firstBrace = rest.firstIndex(of: "{"),
           let lastBrace = rest.lastIndex(of: "}") {
            jsonPayload = String(rest[firstBrace...lastBrace])
        }

        return (name: toolName, arguments: jsonPayload)
    }
}
