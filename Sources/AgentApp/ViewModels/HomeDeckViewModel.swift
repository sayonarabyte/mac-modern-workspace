import SwiftUI
import Foundation
import AgentCore

public enum AppTab: String, CaseIterable, Identifiable {
    case home = "Home Deck"
    case workspace = "Workspace"
    case workshop = "Skill Workshop"
    case settings = "Settings"

    public var id: String { rawValue }
}

public enum HomeDeckProjectMode: String, CaseIterable, Identifiable {
    case projects = "Projects"
    case files = "Files"

    public var id: String { rawValue }
}

@Observable
@MainActor
public final class HomeDeckViewModel {
    public var knownWorkspaces: [URL] = []
    public var selectedWorkspace: URL?
    public var activeTab: AppTab = .home
    public var projectDeckMode: HomeDeckProjectMode = .projects
    public var selectedFileToOpen: URL?
    public var isCreateProjectSheetPresented: Bool = false
    public var pendingOnboardingPayload: (projectName: String, projectDescription: String)?
    public var searchQuery: String = "" {
        didSet {
            let matches = filteredWorkspaces
            if let selected = selectedWorkspace, !matches.contains(selected) {
                selectedWorkspace = matches.first
            } else if selectedWorkspace == nil {
                selectedWorkspace = matches.first
            }
        }
    }

    public var filteredWorkspaces: [URL] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return knownWorkspaces }
        return knownWorkspaces.filter { url in
            url.lastPathComponent.localizedCaseInsensitiveContains(trimmed) ||
            url.path.localizedCaseInsensitiveContains(trimmed)
        }
    }

    /// Files inside the currently selected workspace directory
    public var selectedWorkspaceFiles: [FileEntry] {
        guard let url = selectedWorkspace else { return [] }
        let fs = WorkspaceFileSystem(projectRootURL: url)
        return (try? fs.listFiles(at: "")) ?? []
    }

    /// Files filtered by current search query
    public var filteredFiles: [FileEntry] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let files = selectedWorkspaceFiles
        guard !trimmed.isEmpty else { return files }
        return files.filter { file in
            file.name.localizedCaseInsensitiveContains(trimmed) ||
            file.relativePath.localizedCaseInsensitiveContains(trimmed)
        }
    }

    public init() {
        loadDefaultWorkspace()
    }

    public func addWorkspace(url: URL) {
        if !knownWorkspaces.contains(url) {
            knownWorkspaces.append(url)
        }
        selectedWorkspace = url
    }

    public func selectWorkspace(url: URL, fileURL: URL? = nil) {
        selectedWorkspace = url
        selectedFileToOpen = fileURL
        activeTab = .workspace
    }

    public func createNewProject(name: String, description: String, destinationURL: URL) throws -> URL {
        let targetURL = try WorkspaceFileSystem.initializeProject(
            destinationURL: destinationURL,
            projectName: name,
            projectDescription: description
        )
        addWorkspace(url: targetURL)
        AppSettingsStore.shared.addBookmarkedWorkspace(targetURL.path)
        pendingOnboardingPayload = (name, description)
        selectWorkspace(url: targetURL)
        return targetURL
    }

    public func createNewProject(name: String, description: String, destinationParent: URL) throws -> URL {
        let targetURL = destinationParent.appendingPathComponent(name)
        return try createNewProject(name: name, description: description, destinationURL: targetURL)
    }

    public func openFolderDialog() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Select Workspace"

        if panel.runModal() == .OK, let url = panel.url {
            addWorkspace(url: url)
            AppSettingsStore.shared.addBookmarkedWorkspace(url.path)
        }
    }

    private func loadDefaultWorkspace() {
        // First load user bookmarked workspaces
        let bookmarked = AppSettingsStore.shared.load().bookmarkedWorkspacePaths
        for path in bookmarked {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                let url = URL(fileURLWithPath: path)
                if !knownWorkspaces.contains(url) {
                    knownWorkspaces.append(url)
                }
            }
        }

        let candidates = [
            "/Users/thomas/.gemini/antigravity/scratch/macos-agent-workspace",
            "/Users/thomas/Coding",
            "/Users/thomas/.gemini/antigravity/scratch/distributed-llm-eval",
            "/Users/thomas/.gemini/antigravity/scratch/flight_price_prediction",
            "/Users/thomas/.gemini/antigravity/scratch/cses-autograder"
        ]

        for path in candidates {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                let url = URL(fileURLWithPath: path)
                if !knownWorkspaces.contains(url) {
                    knownWorkspaces.append(url)
                }
            }
        }

        if selectedWorkspace == nil {
            selectedWorkspace = knownWorkspaces.first
        }
    }
}
