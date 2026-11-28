import SwiftUI
import AgentCore

public struct PS2GraphProposalCard: View {
    public let proposal: GraphDiffProposal
    public var onApprove: () -> Void
    public var onReject: (String) -> Void

    public init(
        proposal: GraphDiffProposal,
        onApprove: @escaping () -> Void,
        onReject: @escaping (String) -> Void
    ) {
        self.proposal = proposal
        self.onApprove = onApprove
        self.onReject = onReject
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "square.split.2x2.fill")
                    .foregroundColor(PS2Theme.cyanGlow)
                    .font(.system(size: 13))

                Text("ARCHITECTURAL PROPOSAL")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(PS2Theme.cyanGlow)

                Spacer()

                Text("REVISION \(proposal.baseGraphRevision)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(.white.opacity(0.6))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.4))
                    .cornerRadius(4)
            }

            // Justification
            Text(proposal.justification)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)

            Divider().background(PS2Theme.cardBorder)

            // Changes breakdown
            VStack(alignment: .leading, spacing: 6) {
                // Additions
                if !proposal.addedNodes.isEmpty {
                    Text("ADDED COMPONENTS (\(proposal.addedNodes.count)):")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.green)

                    ForEach(proposal.addedNodes) { node in
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 9))
                                .foregroundColor(Color.green)
                            Text(node.title)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.white)
                            Text("[\(node.tier == 0 ? "Tier 0 Subsystem" : "Tier 1 Mechanism")]")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(.white.opacity(0.5))
                            Spacer()
                            Text("\(node.boundaryPorts.count) ports")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(4)
                    }
                }

                // Removed Nodes
                if !proposal.removedNodeIds.isEmpty {
                    Text("REMOVED COMPONENTS (\(proposal.removedNodeIds.count)):")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.red)

                    ForEach(proposal.removedNodeIds, id: \.self) { id in
                        HStack(spacing: 6) {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 9))
                                .foregroundColor(Color.red)
                            Text(id)
                                .strikethrough()
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(Color.red.opacity(0.8))
                            Spacer()
                        }
                    }
                }

                // Added Edges count
                if !proposal.addedEdges.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 9))
                            .foregroundColor(PS2Theme.cyanGlow)
                        Text("Wiring: \(proposal.addedEdges.count) new connections")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(PS2Theme.cyanGlow)
                    }
                    .padding(.top, 2)
                }
            }

            // Action Buttons
            HStack(spacing: 10) {
                Button(action: { onReject("Rejected by user") }) {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark")
                        Text("REJECT")
                    }
                    .font(.system(size: 13))
                }
                .buttonStyle(PS2ButtonStyle(isProminent: false))

                Spacer()

                Button(action: onApprove) {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                        Text("APPROVE ALL")
                    }
                    .font(.system(size: 13))
                }
                .buttonStyle(PS2ButtonStyle(isProminent: true))
            }
            .padding(.top, 4)
        }
        .padding(14)
        .background(PS2Theme.glassBackground.opacity(0.92))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(PS2Theme.cyanGlow.opacity(0.7), lineWidth: 1)
        )
        .shadow(color: PS2Theme.cyanGlow.opacity(0.2), radius: 8)
    }
}
