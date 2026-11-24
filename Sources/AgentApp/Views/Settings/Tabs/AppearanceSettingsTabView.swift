import SwiftUI
import AppKit
import AgentCore

/// Appearance settings tab offering wallpaper library ingestion and custom theme token customization.
public struct AppearanceSettingsTabView: View {
    @Environment(\.themeState) private var themeState
    @Environment(\.zoomState) private var zoomState
    @State private var importedWallpapers: [WallpaperItem] = []
    @State private var errorMessage: String?

    public init() {}

    public var body: some View {
        @Bindable var themeState = themeState
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: max(16, round(24 * zoomState.scale))) {
                // MARK: - Section 1: Wallpaper Library
                VStack(alignment: .leading, spacing: max(8, round(12 * zoomState.scale))) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("WALLPAPER LIBRARY")
                                .font(.system(size: zoomState.fontSize(13), design: .monospaced).bold())
                                .foregroundColor(Color(hex: themeState.tokens.accentGlowHex))
                            Text("Import static desktop wallpapers (PNG, JPEG, WEBP, HEIC up to 50MB) with auto-downsampled memory bounds.")
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                                .foregroundColor(.white.opacity(0.6))
                        }
                        Spacer()

                        Button(action: openImportPanel) {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.circle.fill")
                                Text("Import Wallpaper")
                            }
                        }
                        .buttonStyle(PS2ButtonStyle(isProminent: true))
                    }

                    if let err = errorMessage {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text(err)
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                                .foregroundColor(.orange)
                        }
                        .padding(max(6, round(8 * zoomState.scale)))
                        .background(Color.orange.opacity(0.15))
                        .cornerRadius(6)
                    }

                    // Horizontal Scrolling Picker Grid
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: max(12, round(16 * zoomState.scale))) {
                            // Card 0: PS2 Default Cosmic Nebula
                            WallpaperCardView(
                                title: "PS2 Cosmic Nebula",
                                isSelected: themeState.wallpaper.selectedWallpaperID == nil,
                                isDefault: true,
                                wallpaperID: nil,
                                onSelect: {
                                    themeState.wallpaper.selectedWallpaperID = nil
                                }
                            )

                            // Imported custom wallpapers
                            ForEach(importedWallpapers) { item in
                                WallpaperCardView(
                                title: item.title,
                                isSelected: themeState.wallpaper.selectedWallpaperID == item.id,
                                isDefault: false,
                                wallpaperID: item.id,
                                onSelect: {
                                    themeState.wallpaper.selectedWallpaperID = item.id
                                },
                                onDelete: {
                                    Task {
                                        try? await WallpaperManager.shared.deleteWallpaper(id: item.id)
                                        await loadLibrary()
                                    }
                                }
                            )
                        }
                    }
                    .padding(.vertical, 8)
                }

                    // Dark Vignette Scrim Slider
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Dark Vignette Scrim Opacity:")
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                                .foregroundColor(.white.opacity(0.85))
                            Spacer()
                            Text("\(Int(round(themeState.wallpaper.vignetteOpacity * 100)))%")
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                                .foregroundColor(Color(hex: themeState.tokens.accentGlowHex))
                        }

                        Slider(
                            value: Binding(
                                get: { themeState.wallpaper.vignetteOpacity },
                                set: { themeState.wallpaper.vignetteOpacity = $0 }
                            ),
                            in: 0.0...1.0,
                            step: 0.05
                        )
                        .tint(Color(hex: themeState.tokens.accentGlowHex))
                    }
                    .padding(max(8, round(12 * zoomState.scale)))
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(hex: themeState.tokens.cardBackgroundHex).opacity(0.6))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(PS2Theme.cardBorder, lineWidth: 1)
                    )
                }

                Divider().background(PS2Theme.cardBorder)

                // MARK: - Section 2: Dynamic Theme Tokens
                VStack(alignment: .leading, spacing: max(10, round(14 * zoomState.scale))) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("COLOR THEME & CONTRAST")
                                .font(.system(size: zoomState.fontSize(13), design: .monospaced).bold())
                                .foregroundColor(Color(hex: themeState.tokens.accentGlowHex))
                            Text("Customize application accent glow, card surfaces, and chat role typography.")
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced))
                                .foregroundColor(.white.opacity(0.6))
                        }
                        Spacer()

                        // Immutable high-contrast reset button (#FFFFFF text on #1E1E1E background)
                        Button(action: {
                            themeState.resetToFactoryDefaults()
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.counterclockwise")
                                Text("Reset to PS2 Defaults")
                            }
                            .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                            .foregroundColor(Color(red: 1.0, green: 1.0, blue: 1.0))
                            .padding(.horizontal, max(8, round(12 * zoomState.scale)))
                            .padding(.vertical, max(5, round(7 * zoomState.scale)))
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color(red: 0.12, green: 0.12, blue: 0.12))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.white.opacity(0.4), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // Contrast ratio check badge
                    let ratio = themeState.tokens.primaryTextContrastRatio()
                    if ratio < 3.0 {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.yellow)
                            Text("⚠️ Low Contrast (\(String(format: "%.1f", ratio)):1): Primary text may be difficult to read on chosen card background.")
                                .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                                .foregroundColor(Color(red: 1.0, green: 1.0, blue: 1.0))
                        }
                        .padding(.horizontal, max(8, round(12 * zoomState.scale)))
                        .padding(.vertical, max(6, round(8 * zoomState.scale)))
                        .background(Color(red: 0.15, green: 0.12, blue: 0.05))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.yellow, lineWidth: 1.2)
                        )
                        .cornerRadius(6)
                    }

                    // Grid of Native ColorPickers
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: max(10, round(14 * zoomState.scale))) {
                        themeColorPickerRow(
                            title: "Accent Glow",
                            description: "Deck highlights, active borders, and streaks",
                            hex: $themeState.tokens.accentGlowHex
                        )

                        themeColorPickerRow(
                            title: "Card Background",
                            description: "Workspace panels, tool cards, and selection plates",
                            hex: $themeState.tokens.cardBackgroundHex
                        )

                        themeColorPickerRow(
                            title: "Primary Text Override",
                            description: "Window chrome, file names, and default text",
                            hex: $themeState.tokens.primaryTextHex
                        )

                        themeColorPickerRow(
                            title: "Chat: User Message",
                            description: "User prompt typography in chat stream",
                            hex: $themeState.tokens.userMessageTextHex
                        )

                        themeColorPickerRow(
                            title: "Chat: Agent Message",
                            description: "Autonomous reasoning and markdown responses",
                            hex: $themeState.tokens.agentMessageTextHex
                        )

                        themeColorPickerRow(
                            title: "Chat: Tool Output",
                            description: "Terminal logs and code modification blocks",
                            hex: $themeState.tokens.toolOutputTextHex
                        )
                    }
                }
            }
            .padding(max(16, round(24 * zoomState.scale)))
        }
        .task {
            await loadLibrary()
        }
    }

    private func themeColorPickerRow(title: String, description: String, hex: Binding<String>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: zoomState.fontSize(12), design: .monospaced).bold())
                    .foregroundColor(.white)
                Text(description)
                    .font(.system(size: zoomState.fontSize(9.5), design: .monospaced))
                    .foregroundColor(.white.opacity(0.5))
            }
            Spacer()

            ColorPicker(
                "",
                selection: Binding(
                    get: { Color(hex: hex.wrappedValue) },
                    set: { newColor in
                        hex.wrappedValue = newColor.toHex()
                    }
                ),
                supportsOpacity: false
            )
            .labelsHidden()
        }
        .padding(max(8, round(12 * zoomState.scale)))
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(hex: themeState.tokens.cardBackgroundHex).opacity(0.75))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(PS2Theme.cardBorder, lineWidth: 1)
        )
    }

    private func loadLibrary() async {
        let items = await WallpaperManager.shared.listWallpapers()
        self.importedWallpapers = items
    }

    private func openImportPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .webP, .heic]
        panel.prompt = "Import Wallpaper"

        if panel.runModal() == .OK, let selectedURL = panel.url {
            Task {
                do {
                    errorMessage = nil
                    let item = try await WallpaperManager.shared.importWallpaper(from: selectedURL)
                    themeState.wallpaper.selectedWallpaperID = item.id
                    await loadLibrary()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}
