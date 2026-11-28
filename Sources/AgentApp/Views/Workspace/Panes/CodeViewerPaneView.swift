import SwiftUI
import AgentCore

/// Code viewer pane rendering the currently inspected file with line numbers and agent edit highlights.
public struct CodeViewerPaneView: View {
    @Bindable var viewModel: WorkspaceViewModel
    @Environment(\.zoomState) private var zoomState

    public init(viewModel: WorkspaceViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                let iconInfo: (systemName: String, color: Color) = {
                    if let selectedFile = viewModel.selectedFileURL {
                        return PS2FileIconHelper.icon(for: selectedFile.lastPathComponent, isDirectory: false)
                    }
                    return ("curlybraces", PS2Theme.cyanGlow)
                }()

                Image(systemName: iconInfo.systemName)
                    .foregroundColor(iconInfo.color)
                    .font(.system(size: zoomState.fontSize(13)))

                Text(viewModel.selectedFileURL?.lastPathComponent ?? "NO FILE SELECTED")
                    .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                    .foregroundColor(.white)
                    .lineLimit(1)

                Spacer()

                if let proposal = viewModel.pendingProposal,
                   viewModel.selectedFileURL?.lastPathComponent == URL(fileURLWithPath: proposal.relativePath).lastPathComponent {
                    Text("PROPOSED CHANGE")
                        .font(.system(size: zoomState.fontSize(8), design: .monospaced).bold())
                        .foregroundColor(.black)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(PS2Theme.goldPlus)
                        .cornerRadius(3)
                }

                // Shift controls
                Button(action: { viewModel.layoutState.shiftPaneLeft(.codeViewer) }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.6))

                Button(action: { viewModel.layoutState.shiftPaneRight(.codeViewer) }) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.6))

                // Close button
                Button(action: { viewModel.layoutState.closePane(.codeViewer) }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .frame(height: max(34, round(38 * zoomState.scale)))
            .background(Color.black.opacity(0.35))

            Divider().background(PS2Theme.cardBorder)

            // Line-numbered file viewer
            if viewModel.selectedFileURL == nil {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 36))
                        .foregroundColor(.white.opacity(0.3))
                    Text("Select a file from the Directory to inspect code.")
                        .font(.system(size: zoomState.fontSize(12), design: .monospaced))
                        .foregroundColor(.white.opacity(0.5))
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let lines = viewModel.currentFileContent.components(separatedBy: "\n")
                let colWidth = max(38, round(38 * zoomState.scale))
                let spacing = max(10, round(12 * zoomState.scale))
                let codeFontSize = zoomState.fontSize(11)

                GeometryReader { scrollGeo in
                    ScrollView([.vertical, .horizontal], showsIndicators: true) {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                                let lineNum = index + 1
                                HStack(alignment: .top, spacing: spacing) {
                                    Text("\(lineNum)")
                                        .font(.system(size: codeFontSize, design: .monospaced))
                                        .foregroundColor(.white.opacity(0.35))
                                        .frame(width: colWidth, alignment: .trailing)

                                    Text(line.isEmpty ? " " : line)
                                        .font(.system(size: codeFontSize, design: .monospaced))
                                        .foregroundColor(.white.opacity(0.92))
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .padding(.vertical, 1)
                            }
                        }
                        .padding(12)
                        .frame(minWidth: scrollGeo.size.width, minHeight: scrollGeo.size.height, alignment: .topLeading)
                    }
                    .defaultScrollAnchor(.topLeading)
                }
                .background(Color.black.opacity(0.12))
            }
        }
        .frame(minWidth: 260, maxWidth: .infinity)
        .background(PS2Theme.glassBackground.opacity(0.65))
    }
}
