import SwiftUI
import AgentCore

/// Directory tree navigator pane allowing users to browse and open project files with nested directory expansion.
public struct FileTreePaneView: View {
    @Bindable var viewModel: WorkspaceViewModel
    @Environment(\.zoomState) private var zoomState
    @State private var expandedPaths: Set<String> = []

    public init(viewModel: WorkspaceViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                    .foregroundColor(PS2Theme.cyanGlow)
                    .font(.system(size: zoomState.fontSize(13)))

                Text("DIRECTORY")
                    .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                    .foregroundColor(.white)

                Spacer()

                // Shift controls
                Button(action: { viewModel.layoutState.shiftPaneLeft(.fileTree) }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.6))

                Button(action: { viewModel.layoutState.shiftPaneRight(.fileTree) }) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.6))

                // Close button
                Button(action: { viewModel.layoutState.closePane(.fileTree) }) {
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

            // File hierarchy tree list
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if viewModel.fileEntries.isEmpty {
                        Text("No files found.")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.white.opacity(0.5))
                            .padding(14)
                    } else {
                        ForEach(viewModel.fileEntries, id: \.id) { entry in
                            FileTreeNodeView(
                                entry: entry,
                                depth: 0,
                                viewModel: viewModel,
                                expandedPaths: $expandedPaths
                            )
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }
        }
        .frame(minWidth: 200, maxWidth: .infinity)
        .background(PS2Theme.glassBackground.opacity(0.65))
    }
}

/// Recursive directory node rendering collapsible folders and interactive file rows.
struct FileTreeNodeView: View {
    let entry: FileEntry
    let depth: Int
    @Bindable var viewModel: WorkspaceViewModel
    @Binding var expandedPaths: Set<String>
    @Environment(\.zoomState) private var zoomState

    private var isExpanded: Bool {
        expandedPaths.contains(entry.relativePath)
    }

    private var isSelected: Bool {
        if let selected = viewModel.selectedFileURL {
            let rel = selected.path.replacingOccurrences(of: viewModel.workspaceURL.path + "/", with: "")
            return rel == entry.relativePath || selected.lastPathComponent == entry.name
        }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button(action: {
                if entry.isDirectory {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        if isExpanded {
                            expandedPaths.remove(entry.relativePath)
                        } else {
                            expandedPaths.insert(entry.relativePath)
                        }
                    }
                } else {
                    let fileURL = viewModel.workspaceURL.appendingPathComponent(entry.relativePath)
                    viewModel.selectFile(url: fileURL)
                }
            }) {
                HStack(spacing: 6) {
                    // Indentation spacing
                    if depth > 0 {
                        Spacer()
                            .frame(width: CGFloat(depth) * 14)
                    }

                    // Directory chevron toggle
                    if entry.isDirectory {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: max(8, 9 * zoomState.scale), weight: .bold))
                            .foregroundColor(isExpanded ? PS2Theme.cyanGlow : .white.opacity(0.6))
                            .frame(width: 12)
                    } else {
                        Spacer().frame(width: 12)
                    }

                    // File / Folder Language Icon
                    let iconInfo = PS2FileIconHelper.icon(for: entry.name, isDirectory: entry.isDirectory)
                    Image(systemName: isExpanded ? "folder.fill" : iconInfo.systemName)
                        .font(.system(size: zoomState.fontSize(12)))
                        .foregroundColor(isSelected ? .white : (isExpanded ? PS2Theme.cyanGlow : iconInfo.color))
                        .frame(width: max(16, round(16 * zoomState.scale)))

                    Text(entry.name)
                        .font(.system(size: zoomState.fontSize(12), design: .monospaced))
                        .foregroundColor(isSelected ? PS2Theme.cyanGlow : (entry.isDirectory ? .white : .white.opacity(0.85)))
                        .lineLimit(1)

                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(isSelected ? PS2Theme.royalBlue.opacity(0.35) : (entry.isDirectory && isExpanded ? Color.white.opacity(0.04) : Color.clear))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Nested child entries when expanded
            if entry.isDirectory && isExpanded {
                let children = viewModel.listSubdirectoryFiles(at: entry.relativePath)
                if children.isEmpty {
                    HStack {
                        Spacer().frame(width: CGFloat(depth + 1) * 14 + 18)
                        Text("(empty folder)")
                            .font(.system(size: zoomState.fontSize(10), design: .monospaced))
                            .foregroundColor(.white.opacity(0.35))
                    }
                    .padding(.vertical, 2)
                } else {
                    ForEach(children, id: \.id) { child in
                        FileTreeNodeView(
                            entry: child,
                            depth: depth + 1,
                            viewModel: viewModel,
                            expandedPaths: $expandedPaths
                        )
                    }
                }
            }
        }
    }
}
