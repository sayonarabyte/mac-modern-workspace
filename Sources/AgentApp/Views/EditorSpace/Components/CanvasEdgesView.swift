import SwiftUI
import AgentCore

public struct CanvasEdgesView: View {
    public let nodes: [CanvasNode]
    public let edges: [CanvasEdge]
    public let activeWiringSession: WiringSession?
    public let panOffset: CGSize
    public let zoomScale: CGFloat
    public let boundaryFrameBounds: CGRect?
    public var onDeleteEdge: ((String) -> Void)?

    @State private var hoveredEdgeId: String? = nil

    public init(
        nodes: [CanvasNode],
        edges: [CanvasEdge],
        activeWiringSession: WiringSession? = nil,
        panOffset: CGSize = .zero,
        zoomScale: CGFloat = 1.0,
        boundaryFrameBounds: CGRect? = nil,
        onDeleteEdge: ((String) -> Void)? = nil
    ) {
        self.nodes = nodes
        self.edges = edges
        self.activeWiringSession = activeWiringSession
        self.panOffset = panOffset
        self.zoomScale = zoomScale
        self.boundaryFrameBounds = boundaryFrameBounds
        self.onDeleteEdge = onDeleteEdge
    }

    public var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let transform = CGAffineTransform(
                translationX: size.width / 2 + panOffset.width,
                y: size.height / 2 + panOffset.height
            ).scaledBy(x: zoomScale, y: zoomScale)

            let nodeMap = buildNodeMap()
            let computedEdges = computeEdges(nodeMap: nodeMap)

