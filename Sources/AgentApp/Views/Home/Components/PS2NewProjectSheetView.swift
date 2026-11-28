import SwiftUI
import AppKit
import AgentCore

public struct PS2NewProjectSheetView: View {
    @Bindable var viewModel: HomeDeckViewModel
    @Environment(\.zoomState) private var zoomState

    private static var defaultBaseDirectory: URL {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let coding = home.appendingPathComponent("Coding")
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: coding.path, isDirectory: &isDir), isDir.boolValue {
            return coding
        }
        return home.appendingPathComponent("Documents")
    }

    @State private var projectName: String = ""
    @State private var projectDescription: String = ""
    @State private var destinationDirectoryURL: URL = {
        let base = defaultBaseDirectory
        return base.appendingPathComponent("new-project")
    }()
    @State private var hasCustomDestination: Bool = false

    @State private var validationResult: WorkspaceFileSystem.DestinationCleanlinessResult = .clean(isNewFolder: true)
    @State private var errorMessage: String? = nil

    @FocusState private var isNameFocused: Bool

    public init(viewModel: HomeDeckViewModel) {
        self.viewModel = viewModel
    }

    private var isFormValid: Bool {
        let trimmed = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        switch validationResult {
        case .clean: return true
        default: return false
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: zoomState.fontSize(20)))
                    .foregroundColor(PS2Theme.cyanGlow)
                    .shadow(color: PS2Theme.cyanGlow.opacity(0.8), radius: 6)

                VStack(alignment: .leading, spacing: 3) {
                    Text("CREATE NEW PROJECT")
                        .font(.system(size: zoomState.fontSize(15), design: .monospaced).bold())
                        .foregroundColor(.white)
                    Text("Configure project metadata and initialize local repository")
                        .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                        .foregroundColor(.white.opacity(0.65))
                }

                Spacer()
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)
            .padding(.bottom, 14)

            // Form Fields
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 20) {
                    // Project Name
                    VStack(alignment: .leading, spacing: 6) {
                        Text("PROJECT NAME")
                            .font(.system(size: zoomState.fontSize(14), design: .monospaced).bold())
                            .foregroundColor(PS2Theme.cyanGlow)

                        TextField("e.g. quantum-compiler", text: $projectName)
                            .textFieldStyle(.plain)
                            .font(.system(size: zoomState.fontSize(13), design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color(red: 0x06 / 255.0, green: 0x04 / 255.0, blue: 0x12 / 255.0).opacity(0.65))
                            .cornerRadius(6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(isNameFocused ? PS2Theme.cyanGlow : PS2Theme.cardBorder, lineWidth: 1.2)
                            )
                            .focused($isNameFocused)
                            .onChange(of: projectName) { _, newName in
                                if !hasCustomDestination {
                                    let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                                    destinationDirectoryURL = Self.defaultBaseDirectory.appendingPathComponent(trimmed.isEmpty ? "new-project" : trimmed)
                                }
                                revalidateDestination()
                            }
                    }

                    // Project Description
                    VStack(alignment: .leading, spacing: 6) {
                        Text("DESCRIPTION")
                            .font(.system(size: zoomState.fontSize(14), design: .monospaced).bold())
                            .foregroundColor(PS2Theme.cyanGlow)

                        ZStack(alignment: .topLeading) {
                            if projectDescription.isEmpty {
                                Text("Describe the goals, architecture, and technology stack for this project...")
                                    .font(.system(size: zoomState.fontSize(12), design: .monospaced))
                                    .foregroundColor(.white.opacity(0.3))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                            }

                            TextEditor(text: $projectDescription)
                                .font(.system(size: zoomState.fontSize(12), design: .monospaced))
                                .foregroundColor(.white)
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .frame(minHeight: 110, maxHeight: 150)
                        }
                        .background(Color(red: 0x06 / 255.0, green: 0x04 / 255.0, blue: 0x12 / 255.0).opacity(0.65))
                        .cornerRadius(6)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(PS2Theme.cardBorder, lineWidth: 1)
                        )
                    }

                    // Destination Directory
                    VStack(alignment: .leading, spacing: 6) {
                        Text("DESTINATION DIRECTORY")
                            .font(.system(size: zoomState.fontSize(14), design: .monospaced).bold())
                            .foregroundColor(PS2Theme.cyanGlow)

                        HStack(spacing: 8) {
                            Text(destinationDirectoryURL.path)
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                                .foregroundColor(.white.opacity(0.85))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(Color(red: 0x06 / 255.0, green: 0x04 / 255.0, blue: 0x12 / 255.0).opacity(0.65))
                                .cornerRadius(6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(PS2Theme.cardBorder, lineWidth: 1)
                                    )

                            Button(action: selectDestinationDirectory) {
                                HStack(spacing: 4) {
                                    Image(systemName: "folder")
                                    Text("BROWSE...")
                                }
                                .font(.system(size: zoomState.fontSize(13)))
                            }
                            .buttonStyle(PS2ButtonStyle(isProminent: false))
                        }

                        // Inline cleanliness status text
                        HStack(spacing: 6) {
                            Image(systemName: validationIconName)
                                .font(.system(size: zoomState.fontSize(11), weight: .semibold))
                            Text(validationDescription)
                                .font(.system(size: zoomState.fontSize(12), design: .monospaced))
                        }
                        .foregroundColor(validationColor)
                        .padding(.top, 2)
                    }

                    if let err = errorMessage {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(Color.red)
                            Text(err)
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                                .foregroundColor(Color.red)
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 8)
            }

            // Footer Actions
            HStack(spacing: 14) {
                Button("CANCEL") {
                    viewModel.isCreateProjectSheetPresented = false
                }
                .buttonStyle(PS2ButtonStyle(isProminent: false))

                Spacer()

                Button(action: createProject) {
                    Text("CREATE PROJECT")
                }
                .buttonStyle(PS2ButtonStyle(isProminent: true))
                .disabled(!isFormValid)
            }
            .padding(.horizontal, 28)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            Color(red: 0x0A / 255.0, green: 0x08 / 255.0, blue: 0x18 / 255.0).opacity(0.75)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white, lineWidth: 1.5)
                .shadow(color: Color.white.opacity(0.85), radius: 6)
                .shadow(color: Color.white.opacity(0.4), radius: 14)
        )
        .cornerRadius(12)
        .onAppear {
            isNameFocused = true
            revalidateDestination()
        }
    }

    // MARK: - Validation Helpers

    private var validationIconName: String {
        switch validationResult {
        case .clean(let isNew):
            return isNew ? "plus.rectangle.fill" : "checkmark.circle.fill"
        case .nonEmpty:
            return "exclamationmark.circle.fill"
        case .permissionDenied, .invalidPath:
            return "xmark.octagon.fill"
        }
    }

    private var validationColor: Color {
        switch validationResult {
        case .clean:
            return PS2Theme.emerald
        case .nonEmpty:
            return Color.red
        case .permissionDenied, .invalidPath:
            return Color.red.opacity(0.9)
        }
    }

    private var validationDescription: String {
        switch validationResult {
        case .clean:
            return "Folder empty, project ready to be made."
        case .nonEmpty(let count, let items):
            let sample = items.joined(separator: ", ")
            return "Directory contains \(count) non-hidden file(s) [\(sample)]."
        case .permissionDenied(let reason):
            return reason
        case .invalidPath(let reason):
            return reason
        }
    }

    private func revalidateDestination() {
        validationResult = WorkspaceFileSystem.validateDestination(
            destinationURL: destinationDirectoryURL
        )
    }

    private func selectDestinationDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose Destination Folder"
        panel.directoryURL = destinationDirectoryURL.deletingLastPathComponent()

        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window) { response in
                if response == .OK, let selected = panel.url {
                    hasCustomDestination = true
                    destinationDirectoryURL = selected
                    revalidateDestination()
                }
            }
        } else {
            if panel.runModal() == .OK, let selected = panel.url {
                hasCustomDestination = true
                destinationDirectoryURL = selected
                revalidateDestination()
            }
        }
    }

    private func createProject() {
        let name = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        do {
            _ = try viewModel.createNewProject(
                name: name,
                description: projectDescription,
                destinationURL: destinationDirectoryURL
            )
            viewModel.isCreateProjectSheetPresented = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
