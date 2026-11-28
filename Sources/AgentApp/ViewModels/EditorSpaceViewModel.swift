import SwiftUI
import Foundation
import AgentCore

public struct WiringSession: Sendable, Equatable {
    public let sourceEndpoint: EdgeEndpoint
    public let startPoint: CGPoint
    public var currentPoint: CGPoint

    public init(sourceEndpoint: EdgeEndpoint, startPoint: CGPoint, currentPoint: CGPoint) {
        self.sourceEndpoint = sourceEndpoint
        self.startPoint = startPoint
        self.currentPoint = currentPoint
    }
}

@Observable
@MainActor
public final class EditorSpaceViewModel {
    public let projectRootURL: URL
    public var manifest: CanvasManifest
    public var activeTier: Int = 0
    public var selectedParentNodeId: String? = nil
    public var selectedNodeIds: Set<String> = []
    public var panOffset: CGSize = .zero
    public var zoomScale: CGFloat = 1.0
    public var activeWiringSession: WiringSession? = nil
    public var isLoaded: Bool = false
    public var errorMessage: String? = nil

    public let undoManager: UndoManager
    private let fileSystem: ArchitectureFileSystem
    @ObservationIgnored
    private var saveTask: Task<Void, Never>?

    public init(projectRootURL: URL, undoManager: UndoManager = UndoManager()) {
        self.projectRootURL = projectRootURL
        self.undoManager = undoManager
        self.fileSystem = ArchitectureFileSystem(projectRootURL: projectRootURL)
        self.manifest = CanvasManifest(schemaVersion: "1.0.0", revision: 1, nodes: [], edges: [])
    }

    // MARK: - Filtered Views

    public var visibleNodes: [CanvasNode] {
        if activeTier == 0 {
            return manifest.nodes.filter { $0.tier == 0 }
        } else {
            return manifest.nodes.filter { $0.tier == 1 && $0.parentId == selectedParentNodeId }
        }
    }

    public var visibleEdges: [CanvasEdge] {
        let visibleNodeIds = Set(visibleNodes.map(\.id))
        if activeTier == 0 {
            return manifest.edges.filter { edge in
                if edge.tier == 0 { return true }
                switch (edge.source, edge.target) {
                case (.nodePort(let sId, _), .nodePort(let tId, _)):
                    return visibleNodeIds.contains(sId) && visibleNodeIds.contains(tId)
                default:
                    return false
                }
            }
        } else {
            return manifest.edges.filter { edge in
                if edge.tier == 1 && (edge.parentComponentId == nil || edge.parentComponentId == selectedParentNodeId) {
                    return true
                }
                switch (edge.source, edge.target) {
                case (.nodePort(let sId, _), .nodePort(let tId, _)):
                    return visibleNodeIds.contains(sId) && visibleNodeIds.contains(tId)
                case (.parentBoundary, .nodePort(let tId, _)):
                    return visibleNodeIds.contains(tId)
                case (.nodePort(let sId, _), .parentBoundary):
                    return visibleNodeIds.contains(sId)
                default:
                    return false
                }
            }
        }
    }

    public var currentParentNode: CanvasNode? {
        guard let id = selectedParentNodeId else { return nil }
        return manifest.nodes.first(where: { $0.id == id })
    }

    // MARK: - Lifecycle & Persistence

    public func load() {
        Task {
            do {
                let loaded = try await fileSystem.loadManifest()
                self.manifest = loaded
                if let vp = loaded.viewportState {
                    self.panOffset = CGSize(width: vp.panX, height: vp.panY)
                    self.zoomScale = max(0.2, min(3.0, CGFloat(vp.zoomScale)))
                }
                self.isLoaded = true
            } catch {
                self.errorMessage = "Failed to load architecture graph: \(error.localizedDescription)"
                self.isLoaded = true
            }
        }
    }

