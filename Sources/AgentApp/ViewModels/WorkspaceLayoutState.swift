import SwiftUI

/// Types of modular panes available in the interactive agent workspace.
public enum WorkspacePaneType: String, CaseIterable, Identifiable, Codable {
    case fileTree = "Directory"
    case codeViewer = "Code Viewer"
    case chatStream = "Agent Chat"
    case editorSpace = "Editor Space"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .fileTree: return "folder.fill"
        case .codeViewer: return "curlybraces"
        case .chatStream: return "bubble.left.and.bubble.right.fill"
        case .editorSpace: return "square.split.2x2.fill"
        }
    }
}

/// Manages layout arrangement, pane visibility, and terminal drawer state.
@Observable
@MainActor
public final class WorkspaceLayoutState {
    public var visiblePanes: [WorkspacePaneType] = [.fileTree, .codeViewer, .chatStream]
    public var isTerminalOpen: Bool = false
    public var terminalHeight: CGFloat = 200

    public init() {}

    public func isPaneVisible(_ pane: WorkspacePaneType) -> Bool {
        visiblePanes.contains(pane)
    }

    public func closePane(_ pane: WorkspacePaneType) {
        visiblePanes.removeAll { $0 == pane }
    }

    public func togglePane(_ pane: WorkspacePaneType) {
        if isPaneVisible(pane) {
            closePane(pane)
        } else {
            // Restore in natural canonical order if possible, or append
            let canonical = WorkspacePaneType.allCases
            var newPanes = visiblePanes
            newPanes.append(pane)
            newPanes.sort { (canonical.firstIndex(of: $0) ?? 0) < (canonical.firstIndex(of: $1) ?? 0) }
            visiblePanes = newPanes
        }
    }

    public func movePane(from source: IndexSet, to destination: Int) {
        visiblePanes.move(fromOffsets: source, toOffset: destination)
    }

    public func shiftPaneLeft(_ pane: WorkspacePaneType) {
        guard let idx = visiblePanes.firstIndex(of: pane), idx > 0 else { return }
        visiblePanes.swapAt(idx, idx - 1)
    }

    public func shiftPaneRight(_ pane: WorkspacePaneType) {
        guard let idx = visiblePanes.firstIndex(of: pane), idx < visiblePanes.count - 1 else { return }
        visiblePanes.swapAt(idx, idx + 1)
    }

    public func resetToDefault() {
        visiblePanes = [.fileTree, .codeViewer, .chatStream]
        isTerminalOpen = false
        terminalHeight = 200
    }
}
