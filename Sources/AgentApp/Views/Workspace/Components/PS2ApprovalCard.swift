import SwiftUI
import AgentCore

/// Interactive approval card prompting the user to review and approve/reject an agent file modification.
public struct PS2ApprovalCard: View {
    public let proposal: DiffProposal
    public let onApprove: () -> Void
    public let onReject: () -> Void

    public init(
        proposal: DiffProposal,
        onApprove: @escaping () -> Void,
        onReject: @escaping () -> Void
    ) {
        self.proposal = proposal
        self.onApprove = onApprove
        self.onReject = onReject
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 18))
                    .foregroundColor(PS2Theme.goldPlus)
                    .shadow(color: PS2Theme.goldPlus.opacity(0.8), radius: 6)

                VStack(alignment: .leading, spacing: 2) {
                    Text("YOUR AGENT NEEDS APPROVAL FOR A CHANGE")
                        .font(.system(size: 12, design: .monospaced).weight(.bold))
                        .foregroundColor(.white)
                    Text(proposal.relativePath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(PS2Theme.cyanGlow)
                }

                Spacer()
            }

            Divider().background(PS2Theme.cardBorder)

            // Diff chunks preview
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(proposal.diffChunks) { chunk in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Line \(chunk.startLine):")
                                .font(.system(size: 10, design: .monospaced).bold())
                                .foregroundColor(.white.opacity(0.6))

                            // Removed lines
                            ForEach(Array(chunk.originalLines.enumerated()), id: \.offset) { _, line in
                                HStack(spacing: 8) {
                                    Text("-")
                                        .foregroundColor(Color.red)
                                        .font(.system(size: 11, design: .monospaced).bold())
                                    Text(line.isEmpty ? " " : line)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(Color.red.opacity(0.9))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.red.opacity(0.18))
                                .cornerRadius(3)
                            }

                            // Added lines
                            ForEach(Array(chunk.proposedLines.enumerated()), id: \.offset) { _, line in
                                HStack(spacing: 8) {
                                    Text("+")
                                        .foregroundColor(PS2Theme.emerald)
                                        .font(.system(size: 11, design: .monospaced).bold())
                                    Text(line.isEmpty ? " " : line)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(PS2Theme.emerald.opacity(0.95))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(PS2Theme.emerald.opacity(0.18))
                                .cornerRadius(3)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(maxHeight: 220)

            Divider().background(PS2Theme.cardBorder)

            // Approval Actions
            HStack(spacing: 12) {
                Button(action: onApprove) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("APPROVE CHANGE")
                    }
                }
                .buttonStyle(PS2ButtonStyle(isProminent: true))

                Button(action: onReject) {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark.circle")
                        Text("REJECT")
                    }
                }
                .buttonStyle(PS2ButtonStyle(isProminent: false))

                Spacer()
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(red: 0x0E / 255.0, green: 0x0A / 255.0, blue: 0x22 / 255.0).opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(
                    LinearGradient(
                        colors: [PS2Theme.goldPlus.opacity(0.8), PS2Theme.cyanGlow],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.5
                )
                .shadow(color: PS2Theme.goldPlus.opacity(0.4), radius: 8)
        )
    }
}
