import SwiftUI
import AgentCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            if let window = NSApp.windows.first {
                window.makeKeyAndOrderFront(nil)
            }
        }
    }
}

@main
struct AgentApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    @State private var homeDeckVM = HomeDeckViewModel()
    @State private var workspaceVM: WorkspaceViewModel?
    @State private var workshopVM: WorkshopViewModel?
    @State private var zoomState = UIZoomState.shared
    @State private var themeState = ThemeState.shared
    @State private var inferenceCoordinator = LLMInferenceCoordinator()

    var body: some Scene {
        WindowGroup {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 0) {
                // Top PS2 Status Ribbon
                PS2TopRibbonBar(
                    activeModel: inferenceCoordinator.activeModel,
                    turnCount: homeDeckVM.activeTab == .workspace ? workspaceVM?.currentTurn : nil,
                    probeStatus: inferenceCoordinator.probeStatus
                )

                Divider().background(PS2Theme.cardBorder)

                // Tab Routing Content
                Group {
                    switch homeDeckVM.activeTab {
                    case .home:
                        HomeDeckView(viewModel: homeDeckVM)

                    case .workspace:
                        if let currentVM = workspaceVM {
                            WorkspaceView(viewModel: currentVM, onBack: { withAnimation { homeDeckVM.activeTab = .home } })
                                .onAppear {
                                    if let payload = homeDeckVM.pendingOnboardingPayload {
                                        homeDeckVM.pendingOnboardingPayload = nil
                                        currentVM.onboardingState = .awaitingDesignChoice(
                                            projectName: payload.projectName,
                                            projectDescription: payload.projectDescription
                                        )
                                    }
                                    if let fileURL = homeDeckVM.selectedFileToOpen {
                                        homeDeckVM.selectedFileToOpen = nil
                                        currentVM.selectFile(url: fileURL)
                                    }
                                }
                        } else if let selected = homeDeckVM.selectedWorkspace {
                            let vm = getOrCreateWorkspaceVM(url: selected)
                            WorkspaceView(viewModel: vm, onBack: { withAnimation { homeDeckVM.activeTab = .home } })
                                .onAppear {
                                    if let payload = homeDeckVM.pendingOnboardingPayload {
                                        homeDeckVM.pendingOnboardingPayload = nil
                                        vm.onboardingState = .awaitingDesignChoice(
                                            projectName: payload.projectName,
                                            projectDescription: payload.projectDescription
                                        )
                                    }
                                    if let fileURL = homeDeckVM.selectedFileToOpen {
                                        homeDeckVM.selectedFileToOpen = nil
                                        vm.selectFile(url: fileURL)
                                    }
                                }
                        } else {
                            ZStack {
                                PS2CosmicBackgroundView()
                                VStack(spacing: 16) {
                                    Image(systemName: "folder.badge.questionmark")
                                        .font(.system(size: 48))
                                        .foregroundColor(PS2Theme.cyanGlow.opacity(0.5))
                                    Text("NO ACTIVE WORKSPACE SELECTED")
                                        .font(.system(.body, design: .monospaced).bold())
                                        .foregroundColor(.white.opacity(0.7))
                                    Button("Go to Home Deck") {
                                        homeDeckVM.activeTab = .home
                                    }
                                    .buttonStyle(PS2ButtonStyle(isProminent: true))
                                }
                            }
                        }

                    case .workshop:
                        if let currentVM = workshopVM {
                            WorkshopView(viewModel: currentVM, onBack: { withAnimation { homeDeckVM.activeTab = .home } })
                        } else if let selected = homeDeckVM.selectedWorkspace {
                            WorkshopView(viewModel: getOrCreateWorkshopVM(url: selected), onBack: { withAnimation { homeDeckVM.activeTab = .home } })
                        } else {
                            ZStack {
                                PS2CosmicBackgroundView()
                                VStack(spacing: 16) {
                                    Image(systemName: "wrench.and.screwdriver")
                                        .font(.system(size: 48))
                                        .foregroundColor(PS2Theme.cyanGlow.opacity(0.5))
                                    Text("SELECT A WORKSPACE TO CONFIGURE SKILLS")
                                        .font(.system(.body, design: .monospaced).bold())
                                        .foregroundColor(.white.opacity(0.7))
                                    Button("Go to Home Deck") {
                                        homeDeckVM.activeTab = .home
                                    }
                                    .buttonStyle(PS2ButtonStyle(isProminent: true))
                                }
                            }
                        }

                    case .settings:
                        SettingsView(coordinator: inferenceCoordinator, onBack: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                homeDeckVM.activeTab = .home
                            }
                        })
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Bottom PS2 Action Legend Bar (only displayed on the main Home Deck carousel)
                if homeDeckVM.activeTab == .home && !homeDeckVM.isCreateProjectSheetPresented {
                    Divider().background(PS2Theme.cardBorder)

                    PS2BottomBar()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: homeDeckVM.activeTab)
            .animation(.easeInOut(duration: 0.2), value: homeDeckVM.isCreateProjectSheetPresented)

            // Floating Zoom HUD Indicator
            if zoomState.isHUDVisible {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PS2Theme.cyanGlow)
                    Text("ZOOM \(Int(round(zoomState.scale * 100)))%")
                        .font(.system(size: 12, design: .monospaced).bold())
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(red: 0x0A / 255.0, green: 0x10 / 255.0, blue: 0x28 / 255.0).opacity(0.92))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(PS2Theme.cyanGlow.opacity(0.8), lineWidth: 1.2)
                )
                .shadow(color: PS2Theme.cyanGlow.opacity(0.4), radius: 8)
                .padding(.top, 44)
                .padding(.trailing, 16)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .frame(minWidth: 840, minHeight: 540)
        .background(PS2Theme.voidBlack)
        .environment(\.zoomState, zoomState)
        .environment(\.themeState, themeState)
        .onAppear {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            Task {
                await inferenceCoordinator.testConnection(
                    baseURL: inferenceCoordinator.baseURL,
                    model: inferenceCoordinator.model,
                    apiKey: inferenceCoordinator.apiKey
                )
            }
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.modifierFlags.contains(.command) {
                    let chars = event.charactersIgnoringModifiers ?? ""
                    if chars == "=" || chars == "+" || event.keyCode == 24 {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            zoomState.zoomIn()
                        }
                        return nil
                    } else if chars == "-" || chars == "_" || event.keyCode == 27 {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            zoomState.zoomOut()
                        }
                        return nil
                    } else if chars == "0" || event.keyCode == 29 {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            zoomState.resetZoom()
                        }
                        return nil
                    }
                }

                if event.keyCode == 53 { // ESC key
                    if homeDeckVM.activeTab != .home {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            homeDeckVM.activeTab = .home
                        }
                        return nil
                    }
                }
                return event
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: homeDeckVM.selectedWorkspace) { _, newURL in
            if let newURL = newURL {
                let vm: WorkspaceViewModel
                if let wsVM = workspaceVM {
                    wsVM.updateWorkspace(url: newURL)
                    vm = wsVM
                } else {
                    let newVM = WorkspaceViewModel(workspaceURL: newURL)
                    workspaceVM = newVM
                    vm = newVM
                }

                if let payload = homeDeckVM.pendingOnboardingPayload {
                    homeDeckVM.pendingOnboardingPayload = nil
                    vm.onboardingState = .awaitingDesignChoice(
                        projectName: payload.projectName,
                        projectDescription: payload.projectDescription
                    )
                }

                if let wkVM = workshopVM {
                    wkVM.updateWorkspace(url: newURL)
                } else {
                    workshopVM = WorkshopViewModel(workspaceURL: newURL)
                }
            }
        }
        .onChange(of: homeDeckVM.activeTab) { oldTab, newTab in
            if newTab == .home && oldTab != .home {
                Task {
                    await inferenceCoordinator.testConnection(
                        baseURL: inferenceCoordinator.baseURL,
                        model: inferenceCoordinator.model,
                        apiKey: inferenceCoordinator.apiKey
                    )
                }
            }
        }
    }
    .windowStyle(.titleBar)
    .windowToolbarStyle(.unifiedCompact)
    .commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings...") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    homeDeckVM.activeTab = .settings
                }
            }
            .keyboardShortcut(",", modifiers: .command)
        }

        CommandMenu("Theme") {
            Button("Reset to PS2 Defaults") {
                ThemeState.shared.resetToFactoryDefaults()
            }
            .keyboardShortcut("0", modifiers: [.command, .option])
        }

        CommandGroup(after: .toolbar) {
            Divider()
            Button("Zoom In") {
                withAnimation(.easeInOut(duration: 0.15)) {
                    zoomState.zoomIn()
                }
            }
            .keyboardShortcut("=", modifiers: .command)

            Button("Zoom Out") {
                withAnimation(.easeInOut(duration: 0.15)) {
                    zoomState.zoomOut()
                }
            }
            .keyboardShortcut("-", modifiers: .command)

            Button("Actual Size") {
                withAnimation(.easeInOut(duration: 0.15)) {
                    zoomState.resetZoom()
                }
            }
            .keyboardShortcut("0", modifiers: .command)
        }
    }
    }

    private func getOrCreateWorkspaceVM(url: URL) -> WorkspaceViewModel {
        if let existing = workspaceVM {
            return existing
        }
        let created = WorkspaceViewModel(workspaceURL: url)
        workspaceVM = created
        return created
    }

    private func getOrCreateWorkshopVM(url: URL) -> WorkshopViewModel {
        if let existing = workshopVM {
            return existing
        }
        let created = WorkshopViewModel(workspaceURL: url)
        workshopVM = created
        return created
    }
}
