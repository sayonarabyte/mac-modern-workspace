import Foundation

/// Errors thrown when validating architecture graph topology invariants.
public enum GraphValidationError: LocalizedError, Equatable, Sendable {
    case depthLimitExceeded(nodeId: String, tier: Int)
    case crossTierTunneling(edgeId: String, sourceNode: String, targetNode: String)
    case danglingEndpoint(edgeId: String, endpoint: EdgeEndpoint)
    case cycleDetected(nodeIds: [String])
    case boundaryPortMismatch(portId: String, componentId: String)
    case invalidParentRelationship(nodeId: String, parentId: String)

    public var errorDescription: String? {
        switch self {
        case .depthLimitExceeded(let nodeId, let tier):
            return "Node '\(nodeId)' exceeds maximum depth limit with tier \(tier). Only tiers 0 and 1 are permitted."
        case .crossTierTunneling(let edgeId, let sourceNode, let targetNode):
            return "Edge '\(edgeId)' violates encapsulation boundaries by connecting '\(sourceNode)' and '\(targetNode)' across different parent subsystems."
        case .danglingEndpoint(let edgeId, let endpoint):
            return "Edge '\(edgeId)' references nonexistent endpoint \(endpoint)."
        case .cycleDetected(let nodeIds):
            return "Topological cycle detected between nodes: \(nodeIds.joined(separator: " -> "))."
        case .boundaryPortMismatch(let portId, let componentId):
            return "Boundary port '\(portId)' is not defined on component '\(componentId)'."
        case .invalidParentRelationship(let nodeId, let parentId):
            return "Node '\(nodeId)' references nonexistent parent '\(parentId)'."
        }
    }
}

/// Validates structural, referential, and topological invariants of a `CanvasManifest`.
public enum GraphValidator {
    /// Validates the manifest against all architectural constraints.
    public static func validate(manifest: CanvasManifest) throws(GraphValidationError) {
        var nodeMap: [String: CanvasNode] = [:]
        for node in manifest.nodes {
            // 1. Strict 2-tier depth limit
            guard node.tier == 0 || node.tier == 1 else {
                throw .depthLimitExceeded(nodeId: node.id, tier: node.tier)
            }
            if node.tier == 0 && node.parentId != nil {
                throw .depthLimitExceeded(nodeId: node.id, tier: node.tier)
            }
            nodeMap[node.id] = node
        }

        // Validate parent relationships
        for node in manifest.nodes where node.tier == 1 {
            guard let parentId = node.parentId, let parent = nodeMap[parentId], parent.tier == 0 else {
                throw .invalidParentRelationship(nodeId: node.id, parentId: node.parentId ?? "nil")
            }
        }

        // 2. Validate edges and endpoints
        for edge in manifest.edges {
            let sourceParentId: String?
            let targetParentId: String?

            switch edge.source {
            case .nodePort(let nodeId, let portId):
                guard let node = nodeMap[nodeId] else {
                    throw .danglingEndpoint(edgeId: edge.id, endpoint: edge.source)
                }
                guard node.boundaryPorts.contains(where: { $0.id == portId }) else {
                    throw .danglingEndpoint(edgeId: edge.id, endpoint: edge.source)
                }
                sourceParentId = node.parentId

            case .parentBoundary(let portId):
                guard let parentId = edge.parentComponentId, let parent = nodeMap[parentId] else {
                    throw .boundaryPortMismatch(portId: portId, componentId: edge.parentComponentId ?? "nil")
                }
                guard parent.boundaryPorts.contains(where: { $0.id == portId }) else {
                    throw .boundaryPortMismatch(portId: portId, componentId: parentId)
                }
                sourceParentId = parentId
            }

            switch edge.target {
            case .nodePort(let nodeId, let portId):
                guard let node = nodeMap[nodeId] else {
                    throw .danglingEndpoint(edgeId: edge.id, endpoint: edge.target)
                }
                guard node.boundaryPorts.contains(where: { $0.id == portId }) else {
                    throw .danglingEndpoint(edgeId: edge.id, endpoint: edge.target)
                }
                targetParentId = node.parentId

            case .parentBoundary(let portId):
                guard let parentId = edge.parentComponentId, let parent = nodeMap[parentId] else {
                    throw .boundaryPortMismatch(portId: portId, componentId: edge.parentComponentId ?? "nil")
                }
                guard parent.boundaryPorts.contains(where: { $0.id == portId }) else {
                    throw .boundaryPortMismatch(portId: portId, componentId: parentId)
                }
                targetParentId = parentId
            }

            // 3. Prohibit direct cross-tier tunneling
            if edge.tier == 1 {
                if sourceParentId != edge.parentComponentId || targetParentId != edge.parentComponentId {
                    let sName = (sourceParentId != nil) ? "child of \(sourceParentId!)" : "macro"
                    let tName = (targetParentId != nil) ? "child of \(targetParentId!)" : "macro"
                    throw .crossTierTunneling(edgeId: edge.id, sourceNode: sName, targetNode: tName)
                }
            } else if edge.tier == 0 {
                if sourceParentId != nil || targetParentId != nil {
                    throw .crossTierTunneling(edgeId: edge.id, sourceNode: "internal", targetNode: "internal")
                }
            }
        }

        // 4. Cycle detection on DAG edges within the same scope
        try detectCycles(nodes: manifest.nodes, edges: manifest.edges)
    }

    private static func detectCycles(nodes: [CanvasNode], edges: [CanvasEdge]) throws(GraphValidationError) {
        // Group nodes and edges by scope (Tier 0 has scope nil; Tier 1 grouped by parentId)
        var scopes: Set<String?> = [nil]
        for node in nodes {
            scopes.insert(node.parentId)
        }

        for scope in scopes {
            let scopedNodes = nodes.filter { $0.parentId == scope }
            let scopedNodeIds = Set(scopedNodes.map(\.id))
            var adjacency: [String: [String]] = [:]
            for node in scopedNodes {
                adjacency[node.id] = []
            }

            for edge in edges {
                if case .nodePort(let srcId, _) = edge.source,
                   case .nodePort(let dstId, _) = edge.target,
                   scopedNodeIds.contains(srcId),
                   scopedNodeIds.contains(dstId) {
                    adjacency[srcId, default: []].append(dstId)
                }
            }

            // DFS Cycle Detection
            var visited: [String: Int] = [:] // 0 = unvisited, 1 = visiting, 2 = visited
            var currentPath: [String] = []

            func dfs(node: String) -> [String]? {
                visited[node] = 1
                currentPath.append(node)

                for neighbor in adjacency[node] ?? [] {
                    if visited[neighbor] == 1 {
                        if let idx = currentPath.firstIndex(of: neighbor) {
                            return Array(currentPath[idx...]) + [neighbor]
                        }
                        return [node, neighbor]
                    }
                    if visited[neighbor] != 2 {
                        if let cycle = dfs(node: neighbor) {
                            return cycle
                        }
                    }
                }

                currentPath.removeLast()
                visited[node] = 2
                return nil
            }

            for node in scopedNodes {
                if visited[node.id] != 2 {
                    if let cycle = dfs(node: node.id) {
                        throw .cycleDetected(nodeIds: cycle)
                    }
                }
            }
        }
    }
}
