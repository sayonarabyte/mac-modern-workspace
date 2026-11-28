import SwiftUI
import os
import AgentCore

/// Concurrency-safe, thread-safe snapshot cache for ThemeTokens.
/// Used for non-view / legacy contexts where SwiftUI @Environment is unavailable.
public final class PS2ThemeSnapshotCache: @unchecked Sendable {
    private static let lock = OSAllocatedUnfairLock(initialState: ThemeTokens.defaultPS2)
    public static var current: ThemeTokens { lock.withLock { $0 } }
    public static func update(with tokens: ThemeTokens) { lock.withLock { $0 = tokens } }
}

public extension Color {
    init(hex: String) {
        let (r, g, b) = ThemeTokens.parseRGB(hex: hex)
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }

    func toHex() -> String {
        let nsColor = NSColor(self).usingColorSpace(.sRGB) ?? NSColor.white
        let r = Int(round(nsColor.redComponent * 255.0))
        let g = Int(round(nsColor.greenComponent * 255.0))
        let b = Int(round(nsColor.blueComponent * 255.0))
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
    }
}

/// PlayStation 2 / Legacy Dashboard Theme tokens, gradients, and atmospheric effects.
public enum PS2Theme {
    // Cosmic Nebula & Void Palette
    public static let voidBlack = Color(red: 0x05 / 255.0, green: 0x03 / 255.0, blue: 0x0B / 255.0)
    public static let nebulaPurple = Color(red: 0x1A / 255.0, green: 0x0F / 255.0, blue: 0x33 / 255.0)
    public static let nebulaDeepViolet = Color(red: 0x2A / 255.0, green: 0x16 / 255.0, blue: 0x4D / 255.0)
    public static let nebulaCloud = Color(red: 0x3B / 255.0, green: 0x1E / 255.0, blue: 0x66 / 255.0).opacity(0.45)

    // Luminous Neon Accents (Dynamic shims reading from snapshot cache)
    public static var cyanGlow: Color { Color(hex: PS2ThemeSnapshotCache.current.accentGlowHex) }
    public static let royalBlue = Color(red: 0x3E / 255.0, green: 0x6E / 255.0, blue: 0xF7 / 255.0)
    public static let neonPurple = Color(red: 0x9D / 255.0, green: 0x4E / 255.0, blue: 0xDD / 255.0)
    public static let magentaTrail = Color(red: 0xE0 / 255.0, green: 0x24 / 255.0, blue: 0xC3 / 255.0)
    public static let goldPlus = Color(red: 0xF5 / 255.0, green: 0xC5 / 255.0, blue: 0x18 / 255.0)
    public static let emerald = Color(red: 0x00 / 255.0, green: 0xE6 / 255.0, blue: 0x76 / 255.0)
    public static let amber = Color(red: 0xFF / 255.0, green: 0x91 / 255.0, blue: 0x00 / 255.0)

    // Glass & Card Surfaces
    public static var glassBackground: Color { Color(hex: PS2ThemeSnapshotCache.current.cardBackgroundHex) }
    public static var primaryText: Color { Color(hex: PS2ThemeSnapshotCache.current.primaryTextHex) }
    public static let cardBorder = Color(red: 0x4A / 255.0, green: 0x32 / 255.0, blue: 0x75 / 255.0).opacity(0.6)
    public static let activeBoxBorder = Color.white

