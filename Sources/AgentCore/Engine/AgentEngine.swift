import Foundation

/// Central Swift actor orchestrating the autonomous coding agent loop.
public actor AgentEngine {
    public let projectRoot: URL
    public private(set) var llmClient: any LLMStreamingClientProtocol
    public private(set) var maxTurns: Int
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

    /// Dynamically updates the maximum turn threshold.
    public func updateMaxTurns(_ turns: Int) {
        self.maxTurns = max(1, turns)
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
            ),
            ToolDefinition(
                name: "propose_graph_edits",
                description: "Proposes architectural graph additions, deletions, or wiring between subsystem components and constituent mechanisms.",
                parametersJSON: """
                {"type":"object","properties":{"justification":{"type":"string","description":"Reason for the architectural changes."},"added_nodes":{"type":"array","items":{"type":"object","properties":{"id":{"type":"string","description":"Unique identifier for the node."},"title":{"type":"string","description":"Display name of the component."},"tier":{"type":"integer","description":"Hierarchy tier level (0 for top-level)."},"parent_id":{"type":"string","description":"Parent component ID if nested."}},"required":["id"]}},"removed_node_ids":{"type":"array","items":{"type":"string"}},"added_edges":{"type":"array","items":{"type":"object","properties":{"id":{"type":"string","description":"Optional edge identifier."},"source":{"type":"string","description":"Source node ID or name."},"target":{"type":"string","description":"Target node ID or name."},"source_port":{"type":"string","description":"Optional source port ID or label."},"target_port":{"type":"string","description":"Optional target port ID or label."},"tier":{"type":"integer","description":"Hierarchy tier level (0 for top-level)."}},"required":["source","target"]}},"removed_edge_ids":{"type":"array","items":{"type":"string"}}},"required":["justification"]}
                """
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

            case "propose_graph_edits":
                let justification = (json["justification"] as? String) ?? "Architectural modification proposal"
                let removedNodes = (json["removed_node_ids"] as? [String]) ?? (json["removedNodes"] as? [String]) ?? []
                let removedEdges = (json["removed_edge_ids"] as? [String]) ?? (json["removedEdges"] as? [String]) ?? []

                func stringValue(for keys: [String], in dict: [String: Any]) -> String? {
                    for key in keys {
                        if let val = dict[key] as? String, !val.isEmpty {
                            return val
                        }
                    }
                    return nil
                }

                var addedComponents: [ProposedComponent] = []
                if let rawNodes = (json["added_nodes"] as? [[String: Any]]) ?? (json["addedNodes"] as? [[String: Any]]) {
                    for dict in rawNodes {
                        let id = stringValue(for: ["id", "node_id", "nodeId", "name", "title"], in: dict)
                            ?? "prop_\(UUID().uuidString.prefix(6))"

                        let title = stringValue(for: ["title", "name", "node_name", "nodeName", "label", "node_id", "nodeId", "id"], in: dict)
                            ?? "Component"

                        let tier = (dict["tier"] as? Int) ?? 0
                        let parentId = dict["parentId"] as? String ?? dict["parent_id"] as? String

                        var ports: [BoundaryPort] = []
                        if let rawPorts = (dict["boundary_ports"] as? [[String: Any]]) ?? (dict["boundaryPorts"] as? [[String: Any]]) {
                            for pDict in rawPorts {
                                let pId = (pDict["id"] as? String) ?? "port_\(UUID().uuidString.prefix(6))"
                                let pLabel = (pDict["label"] as? String) ?? "Port"
                                let pDirStr = ((pDict["direction"] as? String) ?? "input").lowercased()
                                let pDir: BoundaryPort.PortDirection = pDirStr.contains("out") ? .output : .input
                                let pHint = pDict["typeHint"] as? String ?? pDict["type_hint"] as? String
                                ports.append(BoundaryPort(id: pId, label: pLabel, direction: pDir, typeHint: pHint))
                            }
                        }
                        if ports.isEmpty {
                            ports = [
                                BoundaryPort(id: "\(id)_in", label: "In", direction: .input),
                                BoundaryPort(id: "\(id)_out", label: "Out", direction: .output)
                            ]
                        }

                        addedComponents.append(ProposedComponent(
                            id: id,
                            title: title,
                            tier: tier,
                            parentId: parentId,
                            boundaryPorts: ports,
                            status: .planned
                        ))
                    }
                }

                var addedEdges: [CanvasEdge] = []
                let existingManifest = try? await ArchitectureFileSystem(projectRootURL: projectRoot).loadManifest()
                let allKnownNodes = (existingManifest?.nodes ?? []) + addedComponents.map {
                    CanvasNode(id: $0.id, title: $0.title, tier: $0.tier, parentId: $0.parentId, docSlug: $0.title.lowercased(), boundaryPorts: $0.boundaryPorts)
                }

                func resolveNodeAndPort(rawNode: String, rawPort: String, isSource: Bool) -> EdgeEndpoint {
                    if rawNode == "PARENT_INLET" || (isSource && rawNode.isEmpty) {
                        return .parentBoundary(portId: rawPort.isEmpty ? "in" : rawPort)
                    }
                    if rawNode == "PARENT_OUTLET" || (!isSource && rawNode.isEmpty) {
                        return .parentBoundary(portId: rawPort.isEmpty ? "out" : rawPort)
                    }

                    // Find node by id, slug, or title (case-insensitive and normalized)
                    let cleanRaw = rawNode.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")
                    let matched = allKnownNodes.first(where: {
                        $0.id.caseInsensitiveCompare(rawNode) == .orderedSame ||
                        $0.docSlug.caseInsensitiveCompare(rawNode) == .orderedSame ||
                        $0.title.caseInsensitiveCompare(rawNode) == .orderedSame ||
                        $0.title.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "") == cleanRaw ||
                        $0.docSlug.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "") == cleanRaw
                    })

                    let canonicalNodeId = matched?.id ?? rawNode
                    var resolvedPortId = rawPort

                    if let node = matched {
                        if resolvedPortId.isEmpty {
                            if isSource {
                                resolvedPortId = node.boundaryPorts.first(where: { $0.direction == .output })?.id ?? "\(canonicalNodeId)_out"
                            } else {
                                resolvedPortId = node.boundaryPorts.first(where: { $0.direction == .input })?.id ?? "\(canonicalNodeId)_in"
                            }
                        } else {
                            // If port was given by label, resolve to port.id
                            if let portMatch = node.boundaryPorts.first(where: { $0.id == rawPort || $0.label.caseInsensitiveCompare(rawPort) == .orderedSame }) {
                                resolvedPortId = portMatch.id
                            }
                        }
                    } else if resolvedPortId.isEmpty {
                        resolvedPortId = isSource ? "\(canonicalNodeId)_out" : "\(canonicalNodeId)_in"
                    }

                    return .nodePort(nodeId: canonicalNodeId, portId: resolvedPortId)
                }

                if let rawEdges = (json["added_edges"] as? [[String: Any]]) ?? (json["addedEdges"] as? [[String: Any]]) {
                    for eDict in rawEdges {
                        let eId = stringValue(for: ["id", "edge_id", "edgeId", "added_edge_id", "addedEdgeId"], in: eDict)
                            ?? "edge_\(UUID().uuidString.prefix(6))"
                        let eTier = (eDict["tier"] as? Int) ?? 0
                        let parentComp = eDict["parentComponentId"] as? String ?? eDict["parent_component_id"] as? String

                        let srcNode = stringValue(for: [
                            "sourceNodeId", "source_node_id", "sourceNode", "source_node",
                            "sourceId", "source_id", "source", "fromId", "from_id", "fromNode", "from_node", "from"
                        ], in: eDict) ?? ""

                        let srcPort = stringValue(for: [
                            "sourcePortId", "source_port_id", "sourcePort", "source_port", "fromPort", "from_port"
                        ], in: eDict) ?? ""

                        let dstNode = stringValue(for: [
                            "targetNodeId", "target_node_id", "targetNode", "target_node",
                            "targetId", "target_id", "target", "toId", "to_id", "toNode", "to_node", "to"
                        ], in: eDict) ?? ""

                        let dstPort = stringValue(for: [
                            "targetPortId", "target_port_id", "targetPort", "target_port", "toPort", "to_port"
                        ], in: eDict) ?? ""

                        let srcEndpoint = resolveNodeAndPort(rawNode: srcNode, rawPort: srcPort, isSource: true)
                        let dstEndpoint = resolveNodeAndPort(rawNode: dstNode, rawPort: dstPort, isSource: false)

                        addedEdges.append(CanvasEdge(
                            id: eId,
                            tier: eTier,
                            parentComponentId: parentComp,
                            source: srcEndpoint,
                            target: dstEndpoint
                        ))
                    }
                }

                let proposal = GraphDiffProposal(
                    id: UUID(),
                    baseGraphRevision: 1,
                    justification: justification,
                    addedNodes: addedComponents,
                    removedNodeIds: removedNodes,
                    addedEdges: addedEdges,
                    removedEdgeIds: removedEdges
                )

                continuation?.yield(.graphApprovalRequired(proposal))

                let decision = await withCheckedContinuation { (cont: CheckedContinuation<ApprovalDecision, Never>) in
                    self.pendingApproval = (id: proposal.id, continuation: cont)
                }

                switch decision {
                case .approved:
                    return "Successfully applied architectural graph proposal (\(proposal.id)). Added \(addedComponents.count) components, \(addedEdges.count) edges."
                case .rejected(let reason):
                    return "Error: User rejected proposed architectural graph changes. Reason: \(reason)"
                }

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
        - propose_graph_edits(justification: String, added_nodes: [Object], added_edges: [Object], removed_node_ids: [String], removed_edge_ids: [String])

        For propose_graph_edits:
        - added_nodes: array of objects with "id" (string, e.g. "CLIParser"), "title" (string, optional - defaults to id), "tier" (int, optional, default 0), "parent_id" (optional string).
        - added_edges: array of objects with "source" (source node id or title), "target" (target node id or title), "source_port" (optional string), "target_port" (optional string), "id" (optional string).
        - removed_node_ids: array of node ids to delete.
        - removed_edge_ids: array of edge ids to delete.

        To call a tool, format your call as:
        [TOOL:tool_name]
        {"path": "relative/path", ...}
        """

        let skills = (try? skillRegistry.loadSkills(workspaceURL: projectRoot)) ?? []
        prompt += skillRegistry.activePromptInstructions(for: skills)

        if let manifestData = try? Data(contentsOf: projectRoot.appendingPathComponent("docs/architecture/graph.json")),
           let manifest = try? JSONDecoder().decode(CanvasManifest.self, from: manifestData),
           !manifest.nodes.isEmpty {
            prompt += "\n\nExisting Architecture Graph Components in Editor Space:\n"
            for node in manifest.nodes {
                let portLabels = node.boundaryPorts.map { "\($0.label) (\($0.direction.rawValue))" }.joined(separator: ", ")
                prompt += "- \(node.title) (id: \"\(node.id)\", slug: \"\(node.docSlug)\", tier: \(node.tier), ports: [\(portLabels)])\n"
            }
            prompt += "When adding edges via propose_graph_edits to connect to existing components, you can reference their id, slug, or title directly in source / target.\n"
        }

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
