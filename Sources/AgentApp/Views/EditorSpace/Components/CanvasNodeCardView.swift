import SwiftUI
import AgentCore

public struct CanvasNodeCardView: View {
    public let node: CanvasNode
    public let isSelected: Bool
    public let zoomScale: CGFloat
    public var onSelect: () -> Void
    public var onMove: (CGPoint) -> Void
    public var onCommitMove: (_ originalPos: CGPoint, _ finalPos: CGPoint) -> Void
    public var onDrillDown: () -> Void
    public var onOpenSpec: () -> Void
    public var onDelete: () -> Void
    public var onStartWiring: (String, CGPoint) -> Void
    public var onUpdateWiring: (CGPoint) -> Void
    public var onEndWiring: (String, CGPoint) -> Void
    public var onPromotePort: ((String) -> Void)? = nil

    @State private var dragInitialPosition: CGPoint? = nil
    @State private var hoveredPortId: String? = nil
    @State private var isWiringActive: Bool = false

    public init(
        node: CanvasNode,
        isSelected: Bool = false,
        zoomScale: CGFloat = 1.0,
        onSelect: @escaping () -> Void,
        onMove: @escaping (CGPoint) -> Void,
        onCommitMove: @escaping (_ originalPos: CGPoint, _ finalPos: CGPoint) -> Void,
        onDrillDown: @escaping () -> Void,
        onOpenSpec: @escaping () -> Void,
        onDelete: @escaping () -> Void,
        onStartWiring: @escaping (String, CGPoint) -> Void,
        onUpdateWiring: @escaping (CGPoint) -> Void,
        onEndWiring: @escaping (String, CGPoint) -> Void,
        onPromotePort: ((String) -> Void)? = nil
    ) {
        self.node = node
        self.isSelected = isSelected
        self.zoomScale = zoomScale
        self.onSelect = onSelect
        self.onMove = onMove
        self.onCommitMove = onCommitMove
        self.onDrillDown = onDrillDown
        self.onOpenSpec = onOpenSpec
        self.onDelete = onDelete
        self.onStartWiring = onStartWiring
        self.onUpdateWiring = onUpdateWiring
        self.onEndWiring = onEndWiring
        self.onPromotePort = onPromotePort
    }

    private var inputPorts: [BoundaryPort] {
        node.boundaryPorts.filter { $0.direction == .input }
    }

    private var outputPorts: [BoundaryPort] {
        node.boundaryPorts.filter { $0.direction == .output }
    }

    public var body: some View {
        ZStack {
            // Interactive Card Body (isolated from peripheral port pins so pin drags never move the card)
            ZStack {
                // Card background & borders
                RoundedRectangle(cornerRadius: 8)
                    .fill(PS2Theme.glassBackground.opacity(0.88))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(
                                isSelected ? PS2Theme.cyanGlow : PS2Theme.cardBorder,
                                lineWidth: isSelected ? 2 : 1
                            )
                    )
                    .shadow(color: isSelected ? PS2Theme.cyanGlow.opacity(0.4) : Color.black.opacity(0.4), radius: isSelected ? 8 : 4)

                // Content
                VStack(alignment: .leading, spacing: 6) {
                    // Header: Status badge, Title, Doc icon
                    HStack(alignment: .center, spacing: 6) {
                        Circle()
                            .fill(statusColor(node.status))
                            .frame(width: 7, height: 7)

                        Text(node.title)
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Spacer()

                        // Document Spec Icon
                        Button(action: onOpenSpec) {
                            Image(systemName: "doc.text.fill")
                                .font(.system(size: 11))
                                .foregroundColor(PS2Theme.cyanGlow.opacity(0.9))
                        }
                        .buttonStyle(.plain)
                        .help("Open Specification: \(node.docSlug).md")
                    }

                    // Subtitle: Tier and Port counts
                    HStack(spacing: 6) {
                        Text(node.tier == 0 ? "SUBSYSTEM" : "MECHANISM")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.6))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.black.opacity(0.3))
                            .cornerRadius(3)

                        Spacer()

                        Text("\(node.boundaryPorts.count) ports")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundColor(.white.opacity(0.6))
                    }