    public func scheduleDebouncedSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self = self, !Task.isCancelled else { return }
            var updated = self.manifest
            updated.viewportState = CanvasViewportState(
                panX: Double(self.panOffset.width),
                panY: Double(self.panOffset.height),
                zoomScale: Double(self.zoomScale)
            )
            do {
                try await self.fileSystem.saveManifest(updated)
                self.manifest = updated
            } catch {
                self.errorMessage = "Failed to save architecture graph: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Navigation

    public func drillDown(to nodeId: String) {
        guard manifest.nodes.contains(where: { $0.id == nodeId && $0.tier == 0 }) else { return }
        self.activeTier = 1
        self.selectedParentNodeId = nodeId
        self.selectedNodeIds.removeAll()
        self.panOffset = .zero
        self.zoomScale = 1.0
    }

    public func popToTier0() {
        self.activeTier = 0
        self.selectedParentNodeId = nil
        self.selectedNodeIds.removeAll()
        self.panOffset = .zero
        self.zoomScale = 1.0
    }

    // MARK: - Direct Manipulation & Undo

    public func moveNodeLive(id: String, to newPosition: CGPoint) {
        guard let index = manifest.nodes.firstIndex(where: { $0.id == id }) else { return }
        manifest.nodes[index].positionX = newPosition.x
        manifest.nodes[index].positionY = newPosition.y
    }

    public func commitNodeMove(id: String, from originalPosition: CGPoint, to finalPosition: CGPoint) {
        guard let index = manifest.nodes.firstIndex(where: { $0.id == id }) else { return }
        manifest.nodes[index].positionX = finalPosition.x
        manifest.nodes[index].positionY = finalPosition.y

        if hypot(finalPosition.x - originalPosition.x, finalPosition.y - originalPosition.y) > 1.0 {
            undoManager.registerUndo(withTarget: self) { target in
                target.commitNodeMove(id: id, from: finalPosition, to: originalPosition)
            }
            undoManager.setActionName("Move Node")
        }
        scheduleDebouncedSave()
    }

    public func moveNode(id: String, to newPosition: CGPoint) {
        guard let index = manifest.nodes.firstIndex(where: { $0.id == id }) else { return }
        let oldX = manifest.nodes[index].positionX
        let oldY = manifest.nodes[index].positionY
        commitNodeMove(id: id, from: CGPoint(x: oldX, y: oldY), to: newPosition)
    }

    public func addNode(title: String, tier: Int, parentId: String?, position: CGPoint) {
        let slug = fileSystem.sanitizeSlug(title)
        let id = "node_\(UUID().uuidString.prefix(8).lowercased())"
        let newNode = CanvasNode(
            id: id,
            title: title,
            tier: tier,
            parentId: parentId,
            positionX: position.x,
            positionY: position.y,
            docSlug: slug,
            boundaryPorts: [
                BoundaryPort(id: "port_in_\(UUID().uuidString.prefix(6))", label: "In", direction: .input),
                BoundaryPort(id: "port_out_\(UUID().uuidString.prefix(6))", label: "Out", direction: .output)
            ],
            status: .planned
        )

        manifest.nodes.append(newNode)
        manifest.revision += 1

        undoManager.registerUndo(withTarget: self) { target in
            target.deleteNode(id: id)
        }
        undoManager.setActionName("Create Node")
        scheduleDebouncedSave()
    }

    public func deleteNode(id: String) {
        guard let index = manifest.nodes.firstIndex(where: { $0.id == id }) else { return }
        let removedNode = manifest.nodes[index]
        let attachedEdges = manifest.edges.filter { edge in
            if case .nodePort(let srcId, _) = edge.source, srcId == id { return true }
            if case .nodePort(let dstId, _) = edge.target, dstId == id { return true }
            return false
        }

        manifest.nodes.remove(at: index)
        manifest.edges.removeAll { edge in
            attachedEdges.contains(where: { $0.id == edge.id })
        }
        manifest.revision += 1

        undoManager.registerUndo(withTarget: self) { target in
            target.manifest.nodes.append(removedNode)
            target.manifest.edges.append(contentsOf: attachedEdges)
            target.manifest.revision += 1
            target.scheduleDebouncedSave()
        }
        undoManager.setActionName("Delete Node")
        scheduleDebouncedSave()
    }

    public func deleteEdge(id: String) {
        guard let index = manifest.edges.firstIndex(where: { $0.id == id }) else { return }
        let removedEdge = manifest.edges[index]
        manifest.edges.remove(at: index)
        manifest.revision += 1

        undoManager.registerUndo(withTarget: self) { targetVM in
            targetVM.manifest.edges.append(removedEdge)
            targetVM.manifest.revision += 1
            targetVM.scheduleDebouncedSave()
        }
        undoManager.setActionName("Delete Connection")
        scheduleDebouncedSave()
    }

    public func addEdge(source: EdgeEndpoint, target: EdgeEndpoint, tier: Int, parentComponentId: String?) {
        let edgeId = "edge_\(UUID().uuidString.prefix(8).lowercased())"
        let newEdge = CanvasEdge(
            id: edgeId,
            tier: tier,
            parentComponentId: parentComponentId,
            source: source,
            target: target
        )

        manifest.edges.append(newEdge)
        manifest.revision += 1

        undoManager.registerUndo(withTarget: self) { targetVM in
            targetVM.manifest.edges.removeAll { $0.id == edgeId }
            targetVM.manifest.revision += 1
            targetVM.scheduleDebouncedSave()
        }
        undoManager.setActionName("Wire Connection")
        scheduleDebouncedSave()
    }

    public func promotePort(fromSubNodeId subNodeId: String, portId: String) {
        guard let parentId = selectedParentNodeId,
              let parentIndex = manifest.nodes.firstIndex(where: { $0.id == parentId }),
              let subNode = manifest.nodes.first(where: { $0.id == subNodeId }),
              let port = subNode.boundaryPorts.first(where: { $0.id == portId }) else {
            return
        }

        let newPortId = "rail_\(port.label.lowercased())_\(UUID().uuidString.prefix(4))"
        let newPort = BoundaryPort(
            id: newPortId,
            label: "\(subNode.title) \(port.label)",
            direction: port.direction,
            typeHint: port.typeHint
        )

        manifest.nodes[parentIndex].boundaryPorts.append(newPort)

        // Connect the internal port to the newly promoted boundary port
        if port.direction == .input {
            addEdge(
                source: .parentBoundary(portId: newPortId),
                target: .nodePort(nodeId: subNodeId, portId: portId),
                tier: 1,
                parentComponentId: parentId
            )
        } else {
            addEdge(
                source: .nodePort(nodeId: subNodeId, portId: portId),
                target: .parentBoundary(portId: newPortId),
                tier: 1,
                parentComponentId: parentId
            )
        }
    }

    public func applyGraphDiff(_ proposal: GraphDiffProposal) {
        undoManager.beginUndoGrouping()

        let oldManifest = self.manifest
        undoManager.registerUndo(withTarget: self) { target in
            target.manifest = oldManifest
            target.scheduleDebouncedSave()
        }
        undoManager.setActionName("Apply Architect Proposal")

        // 1. Solve layout for added components
        let positionedNodes = DAGLayoutSolver.layout(
            proposedNodes: proposal.addedNodes,
            proposedEdges: proposal.addedEdges,
            existingManifest: self.manifest
        )

        // 2. Remove deleted nodes and edges
        self.manifest.nodes.removeAll { proposal.removedNodeIds.contains($0.id) }
        self.manifest.edges.removeAll { proposal.removedEdgeIds.contains($0.id) }

        // 3. Add positioned nodes and edges
        self.manifest.nodes.append(contentsOf: positionedNodes)
        self.manifest.edges.append(contentsOf: proposal.addedEdges)
        self.manifest.revision += 1

        undoManager.endUndoGrouping()
        scheduleDebouncedSave()
    }

    // MARK: - Coordinate Transformations

    public func screenToWorld(point: CGPoint, viewSize: CGSize) -> CGPoint {
        let center = CGPoint(x: viewSize.width / 2 + panOffset.width, y: viewSize.height / 2 + panOffset.height)
        let worldX = (point.x - center.x) / zoomScale
        let worldY = (point.y - center.y) / zoomScale
        return CGPoint(x: worldX, y: worldY)
    }

    public func worldToScreen(point: CGPoint, viewSize: CGSize) -> CGPoint {
        let center = CGPoint(x: viewSize.width / 2 + panOffset.width, y: viewSize.height / 2 + panOffset.height)
        let screenX = point.x * zoomScale + center.x
        let screenY = point.y * zoomScale + center.y
        return CGPoint(x: screenX, y: screenY)
    }
}