    // Gradients (Computed dynamically)
    public static var screenGradient: LinearGradient {
        LinearGradient(
            colors: [cyanGlow, neonPurple],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static var crystalPillarGradient: LinearGradient {
        LinearGradient(
            colors: [cyanGlow.opacity(0.85), royalBlue.opacity(0.7), neonPurple.opacity(0.5)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// Atmospheric PS2 background with optional custom wallpaper, dark vignette scrim, smoky cloud, and crystal cubes.
public struct PS2CosmicBackgroundView: View {
    @Environment(\.themeState) private var themeState
    @State private var wallpaperTexture: CGImage?

    public init() {}

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let baseSize = min(w, h)

            ZStack {
                // Base layer: Wallpaper image or deep void black
                if let texture = wallpaperTexture {
                    Image(decorative: texture, scale: 1.0)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: w, height: h)
                        .clipped()
                        .ignoresSafeArea()
                } else {
                    PS2Theme.voidBlack.ignoresSafeArea()
                }

                // Default PS2 procedural cosmic elements (clouds, lines, and floating cubes)
                // only rendered when using the default nebula background
                if themeState.wallpaper.selectedWallpaperID == nil {
                    // Central smoky nebula clouds
                    RadialGradient(
                        gradient: Gradient(colors: [
                            PS2Theme.nebulaDeepViolet.opacity(0.8),
                            PS2Theme.nebulaPurple.opacity(0.6),
                            Color.clear
                        ]),
                        center: .center,
                        startRadius: max(20, baseSize * 0.05),
                        endRadius: max(200, max(w, h) * 0.52)
                    )
                    .ignoresSafeArea()
                    .blendMode(.screen)

                    RadialGradient(
                        gradient: Gradient(colors: [
                            PS2Theme.royalBlue.opacity(0.25),
                            PS2Theme.neonPurple.opacity(0.15),
                            Color.clear
                        ]),
                        center: UnitPoint(x: 0.65, y: 0.45),
                        startRadius: max(10, baseSize * 0.03),
                        endRadius: max(150, max(w, h) * 0.38)
                    )
                    .ignoresSafeArea()
                    .blendMode(.plusLighter)

                    // Luminous Ribbon Streaks scaled to window dimensions
                    Path { path in
                        path.move(to: CGPoint(x: w * 0.10, y: h * 0.85))
                        path.addCurve(
                            to: CGPoint(x: w * 0.85, y: h * 0.12),
                            control1: CGPoint(x: w * 0.35, y: h * 0.50),
                            control2: CGPoint(x: w * 0.65, y: h * 0.20)
                        )
                    }
                    .stroke(
                        LinearGradient(
                            colors: [PS2Theme.magentaTrail.opacity(0.0), PS2Theme.magentaTrail.opacity(0.35), PS2Theme.cyanGlow.opacity(0.4), Color.clear],
                            startPoint: .bottomLeading,
                            endPoint: .topTrailing
                        ),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
                    )
                    .blur(radius: 2)

                    Path { path in
                        path.move(to: CGPoint(x: w * 0.28, y: h * 0.92))
                        path.addCurve(
                            to: CGPoint(x: w * 0.95, y: h * 0.24),
                            control1: CGPoint(x: w * 0.50, y: h * 0.68),
                            control2: CGPoint(x: w * 0.75, y: h * 0.45)
                        )
                    }
                    .stroke(
                        LinearGradient(
                            colors: [PS2Theme.cyanGlow.opacity(0.0), PS2Theme.royalBlue.opacity(0.3), Color.clear],
                            startPoint: .bottomLeading,
                            endPoint: .topTrailing
                        ),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                    )

                    // Floating translucent 3D crystal cubes positioned proportionally
                    FloatingCube(x: w * 0.19, y: h * 0.35, size: max(40, baseSize * 0.095), rotation: 22, opacity: 0.16)
                    FloatingCube(x: w * 0.45, y: h * 0.30, size: max(50, baseSize * 0.12), rotation: -18, opacity: 0.22)
                    FloatingCube(x: w * 0.70, y: h * 0.38, size: max(45, baseSize * 0.11), rotation: 35, opacity: 0.18)
                    FloatingCube(x: w * 0.74, y: h * 0.80, size: max(35, baseSize * 0.08), rotation: 12, opacity: 0.15)
                    FloatingCube(x: w * 0.21, y: h * 0.84, size: max(38, baseSize * 0.088), rotation: -28, opacity: 0.14)
                }

                // Dark vignette scrim & radial edge gradient for contrast & depth across all views and wallpapers
                if themeState.wallpaper.vignetteOpacity > 0.01 {
                    Color.black.opacity(themeState.wallpaper.vignetteOpacity * 0.7)
                        .ignoresSafeArea()

                    RadialGradient(
                        gradient: Gradient(colors: [
                            Color.clear,
                            Color.black.opacity(themeState.wallpaper.vignetteOpacity * 0.85)
                        ]),
                        center: .center,
                        startRadius: max(50, baseSize * 0.25),
                        endRadius: max(200, max(w, h) * 0.68)
                    )
                    .ignoresSafeArea()
                }
            }
        }
        .task(id: themeState.wallpaper.selectedWallpaperID) {
            if themeState.wallpaper.selectedWallpaperID == nil {
                wallpaperTexture = nil
            } else {
                wallpaperTexture = await WallpaperManager.shared.loadWallpaperTexture(id: themeState.wallpaper.selectedWallpaperID)
            }
        }
    }
}

/// A floating translucent 3D cubic crystal representation.
public struct FloatingCube: View {
    var x: CGFloat
    var y: CGFloat
    var size: CGFloat
    var rotation: Double
    var opacity: Double

    public var body: some View {
        ZStack {
            // Front face
            RoundedRectangle(cornerRadius: 4)
                .fill(
                    LinearGradient(
                        colors: [PS2Theme.cyanGlow.opacity(opacity), PS2Theme.neonPurple.opacity(opacity * 0.6)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(PS2Theme.cyanGlow.opacity(opacity * 1.5), lineWidth: 1)
                )

            // Inner faceted depth
            RoundedRectangle(cornerRadius: 3)
                .stroke(PS2Theme.royalBlue.opacity(opacity * 1.2), lineWidth: 0.8)
                .frame(width: size * 0.75, height: size * 0.75)
                .offset(x: 6, y: -6)
        }
        .rotationEffect(.degrees(rotation))
        .position(x: x, y: y)
    }
}

/// Iconic PlayStation 2 / Truant Pixel Active Selection Box with Down Arrow
public struct PS2ActiveSelectionBox<Content: View>: View {
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 8) {
            ZStack {
                // Background plate with subtle cyan glow
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(red: 0x0A / 255.0, green: 0x08 / 255.0, blue: 0x18 / 255.0).opacity(0.85))
                    .frame(width: 170, height: 170)

                // Outer crisp white/cyan border
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white, PS2Theme.cyanGlow.opacity(0.9)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2.5
                    )
                    .frame(width: 170, height: 170)
                    .shadow(color: PS2Theme.cyanGlow.opacity(0.55), radius: 14, x: 0, y: 0)

                // Inner content
                content
                    .frame(width: 150, height: 150)
            }

            // Downward pointing arrow indicator
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 13))
                .foregroundColor(.white)
                .shadow(color: PS2Theme.cyanGlow, radius: 4)
        }
    }
}