                    Spacer(minLength: 0)

                    // Port labels list preview
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(inputPorts.prefix(2)) { port in
                                Text("◀ \(port.label)")
                                    .font(.system(size: 8, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.6))
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 3) {
                            ForEach(outputPorts.prefix(2)) { port in
                                Text("\(port.label) ▶")
                                    .font(.system(size: 8, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.6))
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .padding(10)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .onTapGesture(count: 2) {
                if node.tier == 0 {
                    onDrillDown()
                }
            }
            .onTapGesture {
                onSelect()
            }
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named("EditorCanvasSpace"))
                    .onChanged { value in
                        let initial = dragInitialPosition ?? CGPoint(x: node.positionX, y: node.positionY)
                        if dragInitialPosition == nil {
                            dragInitialPosition = initial
                        }
                        let currentPos = CGPoint(
                            x: initial.x + value.translation.width / zoomScale,
                            y: initial.y + value.translation.height / zoomScale
                        )
                        onMove(currentPos)
                    }
                    .onEnded { value in
                        let initial = dragInitialPosition ?? CGPoint(x: node.positionX, y: node.positionY)
                        let finalPos = CGPoint(
                            x: initial.x + value.translation.width / zoomScale,
                            y: initial.y + value.translation.height / zoomScale
                        )
                        dragInitialPosition = nil
                        onCommitMove(initial, finalPos)
                    }
            )

            // Input Port Pins along the left edge (sits above card body gesture layer)
            VStack(spacing: 0) {
                ForEach(inputPorts) { port in
                    portPinView(port: port, isInput: true)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 24)
            .position(x: 0, y: node.height / 2)

            // Output Port Pins along the right edge (sits above card body gesture layer)
            VStack(spacing: 0) {
                ForEach(outputPorts) { port in
                    portPinView(port: port, isInput: false)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 24)
            .position(x: node.width, y: node.height / 2)
        }
        .frame(width: node.width, height: node.height)
        .contextMenu {
            if node.tier == 0 {
                Button("Drill Down (Open Subsystem)") {
                    onDrillDown()
                }
            }
            Button("Open Specification Document") {
                onOpenSpec()
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label("Delete Component", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func portPinView(port: BoundaryPort, isInput: Bool) -> some View {
        let isHovered = hoveredPortId == port.id

        ZStack {
            Circle()
                .fill(isInput ? PS2Theme.royalBlue : PS2Theme.cyanGlow)
                .frame(width: isHovered ? 12 : 9, height: isHovered ? 12 : 9)
                .overlay(
                    Circle()
                        .stroke(Color.white, lineWidth: isHovered ? 2 : 1)
                )
                .shadow(color: isInput ? PS2Theme.royalBlue : PS2Theme.cyanGlow, radius: isHovered ? 6 : 2)
        }
        .frame(width: 24, height: 24)
        .contentShape(Circle())
        .onHover { hovering in
            hoveredPortId = hovering ? port.id : nil
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named("EditorCanvasSpace"))
                .onChanged { value in
                    if !isWiringActive {
                        isWiringActive = true
                        let anchor = node.anchorPoint(for: port.id) ?? CGPoint(x: node.positionX, y: node.positionY)
                        onStartWiring(port.id, anchor)
                    }
                    onUpdateWiring(value.location)
                }
                .onEnded { value in
                    isWiringActive = false
                    onEndWiring(port.id, value.location)
                }
        )
        .contextMenu {
            if node.tier == 1, let onPromote = onPromotePort {
                Button("Expose as Parent Boundary Port") {
                    onPromote(port.id)
                }
            }
        }
    }

    private func statusColor(_ status: CanvasNode.NodeStatus) -> Color {
        switch status {
        case .planned: return Color.gray
        case .inProgress: return PS2Theme.amber
        case .implemented: return PS2Theme.cyanGlow
        case .verified: return Color.green
        }
    }
}
