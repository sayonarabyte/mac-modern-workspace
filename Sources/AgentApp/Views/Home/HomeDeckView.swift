import SwiftUI
import AgentCore

public enum XMBItem: Int, CaseIterable, Identifiable {
    case activeWorkspace = 0
    case addWorkspace = 1
    case skillWorkshop = 2
    case systemBackups = 3
    case settings = 4

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .activeWorkspace: return "Selected Project"
        case .addWorkspace: return "New Project"
        case .skillWorkshop: return "Skill Workshop"
        case .systemBackups: return "System Backups"
        case .settings: return "Settings"
        }
    }

    public var iconName: String {
        switch self {
        case .activeWorkspace: return "display"
        case .addWorkspace: return "folder.badge.plus"
        case .skillWorkshop: return "square.grid.3x3.fill"
        case .systemBackups: return "opticaldisc.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

public struct HomeDeckView: View {
    @Bindable var viewModel: HomeDeckViewModel
    @Environment(\.zoomState) private var zoomState
    @State private var selectedIndex: Int = 0
    @State private var keyMonitor: Any?
    @FocusState private var isSearchFocused: Bool

    public init(viewModel: HomeDeckViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        GeometryReader { windowGeometry in
            let w = windowGeometry.size.width
            let h = windowGeometry.size.height

            // Responsive scale factor relative to 1100x700 reference baseline multiplied by user zoom
            let scale: CGFloat = min(max(min(w / 1100.0, h / 700.0), 0.72), 1.55) * zoomState.scale

            let itemSize: CGFloat = round(140 * scale)
            let itemSpacing: CGFloat = round(54 * scale)
            let iconSize: CGFloat = round(54 * scale)
            let cornerRadius: CGFloat = round(14 * scale)
            let titleSize: CGFloat = round(26 * scale)
            let subMenuWidth: CGFloat = round(480 * scale)
            let subMenuHeight: CGFloat = round(168 * scale)
            let cardHeight: CGFloat = round(50 * scale)

            ZStack {
                // Cosmic smoky nebula background
                PS2CosmicBackgroundView()

                VStack(spacing: 0) {
                    Spacer(minLength: round(20 * scale))

                    // Clean Horizontal XMB Ribbon (Pure Icon Boxes, Scaled and Centered)
                    GeometryReader { ribbonGeometry in
                        let centerX = ribbonGeometry.size.width / 2

                        HStack(spacing: itemSpacing) {
                            ForEach(XMBItem.allCases) { item in
                                let isSelected = item.rawValue == selectedIndex

                                Button(action: {
                                    withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                        selectedIndex = item.rawValue
                                    }
                                }) {
                                    VStack(spacing: round(8 * scale)) {
                                        // Clean Icon Box (No text inside, single view for stroke to prevent ghosting)
                                        ZStack {
                                            RoundedRectangle(cornerRadius: cornerRadius)
                                                .fill(Color(red: 0x0A / 255.0, green: 0x08 / 255.0, blue: 0x18 / 255.0).opacity(0.85))
                                                .frame(width: itemSize, height: itemSize)

                                            RoundedRectangle(cornerRadius: cornerRadius)
                                                .strokeBorder(
                                                    isSelected ? Color.white : PS2Theme.cardBorder,
                                                    lineWidth: isSelected ? max(2, 2.5 * scale) : 1
                                                )
                                                .frame(width: itemSize, height: itemSize)
                                                .shadow(color: isSelected ? PS2Theme.cyanGlow.opacity(0.8) : Color.clear, radius: 10 * scale)

                                            Image(systemName: item.iconName)
                                                .font(.system(size: iconSize, weight: .light))
                                                .foregroundColor(isSelected ? PS2Theme.cyanGlow : .white.opacity(0.55))
                                                .shadow(color: isSelected ? PS2Theme.cyanGlow.opacity(0.7) : Color.clear, radius: 8 * scale)
                                        }
                                        .frame(width: itemSize, height: itemSize)

                                        // Downward indicator arrow
                                        Image(systemName: "arrowtriangle.down.fill")
                                            .font(.system(size: max(10, 13 * scale)))
                                            .foregroundColor(.white)
                                            .shadow(color: PS2Theme.cyanGlow, radius: 4 * scale)
                                            .opacity(isSelected ? 1.0 : 0.0)
                                            .frame(height: max(10, 14 * scale))
                                    }
                                    .frame(width: itemSize)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .offset(x: centerX - (CGFloat(selectedIndex) * (itemSize + itemSpacing)) - itemSize / 2)
                        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: selectedIndex)
                    }
                    .frame(height: itemSize + round(28 * scale))

                    // Single centered title for the currently active item (No descriptions)
                    let currentItem = XMBItem(rawValue: selectedIndex) ?? .activeWorkspace
                    Text(displayTitle(for: currentItem))
                        .font(.system(size: titleSize, design: .rounded).weight(.bold))
                        .foregroundColor(.white)
                        .shadow(color: Color.black.opacity(0.6), radius: 4 * scale)
                        .padding(.top, round(4 * scale))

                    Spacer(minLength: round(12 * scale))

                    // Sub-menu: 3 stacked projects or glowing description
                    if selectedIndex == 0 {
                        VStack(spacing: round(8 * scale)) {
                            // Sub-menu header with Mode Toggle & Action Button
                            HStack(spacing: round(8 * scale)) {
                                HStack(spacing: round(4 * scale)) {
                                    Button(action: {
                                        withAnimation(.easeInOut(duration: 0.15)) {
                                            viewModel.projectDeckMode = .projects
                                        }
                                    }) {
                                        HStack(spacing: 4) {
                                            Image(systemName: "internaldrive.fill")
                                                .font(.system(size: max(8, 10 * scale)))
                                            Text("PROJECTS (\(viewModel.knownWorkspaces.count))")
                                                .font(.system(size: max(8, 10 * scale)))
                                        }
                                        .padding(.horizontal, round(8 * scale))
                                        .padding(.vertical, round(4 * scale))
                                        .background(
                                            RoundedRectangle(cornerRadius: 4)
                                                .fill(viewModel.projectDeckMode == .projects ? PS2Theme.royalBlue.opacity(0.55) : Color.white.opacity(0.06))
                                        )
                                        .foregroundColor(viewModel.projectDeckMode == .projects ? PS2Theme.cyanGlow : .white.opacity(0.6))
                                    }
                                    .buttonStyle(.plain)

                                    Button(action: {
                                        withAnimation(.easeInOut(duration: 0.15)) {
                                            viewModel.projectDeckMode = .files
                                        }
                                    }) {
                                        HStack(spacing: 4) {
                                            Image(systemName: "folder.fill")
                                                .font(.system(size: max(8, 10 * scale)))
                                            Text("FILES IN DIR (\(viewModel.selectedWorkspaceFiles.count))")
                                                .font(.system(size: max(8, 10 * scale)))
                                        }
                                        .padding(.horizontal, round(8 * scale))
                                        .padding(.vertical, round(4 * scale))
                                        .background(
                                            RoundedRectangle(cornerRadius: 4)
                                                .fill(viewModel.projectDeckMode == .files ? PS2Theme.royalBlue.opacity(0.55) : Color.white.opacity(0.06))
                                        )
                                        .foregroundColor(viewModel.projectDeckMode == .files ? PS2Theme.cyanGlow : .white.opacity(0.6))
                                    }
                                    .buttonStyle(.plain)
                                }

                                Spacer()

                                if viewModel.projectDeckMode == .projects {
                                    Button("+ Add Folder") {
                                        viewModel.openFolderDialog()
                                    }
                                    .buttonStyle(PS2ButtonStyle(isProminent: false))
                                } else {
                                    Button(action: {
                                        if let selected = viewModel.selectedWorkspace {
                                            viewModel.selectWorkspace(url: selected)
                                        }
                                    }) {
                                        HStack(spacing: 4) {
                                            Text("OPEN WORKSPACE")
                                                .font(.system(size: max(8, 10 * scale)))
                                            Image(systemName: "arrow.right")
                                                .font(.system(size: max(8, 9 * scale), weight: .bold))
                                        }
                                    }
                                    .buttonStyle(PS2ButtonStyle(isProminent: true))
                                }
                            }
                            .frame(width: subMenuWidth)

                            // Search Bar with Tab support
                            HStack(spacing: round(8 * scale)) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: max(10, 12 * scale)))
                                    .foregroundColor(isSearchFocused ? PS2Theme.cyanGlow : .white.opacity(0.45))

                                TextField(
                                    viewModel.projectDeckMode == .projects ? "Search projects (Tab to exit)..." : "Search files in directory (Tab to exit)...",
                                    text: $viewModel.searchQuery
                                )
                                .textFieldStyle(.plain)
                                .font(.system(size: max(10, 12 * scale), design: .monospaced))
                                .foregroundColor(.white)
                                .focused($isSearchFocused)
                                .tint(PS2Theme.cyanGlow)

                                if !viewModel.searchQuery.isEmpty {
                                    Button(action: {
                                        viewModel.searchQuery = ""
                                    }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: max(10, 12 * scale)))
                                            .foregroundColor(.white.opacity(0.6))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, round(12 * scale))
                            .frame(width: subMenuWidth, height: round(32 * scale))
                            .background(
                                RoundedRectangle(cornerRadius: round(6 * scale))
                                    .fill(Color(red: 0x0A / 255.0, green: 0x08 / 255.0, blue: 0x18 / 255.0).opacity(0.85))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: round(6 * scale))
                                    .stroke(isSearchFocused ? PS2Theme.cyanGlow : PS2Theme.cardBorder, lineWidth: 1)
                            )

                            // Content: Projects List or Files in Directory List
                            if viewModel.projectDeckMode == .projects {
                                if viewModel.filteredWorkspaces.isEmpty {
                                    VStack(spacing: round(8 * scale)) {
                                        Spacer()
                                        Image(systemName: "folder.badge.questionmark")
                                            .font(.system(size: max(20, 24 * scale)))
                                            .foregroundColor(PS2Theme.cyanGlow.opacity(0.5))
                                        Text("NO MATCHING PROJECTS")
                                            .font(.system(size: max(9, 11 * scale), design: .monospaced).bold())
                                            .foregroundColor(.white.opacity(0.75))
                                        Text("Try a different search term or add a folder.")
                                            .font(.system(size: max(8, 9 * scale), design: .monospaced))
                                            .foregroundColor(.white.opacity(0.45))
                                        Spacer()
                                    }
                                    .frame(width: subMenuWidth, height: subMenuHeight)
                                } else {
                                    ScrollViewReader { proxy in
                                        ScrollView(.vertical, showsIndicators: true) {
                                            LazyVStack(spacing: round(8 * scale)) {
                                                ForEach(viewModel.filteredWorkspaces, id: \.self) { url in
                                                    let isProjectSelected = viewModel.selectedWorkspace == url
                                                    Button(action: {
                                                        viewModel.selectedWorkspace = url
                                                    }) {
                                                        HStack(spacing: round(14 * scale)) {
                                                            Image(systemName: "internaldrive.fill")
                                                                .font(.system(size: max(14, 18 * scale)))
                                                                .foregroundColor(isProjectSelected ? PS2Theme.cyanGlow : .gray)

                                                            VStack(alignment: .leading, spacing: 2) {
                                                                Text(url.lastPathComponent)
                                                                    .font(.system(size: max(11, 13 * scale), design: .monospaced).bold())
                                                                    .foregroundColor(.white)
                                                                Text(url.path)
                                                                    .font(.system(size: max(8, 9 * scale), design: .monospaced))
                                                                    .foregroundColor(.white.opacity(0.55))
                                                                    .lineLimit(1)
                                                            }

                                                            Spacer()

                                                            if isProjectSelected {
                                                                Text("ACTIVE")
                                                                    .font(.system(size: max(8, 9 * scale), design: .monospaced).bold())
                                                                    .foregroundColor(PS2Theme.cyanGlow)
                                                                    .padding(.horizontal, 6)
                                                                    .padding(.vertical, 2)
                                                                    .background(PS2Theme.royalBlue.opacity(0.35))
                                                                    .cornerRadius(3)
                                                            }
                                                        }
                                                        .padding(.horizontal, round(16 * scale))
                                                        .frame(height: cardHeight)
                                                        .background(
                                                            RoundedRectangle(cornerRadius: round(8 * scale))
                                                                .fill(isProjectSelected ? Color(red: 0x16 / 255.0, green: 0x10 / 255.0, blue: 0x30 / 255.0) : Color.black.opacity(0.5))
                                                        )
                                                        .overlay(
                                                            RoundedRectangle(cornerRadius: round(8 * scale))
                                                                .stroke(isProjectSelected ? PS2Theme.cyanGlow : PS2Theme.cardBorder, lineWidth: 1)
                                                        )
                                                    }
                                                    .buttonStyle(.plain)
                                                    .id(url)
                                                }
                                            }
                                            .padding(.vertical, 2)
                                        }
                                        .frame(width: subMenuWidth, height: subMenuHeight)
                                        .onChange(of: viewModel.selectedWorkspace) { _, newURL in
                                            if let newURL = newURL {
                                                withAnimation {
                                                    proxy.scrollTo(newURL, anchor: .center)
                                                }
                                            }
                                        }
                                    }
                                }
                            } else {
                                // Files in directory mode
                                if viewModel.filteredFiles.isEmpty {
                                    VStack(spacing: round(8 * scale)) {
                                        Spacer()
                                        Image(systemName: "doc.badge.gearshape")
                                            .font(.system(size: max(20, 24 * scale)))
                                            .foregroundColor(PS2Theme.cyanGlow.opacity(0.5))
                                        Text("NO FILES MATCH QUERY")
                                            .font(.system(size: max(9, 11 * scale), design: .monospaced).bold())
                                            .foregroundColor(.white.opacity(0.75))
                                        Text(viewModel.selectedWorkspaceFiles.isEmpty ? "The selected workspace directory contains no files." : "Try a different search query.")
                                            .font(.system(size: max(8, 9 * scale), design: .monospaced))
                                            .foregroundColor(.white.opacity(0.45))
                                        Spacer()
                                    }
                                    .frame(width: subMenuWidth, height: subMenuHeight)
                                } else {
                                    ScrollView(.vertical, showsIndicators: true) {
                                        LazyVStack(spacing: round(6 * scale)) {
                                            ForEach(viewModel.filteredFiles, id: \.id) { file in
                                                let iconInfo = PS2FileIconHelper.icon(for: file.name, isDirectory: file.isDirectory)
                                                Button(action: {
                                                    if let ws = viewModel.selectedWorkspace {
                                                        let fileURL = ws.appendingPathComponent(file.relativePath)
                                                        viewModel.selectWorkspace(url: ws, fileURL: fileURL)
                                                    }
                                                }) {
                                                    HStack(spacing: round(12 * scale)) {
                                                        Image(systemName: iconInfo.systemName)
                                                            .font(.system(size: max(13, 16 * scale)))
                                                            .foregroundColor(iconInfo.color)
                                                            .frame(width: max(16, 20 * scale))

                                                        VStack(alignment: .leading, spacing: 2) {
                                                            Text(file.name)
                                                                .font(.system(size: max(11, 12.5 * scale), design: .monospaced).bold())
                                                                .foregroundColor(.white)
                                                            Text(file.isDirectory ? "Directory" : "\(file.size) bytes")
                                                                .font(.system(size: max(8, 9 * scale), design: .monospaced))
                                                                .foregroundColor(.white.opacity(0.5))
                                                        }

                                                        Spacer()

                                                        Text(file.isDirectory ? "BROWSE" : "OPEN")
                                                            .font(.system(size: max(8, 9 * scale), design: .monospaced).bold())
                                                            .foregroundColor(PS2Theme.cyanGlow)
                                                            .padding(.horizontal, 6)
                                                            .padding(.vertical, 2)
                                                            .background(PS2Theme.royalBlue.opacity(0.35))
                                                            .cornerRadius(3)
                                                    }
                                                    .padding(.horizontal, round(14 * scale))
                                                    .frame(height: cardHeight)
                                                    .background(
                                                        RoundedRectangle(cornerRadius: round(8 * scale))
                                                            .fill(Color.black.opacity(0.5))
                                                    )
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: round(8 * scale))
                                                            .stroke(PS2Theme.cardBorder, lineWidth: 1)
                                                    )
                                                }
                                                .buttonStyle(.plain)
                                                .id(file.id)
                                            }
                                        }
                                        .padding(.vertical, 2)
                                    }
                                    .frame(width: subMenuWidth, height: subMenuHeight)
                                }
                            }
                        }
                        .padding(.bottom, round(18 * scale))
                    } else {
                        // Short descriptive sentence in semi-transparent white text with white glow
                        VStack {
                            Spacer()
                            Text(descriptiveSentence(for: currentItem))
                                .font(.system(size: max(12, 15 * scale), weight: .medium, design: .rounded))
                                .foregroundColor(Color.white.opacity(0.82))
                                .shadow(color: Color.white.opacity(0.65), radius: 8 * scale, x: 0, y: 0)
                                .shadow(color: Color.white.opacity(0.3), radius: 18 * scale, x: 0, y: 0)
                                .multilineTextAlignment(.center)
                                .lineSpacing(5 * scale)
                                .frame(maxWidth: subMenuWidth)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    triggerCurrentItem(currentItem)
                                }
                            Spacer()
                        }
                        .frame(width: subMenuWidth, height: subMenuHeight)
                        .padding(.bottom, round(18 * scale))
                    }
                }

                // In-Window Modal Creation Overlay with true background semi-transparency
                if viewModel.isCreateProjectSheetPresented {
                    Color.black.opacity(0.35)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                viewModel.isCreateProjectSheetPresented = false
                            }
                        }

                    let cardWidth = round(w * (2.0 / 3.0))
                    let cardHeight = round(h * (2.0 / 3.0))

                    PS2NewProjectSheetView(viewModel: viewModel)
                        .frame(width: cardWidth, height: cardHeight)
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: viewModel.isCreateProjectSheetPresented)
        }
        .onAppear {
            setupKeyboardMonitor()
        }
        .onDisappear {
            removeKeyboardMonitor()
        }
    }

    // MARK: - Helper Methods

    private func displayTitle(for item: XMBItem) -> String {
        switch item {
        case .activeWorkspace:
            return viewModel.selectedWorkspace?.lastPathComponent ?? "Selected Project"
        default:
            return item.title
        }
    }

    private func descriptiveSentence(for item: XMBItem) -> String {
        switch item {
        case .activeWorkspace:
            return "Browse local project directories and launch an autonomous coding agent session."
        case .skillWorkshop:
            return "Customize and inspect declarative agent skill manifests to extend autonomous tool workflows."
        case .addWorkspace:
            return "Mount and bookmark any local project folder to run coding agents directly on your codebase."
        case .systemBackups:
            return "Browse and restore timestamped snapshots created before agent file modifications."
        case .settings:
            return "Configure custom themes, wallpaper, and local or remote LLM inference endpoints."
        }
    }

    private func triggerCurrentItem(_ item: XMBItem) {
        switch item {
        case .activeWorkspace:
            if let selected = viewModel.selectedWorkspace {
                if viewModel.projectDeckMode == .files, let firstFile = viewModel.filteredFiles.first, !firstFile.isDirectory {
                    let fileURL = selected.appendingPathComponent(firstFile.relativePath)
                    viewModel.selectWorkspace(url: selected, fileURL: fileURL)
                } else {
                    viewModel.selectWorkspace(url: selected)
                }
            } else {
                viewModel.openFolderDialog()
            }
        case .skillWorkshop:
            viewModel.activeTab = .workshop
        case .addWorkspace:
            viewModel.isCreateProjectSheetPresented = true
        case .systemBackups:
            viewModel.activeTab = .workspace
        case .settings:
            viewModel.activeTab = .settings
        }
    }

    // MARK: - Keyboard Monitoring (Arrow Keys, Tab, ESC, Enter)

    private func setupKeyboardMonitor() {
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard viewModel.activeTab == .home else { return event }

                if viewModel.isCreateProjectSheetPresented {
                    if event.keyCode == 53 { // ESC key
                        withAnimation(.easeInOut(duration: 0.2)) {
                            viewModel.isCreateProjectSheetPresented = false
                        }
                        return nil
                    }
                    return event
                }

                let isEditing = isSearchFocused || (NSApp.keyWindow?.firstResponder is NSTextView)

                switch event.keyCode {
                case 48: // Tab key: seamlessly tab into and out of search bar
                    if isEditing {
                        isSearchFocused = false
                        DispatchQueue.main.async {
                            NSApp.keyWindow?.makeFirstResponder(nil)
                        }
                        return nil
                    } else if selectedIndex == 0 {
                        isSearchFocused = true
                        return nil
                    }
                    return event

                case 123: // Left Arrow
                    if isEditing { return event }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                        selectedIndex = max(0, selectedIndex - 1)
                    }
                    return nil

                case 124: // Right Arrow
                    if isEditing { return event }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                        selectedIndex = min(XMBItem.allCases.count - 1, selectedIndex + 1)
                    }
                    return nil

                case 126: // Up Arrow: select previous project when on Projects
                    if selectedIndex == 0 {
                        if viewModel.projectDeckMode == .projects, !viewModel.filteredWorkspaces.isEmpty {
                            let workspaces = viewModel.filteredWorkspaces
                            let currentIdx = workspaces.firstIndex(of: viewModel.selectedWorkspace ?? workspaces[0]) ?? 0
                            let prevIdx = max(0, currentIdx - 1)
                            withAnimation {
                                viewModel.selectedWorkspace = workspaces[prevIdx]
                            }
                            return nil
                        }
                    }
                    return event

                case 125: // Down Arrow: select next project when on Projects
                    if selectedIndex == 0 {
                        if viewModel.projectDeckMode == .projects, !viewModel.filteredWorkspaces.isEmpty {
                            let workspaces = viewModel.filteredWorkspaces
                            let currentIdx = workspaces.firstIndex(of: viewModel.selectedWorkspace ?? workspaces[0]) ?? 0
                            let nextIdx = min(workspaces.count - 1, currentIdx + 1)
                            withAnimation {
                                viewModel.selectedWorkspace = workspaces[nextIdx]
                            }
                            return nil
                        }
                    }
                    return event

                case 53: // ESC: clear search / unfocus when editing
                    if isEditing {
                        if !viewModel.searchQuery.isEmpty {
                            viewModel.searchQuery = ""
                        }
                        isSearchFocused = false
                        DispatchQueue.main.async {
                            NSApp.keyWindow?.makeFirstResponder(nil)
                        }
                        return nil
                    }
                    return event

                case 49: // Space
                    if isEditing { return event }
                    let current = XMBItem(rawValue: selectedIndex) ?? .activeWorkspace
                    triggerCurrentItem(current)
                    return nil

                case 36: // Return
                    let current = XMBItem(rawValue: selectedIndex) ?? .activeWorkspace
                    triggerCurrentItem(current)
                    return nil

                default:
                    return event
                }
            }
        }
    }

    private func removeKeyboardMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }
}