/// Top status bar reminiscent of PS4 / PS2 Anniversary ribbon
public struct PS2TopRibbonBar: View {
    let activeModel: String
    let turnCount: Int?
    let probeStatus: DiagnosticStatus
    @Environment(\.zoomState) private var zoomState

    @State private var currentTimeString: String = ""
    private let timer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    public init(activeModel: String = "gemma4:latest", turnCount: Int? = nil, probeStatus: DiagnosticStatus = .idle) {
        self.activeModel = activeModel
        self.turnCount = turnCount
        self.probeStatus = probeStatus
    }

    public var body: some View {
        HStack(spacing: max(16, round(24 * zoomState.scale))) {
            // User Profile - All the way to the left
            HStack(spacing: 8) {
                Image(systemName: "person.crop.circle.fill")
                    .foregroundColor(.white.opacity(0.9))
                    .font(.system(size: zoomState.fontSize(18)))
                Text("tk")
                    .font(.system(size: zoomState.fontSize(14), design: .rounded).bold())
                    .foregroundColor(.white)
            }

            // Agents / Model status badge with health indicator dot
            let isOnline: Bool = {
                if case .connected = probeStatus { return true }
                return false
            }()
            HStack(spacing: 6) {
                Circle()
                    .fill(isOnline ? PS2Theme.emerald : PS2Theme.goldPlus)
                    .frame(width: 7, height: 7)
                    .shadow(color: isOnline ? PS2Theme.emerald : PS2Theme.goldPlus, radius: 3)
                Image(systemName: "cpu")
                    .foregroundColor(.white.opacity(0.8))
                    .font(.system(size: zoomState.fontSize(14)))
                Text(activeModel)
                    .font(.system(size: zoomState.fontSize(13), design: .monospaced).weight(.medium))
                    .foregroundColor(.white.opacity(0.9))
            }

            Spacer()

            // Digital Clock
            Text(currentTimeString)
                .font(.system(size: zoomState.fontSize(18), design: .rounded).weight(.light))
                .foregroundColor(.white)
                .onAppear { updateTime() }
                .onReceive(timer) { _ in updateTime() }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, max(10, round(14 * zoomState.scale)))
        .background(Color.black.opacity(0.2))
    }

    private func updateTime() {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        currentTimeString = formatter.string(from: Date())
    }
}

/// Bottom action legend bar
public struct PS2BottomBar: View {
    @Environment(\.zoomState) private var zoomState

    public init() {}

