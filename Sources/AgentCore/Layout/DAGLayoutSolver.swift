import Foundation

/// Deterministic Sugiyama-style topological auto-layout solver for architectural graph proposals.
public enum DAGLayoutSolver {
    /// Positions proposed components client-side, returning fully-formed `CanvasNode` instances.
    public static func layout(
        proposedNodes: [ProposedComponent],
        proposedEdges: [CanvasEdge],
        existingManifest: CanvasManifest
    ) -> [CanvasNode] {
        guard !proposedNodes.isEmpty else { return [] }

        // Determine starting X offset based on existing nodes in the target tier/scope
        let existingX = existingManifest.nodes.map(\.positionX)
        let maxX = existingX.max() ?? 0.0
        let startX = existingManifest.nodes.isEmpty ? 100.0 : (maxX + 320.0)
        let startY = 100.0

        let nodeIds = Set(proposedNodes.map(\.id))
        var adjacency: [String: [String]] = [:]
        var inDegree: [String: Int] = [:]

        for node in proposedNodes {
            adjacency[node.id] = []
            inDegree[node.id] = 0
        }

        // Build directed edges between proposed nodes
        for edge in proposedEdges {
            if case .nodePort(let srcId, _) = edge.source,
               case .nodePort(let dstId, _) = edge.target,
               nodeIds.contains(srcId),
               nodeIds.contains(dstId),
               srcId != dstId {
                adjacency[srcId, default: []].append(dstId)
            }
        }

        // Detect and reverse back-edges to form a temporary DAG
        var visited: [String: Int] = [:] // 0: unvisited, 1: visiting, 2: visited
        var dagAdjacency = adjacency

        func removeBackEdges(from current: String) {
            visited[current] = 1
            for neighbor in adjacency[current] ?? [] {
                if visited[neighbor] == 1 {
                    // Back-edge detected; eliminate from DAG leveling
                    dagAdjacency[current]?.removeAll(where: { $0 == neighbor })
                } else if visited[neighbor] == 0 {
                    removeBackEdges(from: neighbor)
                }
            }
            visited[current] = 2
        }

        for node in proposedNodes {
            if visited[node.id] == 0 {
                removeBackEdges(from: node.id)
            }
        }

        // Recalculate in-degrees on DAG
        for (_, neighbors) in dagAdjacency {
            for neighbor in neighbors {
                inDegree[neighbor, default: 0] += 1
            }
        }

        // Layer assignment using topological ordering
        var layers: [String: Int] = [:]
        var queue: [String] = []

        for node in proposedNodes {
            if inDegree[node.id] == 0 {
                layers[node.id] = 0
                queue.append(node.id)
            }
        }

        // If all nodes have in-degree > 0 due to unresolved cycles, seed first node at Layer 0
        if queue.isEmpty, let first = proposedNodes.first {
            layers[first.id] = 0
            queue.append(first.id)
        }

        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            let currentLayer = layers[current] ?? 0

            for neighbor in dagAdjacency[current] ?? [] {
                let existingRank = layers[neighbor] ?? 0
                layers[neighbor] = max(existingRank, currentLayer + 1)
                inDegree[neighbor, default: 1] -= 1
                if inDegree[neighbor] == 0 {
                    queue.append(neighbor)
                }
            }
        }

        // Assign unreached nodes to max layer + 1
        let maxReachedLayer = layers.values.max() ?? 0
        for node in proposedNodes where layers[node.id] == nil {
            layers[node.id] = maxReachedLayer + 1
        }

        // Group nodes by layer for slot allocation
        var layerBuckets: [Int: [ProposedComponent]] = [:]
        for node in proposedNodes {
            let layer = layers[node.id] ?? 0
            layerBuckets[layer, default: []].append(node)
        }

        var result: [CanvasNode] = []
        for (layer, nodesInLayer) in layerBuckets.sorted(by: { $0.key < $1.key }) {
            for (slot, comp) in nodesInLayer.enumerated() {
                let x = startX + Double(layer) * 280.0
                let y = startY + Double(slot) * 160.0
                let slug = sanitizeSlug(comp.title)

                let node = CanvasNode(
                    id: comp.id,
                    title: comp.title,
                    tier: comp.tier,
                    parentId: comp.parentId,
                    positionX: x,
                    positionY: y,
                    width: 200.0,
                    height: 110.0,
                    docSlug: slug,
                    boundaryPorts: comp.boundaryPorts,
                    status: comp.status
                )
                result.append(node)
            }
        }

        return result
    }

    private static func sanitizeSlug(_ title: String) -> String {
        let lower = title.lowercased()
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = lower.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let result = String(cleaned)
            .replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return result.isEmpty ? "node" : result
    }
}
