import Foundation

// MARK: - Root Manifest Envelope

/// The root manifest envelope persisted to `docs/architecture/graph.json`.
public struct CanvasManifest: Codable, Sendable, Equatable {
    public var schemaVersion: String
    public var revision: Int
    public var coordinateOrigin: String
    public var viewportState: CanvasViewportState?
    public var nodes: [CanvasNode]
    public var edges: [CanvasEdge]

    public init(
        schemaVersion: String = "1.0.0",
        revision: Int = 1,
        coordinateOrigin: String = "center",
        viewportState: CanvasViewportState? = nil,
        nodes: [CanvasNode] = [],
        edges: [CanvasEdge] = []
    ) {
        self.schemaVersion = schemaVersion
        self.revision = revision
        self.coordinateOrigin = coordinateOrigin
        self.viewportState = viewportState
        self.nodes = nodes
        self.edges = edges
    }
}

/// Persistent viewport pan and zoom state across sessions.
public struct CanvasViewportState: Codable, Sendable, Equatable {
    public var panX: Double
    public var panY: Double
    public var zoomScale: Double

    public init(panX: Double = 0.0, panY: Double = 0.0, zoomScale: Double = 1.0) {
        self.panX = panX
        self.panY = panY
        self.zoomScale = zoomScale
    }
}

// MARK: - Canvas Node

/// Represents either a Tier 0 macro subsystem or a Tier 1 constituent mechanism.
public struct CanvasNode: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public var title: String
    public var tier: Int              // 0 for macro subsystem, 1 for internal mechanism
    public var parentId: String?      // nil if tier == 0, parent node ID if tier == 1
    public var positionX: Double      // 2D world canvas X position
    public var positionY: Double      // 2D world canvas Y position
    public var width: Double          // Node card width (default: 200.0)
    public var height: Double         // Node card height (default: 110.0)
    public var docSlug: String        // Canonical slug mapping to docs/architecture/nodes/<slug>.md
    public var boundaryPorts: [BoundaryPort]
    public var status: NodeStatus

    public enum NodeStatus: String, Codable, Sendable, CaseIterable {
        case planned
        case inProgress
        case implemented
        case verified
    }

    public init(
        id: String,
        title: String,
        tier: Int = 0,
        parentId: String? = nil,
        positionX: Double = 0.0,
        positionY: Double = 0.0,
        width: Double = 200.0,
        height: Double = 110.0,
        docSlug: String,
        boundaryPorts: [BoundaryPort] = [],
        status: NodeStatus = .planned
    ) {
        self.id = id
        self.title = title
        self.tier = tier
        self.parentId = parentId
        self.positionX = positionX
        self.positionY = positionY
        self.width = width
        self.height = height
        self.docSlug = docSlug
        self.boundaryPorts = boundaryPorts
        self.status = status
    }

    /// Resolves the world-space anchor point for a specific boundary port pin on this card.
    /// Supports exact ID matching, case-insensitive label matching, and directional fallbacks.
    public func anchorPoint(for portId: String) -> CGPoint? {
        var matchedIndex = boundaryPorts.firstIndex(where: { $0.id == portId })
        if matchedIndex == nil {
            matchedIndex = boundaryPorts.firstIndex(where: { $0.label.caseInsensitiveCompare(portId) == .orderedSame })
        }
        if matchedIndex == nil {
            let lower = portId.lowercased()
            matchedIndex = boundaryPorts.firstIndex(where: { $0.label.lowercased().contains(lower) || lower.contains($0.label.lowercased()) })
        }

        if let index = matchedIndex {
            let port = boundaryPorts[index]
            let portsOfSameDirection = boundaryPorts.filter { $0.direction == port.direction }
            let subIndex = portsOfSameDirection.firstIndex(where: { $0.id == port.id }) ?? 0
            let count = max(1, portsOfSameDirection.count)

            let x = port.direction == .input ? positionX : (positionX + width)
            let slotHeight = height / Double(count)
            let y = positionY + (Double(subIndex) + 0.5) * slotHeight
            return CGPoint(x: x, y: y)
        }

        // Directional fallback if port ID is unspecified or generic
        let isInput = portId.lowercased().contains("in")
        if isInput {
            if let firstInput = boundaryPorts.first(where: { $0.direction == .input }) {
                return anchorPoint(for: firstInput.id)
            }
            return CGPoint(x: positionX, y: positionY + height / 2)
        } else {
            if let firstOutput = boundaryPorts.first(where: { $0.direction == .output }) {
                return anchorPoint(for: firstOutput.id)
            }
            return CGPoint(x: positionX + width, y: positionY + height / 2)
        }
    }
}

// MARK: - Boundary Port

/// Declared boundary pin on a parent node or an encapsulation boundary rail.
public struct BoundaryPort: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public var label: String
    public var direction: PortDirection
    public var typeHint: String?

    public enum PortDirection: String, Codable, Sendable {
        case input
        case output
    }

    public init(
        id: String,
        label: String,
        direction: PortDirection,
        typeHint: String? = nil
    ) {
        self.id = id
        self.label = label
        self.direction = direction
        self.typeHint = typeHint
    }
}

// MARK: - Canvas Edge & Endpoints

/// Represents directional dataflow wiring between ports with strongly-typed endpoints.
public struct CanvasEdge: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public var tier: Int                   // 0 for Tier 0 peer wiring, 1 for Tier 1 internal wiring
    public var parentComponentId: String?  // nil for Tier 0, parent node ID for Tier 1
    public var source: EdgeEndpoint
    public var target: EdgeEndpoint

    public init(
        id: String,
        tier: Int = 0,
        parentComponentId: String? = nil,
        source: EdgeEndpoint,
        target: EdgeEndpoint
    ) {
        self.id = id
        self.tier = tier
        self.parentComponentId = parentComponentId
        self.source = source
        self.target = target
    }
}

/// Strongly-typed endpoint connection: either directly to a node's declared port or to a parent boundary rail.
public enum EdgeEndpoint: Codable, Sendable, Equatable {
    case nodePort(nodeId: String, portId: String)
    case parentBoundary(portId: String)
}

// MARK: - Agent Proposal DTOs

/// Coordinate-free component DTO submitted by autonomous agents.
public struct ProposedComponent: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public var title: String
    public var tier: Int
    public var parentId: String?
    public var boundaryPorts: [BoundaryPort]
    public var status: CanvasNode.NodeStatus

    public init(
        id: String,
        title: String,
        tier: Int = 0,
        parentId: String? = nil,
        boundaryPorts: [BoundaryPort] = [],
        status: CanvasNode.NodeStatus = .planned
    ) {
        self.id = id
        self.title = title
        self.tier = tier
        self.parentId = parentId
        self.boundaryPorts = boundaryPorts
        self.status = status
    }
}

/// The atomic diff proposal generated by `propose_graph_edits`.
public struct GraphDiffProposal: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let baseGraphRevision: Int
    public let justification: String
    public let addedNodes: [ProposedComponent]
    public let removedNodeIds: [String]
    public let addedEdges: [CanvasEdge]
    public let removedEdgeIds: [String]

    public init(
        id: UUID = UUID(),
        baseGraphRevision: Int,
        justification: String,
        addedNodes: [ProposedComponent] = [],
        removedNodeIds: [String] = [],
        addedEdges: [CanvasEdge] = [],
        removedEdgeIds: [String] = []
    ) {
        self.id = id
        self.baseGraphRevision = baseGraphRevision
        self.justification = justification
        self.addedNodes = addedNodes
        self.removedNodeIds = removedNodeIds
        self.addedEdges = addedEdges
        self.removedEdgeIds = removedEdgeIds
    }
}