            ZStack {
                // 1. Immediate-mode background grid and glowing splines
                Canvas { context, canvasSize in
                    context.translateBy(x: canvasSize.width / 2 + panOffset.width, y: canvasSize.height / 2 + panOffset.height)
                    context.scaleBy(x: zoomScale, y: zoomScale)

                    // Background grid dots
                    renderGrid(context: &context, size: canvasSize)

                    // Render active edges
                    for item in computedEdges {
                        let isHovered = hoveredEdgeId == item.edge.id
                        let glowColor = isHovered ? PS2Theme.amber.opacity(0.6) : PS2Theme.cyanGlow.opacity(0.3)
                        let coreColor = isHovered ? PS2Theme.amber : PS2Theme.cyanGlow
                        let glowWidth: CGFloat = isHovered ? 6.0 : 4.0
                        let coreWidth: CGFloat = isHovered ? 2.5 : 1.8

                        context.stroke(
                            item.path,
                            with: .color(glowColor),
                            lineWidth: glowWidth
                        )
                        context.stroke(
                            item.path,
                            with: .color(coreColor),
                            lineWidth: coreWidth
                        )
                    }

                    // Render active drag connection line
                    if let wiring = activeWiringSession {
                        let dragPath = cubicBezierPath(from: wiring.startPoint, to: wiring.currentPoint)
                        context.stroke(
                            dragPath,
                            with: .color(PS2Theme.amber),
                            style: StrokeStyle(lineWidth: 2, dash: [6, 4])
                        )
                    }
                }

                // 2. Interactive hit-test and context menu overlay for each edge
                ForEach(computedEdges, id: \.edge.id) { item in
                    let screenPath = item.path.applying(transform)
                    screenPath
                        .stroke(Color.clear, lineWidth: max(16, 20 * zoomScale))
                        .contentShape(screenPath.strokedPath(StrokeStyle(lineWidth: max(16, 20 * zoomScale), lineCap: .round, lineJoin: .round)))
                        .onHover { isHovered in
                            if isHovered {
                                hoveredEdgeId = item.edge.id
                            } else if hoveredEdgeId == item.edge.id {
                                hoveredEdgeId = nil
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                onDeleteEdge?(item.edge.id)
                            } label: {
                                Label("Delete Connection", systemImage: "trash")
                            }
                        }
                }
            }
        }
    }

    // MARK: - Grid Rendering

    private func renderGrid(context: inout GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2 + panOffset.width, y: size.height / 2 + panOffset.height)
        let minWorldX = -center.x / zoomScale
        let maxWorldX = (size.width - center.x) / zoomScale
        let minWorldY = -center.y / zoomScale
        let maxWorldY = (size.height - center.y) / zoomScale

        let gridSpacing: CGFloat = 32.0
        let startGridX = floor(minWorldX / gridSpacing) * gridSpacing
        let endGridX = ceil(maxWorldX / gridSpacing) * gridSpacing
        let startGridY = floor(minWorldY / gridSpacing) * gridSpacing
        let endGridY = ceil(maxWorldY / gridSpacing) * gridSpacing

        var gridPath = Path()
        var gx = startGridX
        while gx <= endGridX {
            var gy = startGridY
            while gy <= endGridY {
                gridPath.addEllipse(in: CGRect(x: gx - 1, y: gy - 1, width: 2, height: 2))
                gy += gridSpacing
            }
            gx += gridSpacing
        }
        context.fill(gridPath, with: .color(PS2Theme.cardBorder.opacity(0.35)))
    }

    // MARK: - Edge Computation

    private func buildNodeMap() -> [String: CanvasNode] {
        var nodeMap: [String: CanvasNode] = [:]
        for node in nodes {
            nodeMap[node.id] = node
            nodeMap[node.id.lowercased()] = node
            nodeMap[node.docSlug.lowercased()] = node
            nodeMap[node.title.lowercased()] = node
            let clean = node.title.lowercased().replacingOccurrences(of: " ", with: "-")
            nodeMap[clean] = node
        }
        return nodeMap
    }

    private func computeEdges(nodeMap: [String: CanvasNode]) -> [(edge: CanvasEdge, path: Path)] {
        edges.compactMap { edge in
            guard let startPoint = resolveEndpoint(edge.source, nodeMap: nodeMap),
                  let endPoint = resolveEndpoint(edge.target, nodeMap: nodeMap) else {
                return nil
            }

            let srcNode = findNode(edge.source, nodeMap: nodeMap)
            let dstNode = findNode(edge.target, nodeMap: nodeMap)

            let route = EdgeRouteCalculator.computeRoute(
                from: startPoint,
                to: endPoint,
                sourceNode: srcNode,
                targetNode: dstNode,
                allNodes: nodes
            )

            let path: Path
            switch route {
            case .directBezier(let s, let e, let c1, let c2):
                var p = Path()
                p.move(to: s)
                p.addCurve(to: e, control1: c1, control2: c2)
                path = p
            case .waypoints(let wps):
                path = filletedPath(from: wps)
            }

            return (edge, path)
        }
    }

    // MARK: - Endpoint & Node Resolution

    private func resolveEndpoint(_ endpoint: EdgeEndpoint, nodeMap: [String: CanvasNode]) -> CGPoint? {
        switch endpoint {
        case .nodePort(let nodeId, let portId):
            let matchedNode = nodeMap[nodeId]
                ?? nodeMap[nodeId.lowercased()]
                ?? nodes.first(where: {
                    let cleanKey = nodeId.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")
                    let cleanTitle = $0.title.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")
                    let cleanSlug = $0.docSlug.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")
                    return cleanTitle == cleanKey || cleanSlug == cleanKey
                })
            guard let node = matchedNode else { return nil }
            return node.anchorPoint(for: portId)

        case .parentBoundary(let portId):
            guard let bounds = boundaryFrameBounds else { return nil }
            if portId.contains("in") {
                return CGPoint(x: bounds.minX, y: bounds.midY)
            } else {
                return CGPoint(x: bounds.maxX, y: bounds.midY)
            }
        }
    }

    private func findNode(_ endpoint: EdgeEndpoint, nodeMap: [String: CanvasNode]) -> CanvasNode? {
        switch endpoint {
        case .nodePort(let nodeId, _):
            return nodeMap[nodeId]
                ?? nodeMap[nodeId.lowercased()]
                ?? nodes.first(where: {
                    let cleanKey = nodeId.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")
                    let cleanTitle = $0.title.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")
                    let cleanSlug = $0.docSlug.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")
                    return cleanTitle == cleanKey || cleanSlug == cleanKey
                })
        case .parentBoundary:
            return nil
        }
    }

    // MARK: - Path Helpers

    private func filletedPath(from waypoints: [CGPoint], cornerRadius: CGFloat = 12.0) -> Path {
        guard waypoints.count > 1 else { return Path() }
        if waypoints.count == 2 {
            var p = Path()
            p.move(to: waypoints[0])
            p.addLine(to: waypoints[1])
            return p
        }

        var path = Path()
        path.move(to: waypoints[0])

        for i in 1..<(waypoints.count - 1) {
            let prev = waypoints[i - 1]
            let curr = waypoints[i]
            let next = waypoints[i + 1]

            let dIn = CGPoint(x: curr.x - prev.x, y: curr.y - prev.y)
            let dOut = CGPoint(x: next.x - curr.x, y: next.y - curr.y)

            let lenIn = hypot(dIn.x, dIn.y)
            let lenOut = hypot(dOut.x, dOut.y)

            if lenIn < 1 || lenOut < 1 {
                path.addLine(to: curr)
                continue
            }

            let r = min(cornerRadius, lenIn / 2.0, lenOut / 2.0)

            let pA = CGPoint(
                x: curr.x - (dIn.x / lenIn) * r,
                y: curr.y - (dIn.y / lenIn) * r
            )
            let pB = CGPoint(
                x: curr.x + (dOut.x / lenOut) * r,
                y: curr.y + (dOut.y / lenOut) * r
            )

            path.addLine(to: pA)
            path.addQuadCurve(to: pB, control: curr)
        }

        path.addLine(to: waypoints.last!)
        return path
    }

    private func cubicBezierPath(from start: CGPoint, to end: CGPoint) -> Path {
        var path = Path()
        path.move(to: start)

        let dx = max(abs(end.x - start.x) * 0.5, 48.0)
        let control1 = CGPoint(x: start.x + dx, y: start.y)
        let control2 = CGPoint(x: end.x - dx, y: end.y)

        path.addCurve(to: end, control1: control1, control2: control2)
        return path
    }
}
