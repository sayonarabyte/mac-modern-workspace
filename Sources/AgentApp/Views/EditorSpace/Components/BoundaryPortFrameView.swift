import SwiftUI
import AgentCore

public struct BoundaryPortFrameView: View {
    public let parentNode: CanvasNode
    public let subNodes: [CanvasNode]
    public var onWireBoundaryPort: (String, Bool) -> Void

    public init(
        parentNode: CanvasNode,
        subNodes: [CanvasNode],
        onWireBoundaryPort: @escaping (String, Bool) -> Void
    ) {
        self.parentNode = parentNode
        self.subNodes = subNodes
        self.onWireBoundaryPort = onWireBoundaryPort
    }

    public var computedBounds: CGRect {
        if subNodes.isEmpty {
            return CGRect(x: 60, y: 60, width: 840, height: 600)
        }

        let minX = subNodes.map(\.positionX).min() ?? 100
        let maxX = subNodes.map { $0.positionX + $0.width }.max() ?? 900
        let minY = subNodes.map(\.positionY).min() ?? 100
        let maxY = subNodes.map { $0.positionY + $0.height }.max() ?? 700

        var width = maxX - minX + 240
        var height = maxY - minY + 200

        width = max(840, width)
        height = max(600, height)

        let originX = minX - 120
        let originY = minY - 100

        return CGRect(x: originX, y: originY, width: width, height: height)
    }

    private var inputPorts: [BoundaryPort] {
        parentNode.boundaryPorts.filter { $0.direction == .input }
    }

    private var outputPorts: [BoundaryPort] {
        parentNode.boundaryPorts.filter { $0.direction == .output }
    }

    public var body: some View {
        let bounds = computedBounds

        ZStack(alignment: .topLeading) {
            // World-space boundary frame box
            RoundedRectangle(cornerRadius: 12)
                .stroke(
                    PS2Theme.royalBlue.opacity(0.6),
                    style: StrokeStyle(lineWidth: 2, dash: [8, 6])
                )
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(PS2Theme.royalBlue.opacity(0.04))
                )
                .frame(width: bounds.width, height: bounds.height)
                .allowsHitTesting(false)

            // Header Banner
            HStack(spacing: 8) {
                Image(systemName: "square.dashed")
                    .font(.system(size: 11))
                    .foregroundColor(PS2Theme.cyanGlow)

                Text("ENCAPSULATION: \(parentNode.title.uppercased())")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(PS2Theme.cyanGlow)

                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.4))
            .cornerRadius(8)
            .padding(8)
            .frame(width: bounds.width, alignment: .leading)

            // Left Margin Rail (Input Ports)
            VStack(alignment: .leading, spacing: 14) {
                Text("INLETS")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.6))
                    .padding(.bottom, 4)

                ForEach(inputPorts) { port in
                    railPortChip(port: port, isInput: true)
                }
                Spacer()
            }
            .padding(.top, 48)
            .padding(.leading, 12)

            // Right Margin Rail (Output Ports)
            VStack(alignment: .trailing, spacing: 14) {
                Text("OUTLETS")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.6))
                    .padding(.bottom, 4)

                ForEach(outputPorts) { port in
                    railPortChip(port: port, isInput: false)
                }
                Spacer()
            }
            .padding(.top, 48)
            .padding(.trailing, 12)
            .frame(width: bounds.width, alignment: .trailing)
        }
        .frame(width: bounds.width, height: bounds.height)
    }

    @ViewBuilder
    private func railPortChip(port: BoundaryPort, isInput: Bool) -> some View {
        HStack(spacing: 6) {
            if isInput {
                Circle()
                    .fill(PS2Theme.royalBlue)
                    .frame(width: 8, height: 8)
            }

            VStack(alignment: isInput ? .leading : .trailing, spacing: 1) {
                Text(port.label)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white)
                if let hint = port.typeHint {
                    Text(hint)
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundColor(.white.opacity(0.6))
                }
            }

            if !isInput {
                Circle()
                    .fill(PS2Theme.cyanGlow)
                    .frame(width: 8, height: 8)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.6))
        .cornerRadius(5)
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(isInput ? PS2Theme.royalBlue : PS2Theme.cyanGlow, lineWidth: 1)
        )
        .onTapGesture {
            onWireBoundaryPort(port.id, isInput)
        }
    }
}
