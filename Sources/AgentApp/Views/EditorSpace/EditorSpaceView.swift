import SwiftUI
import AgentCore

public struct EditorSpaceView: View {
    @Bindable var viewModel: EditorSpaceViewModel
    @Bindable var workspaceViewModel: WorkspaceViewModel
    @Environment(\.zoomState) private var zoomState

    @State private var isAddingNodeSheetPresented: Bool = false
    @State private var newNodeTitle: String = ""
    @State private var dragStartPanOffset: CGSize? = nil

    public init(viewModel: EditorSpaceViewModel, workspaceViewModel: WorkspaceViewModel) {
        self.viewModel = viewModel
        self.workspaceViewModel = workspaceViewModel
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // Header Bar (Breadcrumbs, Actions, Title)
                headerBar
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.55))

                Divider().background(PS2Theme.cardBorder)

                // Interactive 2D Canvas Surface
                GeometryReader { geo in
                    let size = geo.size

                    ZStack {
                        // 1. Immediate-Mode Edge Splines & Grid
                        CanvasEdgesView(
                            nodes: viewModel.visibleNodes,
                            edges: viewModel.visibleEdges,
                            activeWiringSession: viewModel.activeWiringSession,
                            panOffset: viewModel.panOffset,
                            zoomScale: viewModel.zoomScale,
                            boundaryFrameBounds: boundaryFrameBounds,
                            onDeleteEdge: { edgeId in
                                viewModel.deleteEdge(id: edgeId)
                            }
                        )

                        // 2. World-Space Boundary Frame (Tier 1 only)
                        if viewModel.activeTier == 1, let parentNode = viewModel.currentParentNode {
                            let bounds = boundaryFrameBounds ?? CGRect(x: 60, y: 60, width: 840, height: 600)
                            BoundaryPortFrameView(
                                parentNode: parentNode,
                                subNodes: viewModel.visibleNodes,
                                onWireBoundaryPort: { portId, isInput in
                                    handleBoundaryPortTap(portId: portId, isInput: isInput)
                                }
                            )
                            .scaleEffect(viewModel.zoomScale)
                            .position(
                                viewModel.worldToScreen(
                                    point: CGPoint(x: bounds.midX, y: bounds.midY),
                                    viewSize: size
                                )
                            )
                        }

                        // 3. Draggable Node Cards
                        ForEach(viewModel.visibleNodes) { node in
                            CanvasNodeCardView(
                                node: node,
                                isSelected: viewModel.selectedNodeIds.contains(node.id),
                                zoomScale: viewModel.zoomScale,
                                onSelect: {
                                    viewModel.selectedNodeIds = [node.id]
                                },
                                onMove: { livePos in
                                    viewModel.moveNodeLive(id: node.id, to: livePos)
                                },
                                onCommitMove: { initialPos, finalPos in
                                    viewModel.commitNodeMove(id: node.id, from: initialPos, to: finalPos)
                                },
                                onDrillDown: {
                                    viewModel.drillDown(to: node.id)
                                },
                                onOpenSpec: {
                                    openSpecification(for: node)
                                },
                                onDelete: {
                                    viewModel.deleteNode(id: node.id)
                                },
                                onStartWiring: { portId, anchor in
                                    let source = EdgeEndpoint.nodePort(nodeId: node.id, portId: portId)
                                    viewModel.activeWiringSession = WiringSession(
                                        sourceEndpoint: source,
                                        startPoint: anchor,
                                        currentPoint: anchor
                                    )
                                },
                                onUpdateWiring: { canvasLocation in
                                    updateWiring(fromNodeId: node.id, canvasLocation: canvasLocation, viewSize: size)
                                },
                                onEndWiring: { portId, canvasLocation in
                                    completeWiring(fromNodeId: node.id, fromPortId: portId, dropLocation: canvasLocation, viewSize: size)
                                },
                                onPromotePort: { portId in
                                    viewModel.promotePort(fromSubNodeId: node.id, portId: portId)
                                }
                            )
                            .scaleEffect(viewModel.zoomScale)
                            .position(
                                viewModel.worldToScreen(
                                    point: CGPoint(
                                        x: node.positionX + node.width / 2,
                                        y: node.positionY + node.height / 2
                                    ),
                                    viewSize: size
                                )
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .coordinateSpace(name: "EditorCanvasSpace")
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                guard viewModel.activeWiringSession == nil else { return }
                                if dragStartPanOffset == nil {
                                    dragStartPanOffset = viewModel.panOffset
                                }
                                if let start = dragStartPanOffset {
                                    viewModel.panOffset = CGSize(
                                        width: start.width + value.translation.width,
                                        height: start.height + value.translation.height
                                    )
                                }
                            }
                            .onEnded { _ in
                                dragStartPanOffset = nil
                                viewModel.scheduleDebouncedSave()
                            }
                    )
                    .gesture(
                        MagnificationGesture()
                            .onChanged { scale in
                                let newScale = viewModel.zoomScale * scale
                                viewModel.zoomScale = max(0.3, min(2.5, newScale))
                            }
                            .onEnded { _ in
                                viewModel.scheduleDebouncedSave()
                            }
                    )
                }
            }

            // Bottom-Right Floating Controls
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    floatingControls
                        .padding(16)
                }
            }
        }
        .onAppear {
            if !viewModel.isLoaded {
                viewModel.load()
            }
        }
        .sheet(isPresented: $isAddingNodeSheetPresented) {
            addNodeModal
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: 12) {
            // Sticky Breadcrumbs
            HStack(spacing: 6) {
                Button(action: { viewModel.popToTier0() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "cpu")
                            .font(.system(size: 11))
                        Text("System")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundColor(viewModel.activeTier == 0 ? PS2Theme.cyanGlow : .white)
                }
                .buttonStyle(.plain)

                if viewModel.activeTier == 1, let parent = viewModel.currentParentNode {
                    Text("/")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.6))

                    Text(parent.title)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(PS2Theme.cyanGlow)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.4))
            .cornerRadius(5)
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(PS2Theme.cardBorder, lineWidth: 1)
            )

            // Add Node Button
            Button(action: {
                newNodeTitle = ""
                isAddingNodeSheetPresented = true
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                    Text(viewModel.activeTier == 0 ? "Add Subsystem" : "Add Mechanism")
                }
                .font(.system(size: 13))
            }
            .buttonStyle(PS2ButtonStyle(isProminent: true))

            Spacer()

            // Header Title
            HStack(spacing: 8) {
                Circle()
                    .fill(PS2Theme.cyanGlow)
                    .frame(width: 6, height: 6)
                Text("EDITOR SPACE")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                    .tracking(1.5)
            }
        }
    }

    // MARK: - Floating Controls

    private var floatingControls: some View {
        HStack(spacing: 10) {
            Button(action: { viewModel.zoomScale = max(0.3, viewModel.zoomScale - 0.15) }) {
                Image(systemName: "minus")
                    .font(.system(size: 13, weight: .bold))
            }
            .buttonStyle(PS2ButtonStyle(isProminent: false))

            Text("\(Int(viewModel.zoomScale * 100))%")
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
                .frame(width: 52)

            Button(action: { viewModel.zoomScale = min(2.5, viewModel.zoomScale + 0.15) }) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
            }
            .buttonStyle(PS2ButtonStyle(isProminent: false))

            Button(action: {
                viewModel.zoomScale = 1.0
                viewModel.panOffset = .zero
            }) {
                Text("RESET")
                    .font(.system(size: 12, weight: .bold))
            }
            .buttonStyle(PS2ButtonStyle(isProminent: false))
        }
        .padding(8)
        .background(Color.black.opacity(0.75))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(PS2Theme.cardBorder, lineWidth: 1)
        )
    }

    // MARK: - Add Node Modal

    private var addNodeModal: some View {
        VStack(spacing: 16) {
            Text(viewModel.activeTier == 0 ? "CREATE SUBSYSTEM COMPONENT" : "CREATE INTERNAL MECHANISM")
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundColor(PS2Theme.cyanGlow)

            TextField("Component Title (e.g. Storage Subsystem)", text: $newNodeTitle)
                .textFieldStyle(.plain)
                .padding(8)
                .background(Color.black.opacity(0.5))
                .cornerRadius(4)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(PS2Theme.cardBorder, lineWidth: 1))
                .font(.system(size: 12, design: .monospaced))

            HStack(spacing: 12) {
                Button("Cancel") {
                    isAddingNodeSheetPresented = false
                }
                .buttonStyle(PS2ButtonStyle(isProminent: false))

                Button("Create") {
                    guard !newNodeTitle.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    let tier = viewModel.activeTier
                    let parentId = viewModel.selectedParentNodeId
                    let pos = CGPoint(x: 120 + Double(viewModel.visibleNodes.count * 40),
                                      y: 120 + Double(viewModel.visibleNodes.count * 30))
                    viewModel.addNode(title: newNodeTitle, tier: tier, parentId: parentId, position: pos)
                    isAddingNodeSheetPresented = false
                }
                .buttonStyle(PS2ButtonStyle(isProminent: true))
            }
        }
        .padding(24)
        .frame(width: 380)
        .background(PS2Theme.glassBackground)
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(PS2Theme.cyanGlow, lineWidth: 1))
    }

    // MARK: - Helpers

    private var boundaryFrameBounds: CGRect? {
        guard viewModel.activeTier == 1, let parent = viewModel.currentParentNode else { return nil }
        let frame = BoundaryPortFrameView(parentNode: parent, subNodes: viewModel.visibleNodes, onWireBoundaryPort: { _, _ in })
        return frame.computedBounds
    }

    private func openSpecification(for node: CanvasNode) {
        Task {
            let fs = ArchitectureFileSystem(projectRootURL: viewModel.projectRootURL)
            do {
                let specURL = try await fs.ensureNodeDocument(slug: node.docSlug, title: node.title)
                workspaceViewModel.layoutState.visiblePanes.append(.codeViewer)
                workspaceViewModel.selectFile(url: specURL)
            } catch {
                viewModel.errorMessage = "Unable to create spec document: \(error.localizedDescription)"
            }
        }
    }

    private func handleBoundaryPortTap(portId: String, isInput: Bool) {
        guard let session = viewModel.activeWiringSession else { return }
        // Wire from node to boundary rail
        let target = EdgeEndpoint.parentBoundary(portId: portId)
        viewModel.addEdge(
            source: session.sourceEndpoint,
            target: target,
            tier: 1,
            parentComponentId: viewModel.selectedParentNodeId
        )
        viewModel.activeWiringSession = nil
    }

    private func updateWiring(fromNodeId: String, canvasLocation: CGPoint, viewSize: CGSize) {
        guard var session = viewModel.activeWiringSession else { return }
        let worldPoint = viewModel.screenToWorld(point: canvasLocation, viewSize: viewSize)

        if let snapMatch = findSnapTarget(fromNodeId: fromNodeId, at: worldPoint) {
            session.currentPoint = snapMatch.anchor
        } else {
            session.currentPoint = worldPoint
        }
        viewModel.activeWiringSession = session
    }

    private func completeWiring(fromNodeId: String, fromPortId: String, dropLocation: CGPoint, viewSize: CGSize) {
        guard let session = viewModel.activeWiringSession else {
            viewModel.activeWiringSession = nil
            return
        }
        let dropPoint = viewModel.screenToWorld(point: dropLocation, viewSize: viewSize)

        if let snapMatch = findSnapTarget(fromNodeId: fromNodeId, at: dropPoint),
           session.sourceEndpoint != snapMatch.endpoint {
            // Normalize edge direction so cables always originate from outputs -> inputs when node-to-node
            var canonicalSource = session.sourceEndpoint
            var canonicalTarget = snapMatch.endpoint

            if case .nodePort(let targetNodeId, let targetPortId) = snapMatch.endpoint,
               let sourceNode = viewModel.visibleNodes.first(where: { $0.id == fromNodeId }),
               let targetNode = viewModel.visibleNodes.first(where: { $0.id == targetNodeId }),
               let sourcePort = sourceNode.boundaryPorts.first(where: { $0.id == fromPortId }),
               let targetPort = targetNode.boundaryPorts.first(where: { $0.id == targetPortId }),
               sourcePort.direction == .input && targetPort.direction == .output {
                canonicalSource = snapMatch.endpoint
                canonicalTarget = session.sourceEndpoint
            } else if case .parentBoundary = snapMatch.endpoint,
                      let sourceNode = viewModel.visibleNodes.first(where: { $0.id == fromNodeId }),
                      let sourcePort = sourceNode.boundaryPorts.first(where: { $0.id == fromPortId }),
                      sourcePort.direction == .input {
                canonicalSource = snapMatch.endpoint
                canonicalTarget = session.sourceEndpoint
            }

            let isDuplicate = viewModel.manifest.edges.contains { existing in
                (existing.source == canonicalSource && existing.target == canonicalTarget) ||
                (existing.source == canonicalTarget && existing.target == canonicalSource)
            }

            if !isDuplicate {
                viewModel.addEdge(
                    source: canonicalSource,
                    target: canonicalTarget,
                    tier: viewModel.activeTier,
                    parentComponentId: viewModel.selectedParentNodeId
                )
            }
        }
        viewModel.activeWiringSession = nil
    }

    private func findSnapTarget(fromNodeId: String, at worldPoint: CGPoint) -> (endpoint: EdgeEndpoint, anchor: CGPoint)? {
        let snapRadius: CGFloat = 44.0
        var bestDist = snapRadius
        var bestMatch: (EdgeEndpoint, CGPoint)? = nil

        // 1. Closest port pin on any other visible component
        for targetNode in viewModel.visibleNodes where targetNode.id != fromNodeId {
            for port in targetNode.boundaryPorts {
                if let anchor = targetNode.anchorPoint(for: port.id) {
                    let dist = hypot(anchor.x - worldPoint.x, anchor.y - worldPoint.y)
                    if dist <= bestDist {
                        bestDist = dist
                        bestMatch = (.nodePort(nodeId: targetNode.id, portId: port.id), anchor)
                    }
                }
            }
        }

        // 2. Fallback to Tier 1 boundary frame rails
        if bestMatch == nil, viewModel.activeTier == 1, let parent = viewModel.currentParentNode, let bounds = boundaryFrameBounds {
            if abs(worldPoint.x - bounds.minX) <= 52.0,
               let inPort = parent.boundaryPorts.first(where: { $0.direction == .input }) {
                return (.parentBoundary(portId: inPort.id), CGPoint(x: bounds.minX, y: bounds.midY))
            } else if abs(worldPoint.x - bounds.maxX) <= 52.0,
                      let outPort = parent.boundaryPorts.first(where: { $0.direction == .output }) {
                return (.parentBoundary(portId: outPort.id), CGPoint(x: bounds.maxX, y: bounds.midY))
            }
        }

        return bestMatch
    }
}