    public var body: some View {
        HStack {
            HStack(spacing: max(12, round(20 * zoomState.scale))) {
                HStack(spacing: 6) {
                    Text("OPTIONS")
                        .font(.system(size: zoomState.fontSize(8), design: .monospaced).bold())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.18))
                        .cornerRadius(3)
                    Text("Options Menu")
                        .font(.system(size: zoomState.fontSize(12), design: .rounded))
                        .foregroundColor(.white.opacity(0.85))
                }

                HStack(spacing: 6) {
                    Text("ENTER")
                        .font(.system(size: zoomState.fontSize(8), design: .monospaced).bold())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.18))
                        .cornerRadius(3)
                    Text("Select")
                        .font(.system(size: zoomState.fontSize(12), design: .rounded))
                        .foregroundColor(.white.opacity(0.85))
                }

                HStack(spacing: 6) {
                    Text("ESC")
                        .font(.system(size: zoomState.fontSize(8), design: .monospaced).bold())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.18))
                        .cornerRadius(3)
                    Text("Home Deck")
                        .font(.system(size: zoomState.fontSize(12), design: .rounded))
                        .foregroundColor(.white.opacity(0.85))
                }
            }

            Spacer()
        }
        .padding(.horizontal, 28)
        .padding(.vertical, max(8, round(12 * zoomState.scale)))
        .background(Color.black.opacity(0.35))
    }
}

/// Solid blue PS2 button style (no gradients)
public struct PS2ButtonStyle: ButtonStyle {
    var isProminent: Bool = false
    @Environment(\.zoomState) private var zoomState

    public init(isProminent: Bool = false) {
        self.isProminent = isProminent
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: zoomState.fontSize(13)))
            .padding(.horizontal, max(10, round(16 * zoomState.scale)))
            .padding(.vertical, max(5, round(8 * zoomState.scale)))
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isProminent ? Color(red: 0x00 / 255.0, green: 0x55 / 255.0, blue: 0xD4 / 255.0) : Color(red: 0x14 / 255.0, green: 0x22 / 255.0, blue: 0x3E / 255.0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isProminent ? PS2Theme.cyanGlow : PS2Theme.cardBorder, lineWidth: 1)
            )
            .foregroundColor(.white)
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.easeInOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Reusable helper mapping file extensions and names to SF Symbols and PS2 colors.
public struct PS2FileIconHelper {
    public static func icon(for name: String, isDirectory: Bool) -> (systemName: String, color: Color) {
        if isDirectory {
            return ("folder.fill", PS2Theme.cyanGlow)
        }

        let lower = name.lowercased()

        // Specific filenames
        if lower == "cmakelists.txt" || lower == "makefile" || lower == "dockerfile" {
            return ("hammer.fill", Color(red: 0.38, green: 0.85, blue: 0.95))
        }
        if lower == ".gitignore" || lower == ".gitattributes" {
            return ("arrow.triangle.branch", Color.orange)
        }
        if lower == "package.swift" {
            return ("swift", Color.orange)
        }

        // Extension check
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "py", "pyw":
            return ("chevron.left.forwardslash.chevron.right", Color(red: 1.0, green: 0.82, blue: 0.28))
        case "cpp", "cc", "cxx", "c", "h", "hpp":
            return ("c.square.fill", Color(red: 0.38, green: 0.72, blue: 1.0))
        case "swift":
            return ("swift", Color.orange)
        case "json", "yaml", "yml", "toml", "xml", "plist":
            return ("curlybraces", PS2Theme.neonPurple)
        case "md", "markdown", "rst":
            return ("doc.plaintext.fill", Color.white.opacity(0.85))
        case "sh", "zsh", "bash", "fish":
            return ("terminal.fill", PS2Theme.emerald)
        case "out", "bin", "exe", "dylib", "so", "o", "a":
            return ("cpu.fill", Color(red: 1.0, green: 0.45, blue: 0.45))
        case "txt", "log":
            return ("doc.text.fill", Color.white.opacity(0.65))
        case "js", "jsx", "ts", "tsx":
            return ("curlybraces.square.fill", Color.yellow)
        case "html", "htm":
            return ("globe", PS2Theme.cyanGlow)
        case "css", "scss", "sass":
            return ("paintbrush.fill", Color(red: 0.4, green: 0.8, blue: 1.0))
        default:
            if lower == "a.out" {
                return ("cpu.fill", Color(red: 1.0, green: 0.45, blue: 0.45))
            }
            return ("doc.text.fill", Color.white.opacity(0.55))
        }
    }
}
