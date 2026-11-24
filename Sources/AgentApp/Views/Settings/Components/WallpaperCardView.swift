import SwiftUI
import AppKit
import AgentCore

/// Rectangular card displaying a wallpaper thumbnail with PS2 selection glow and hover deletion.
public struct WallpaperCardView: View {
    public let title: String
    public let isSelected: Bool
    public let isDefault: Bool
    public let wallpaperID: String?
    public let onSelect: () -> Void
    public let onDelete: (() -> Void)?

    @Environment(\.themeState) private var themeState
    @Environment(\.zoomState) private var zoomState
    @State private var thumbnailImage: NSImage?
    @State private var isHovering: Bool = false

    public init(
        title: String,
        isSelected: Bool,
        isDefault: Bool = false,
        wallpaperID: String? = nil,
        onSelect: @escaping () -> Void,
        onDelete: (() -> Void)? = nil
    ) {
        self.title = title
        self.isSelected = isSelected
        self.isDefault = isDefault
        self.wallpaperID = wallpaperID
        self.onSelect = onSelect
        self.onDelete = onDelete
    }

    public var body: some View {
        let cardWidth = max(140, round(200 * zoomState.scale))
        let cardHeight = max(84, round(120 * zoomState.scale))

        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: max(4, round(6 * zoomState.scale))) {
                ZStack(alignment: .topTrailing) {
                    // Preview Plate
                    Group {
                        if isDefault {
                            ZStack {
                                Color(red: 0x05 / 255.0, green: 0x03 / 255.0, blue: 0x0B / 255.0)
                                RadialGradient(
                                    gradient: Gradient(colors: [
                                        PS2Theme.nebulaDeepViolet.opacity(0.8),
                                        PS2Theme.nebulaPurple.opacity(0.6),
                                        Color.clear
                                    ]),
                                    center: .center,
                                    startRadius: 10,
                                    endRadius: 90
                                )
                                Image(systemName: "sparkles")
                                    .font(.system(size: zoomState.fontSize(28)))
                                    .foregroundColor(Color(hex: themeState.tokens.accentGlowHex))
                            }
                        } else if let img = thumbnailImage {
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else {
                            ZStack {
                                Color.black.opacity(0.6)
                                ProgressView()
                                    .scaleEffect(0.8)
                            }
                        }
                    }
                    .frame(width: cardWidth, height: cardHeight)
                    .clipped()
                    .cornerRadius(max(6, round(8 * zoomState.scale)))
                    .overlay(
                        RoundedRectangle(cornerRadius: max(6, round(8 * zoomState.scale)))
                            .strokeBorder(
                                isSelected ? Color(hex: themeState.tokens.accentGlowHex) : PS2Theme.cardBorder,
                                lineWidth: isSelected ? 2.5 : 1
                            )
                            .shadow(color: isSelected ? Color(hex: themeState.tokens.accentGlowHex).opacity(0.7) : Color.clear, radius: 8)
                    )

                    // Delete button on hover for non-default items
                    if !isDefault, isHovering, let onDelete = onDelete {
                        Button(action: onDelete) {
                            Image(systemName: "trash.fill")
                                .font(.system(size: zoomState.fontSize(11), weight: .bold))
                                .foregroundColor(.white)
                                .padding(max(4, round(6 * zoomState.scale)))
                                .background(Color.red.opacity(0.85))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .padding(max(4, round(6 * zoomState.scale)))
                        .transition(.opacity)
                    }
                }

                HStack(spacing: 4) {
                    if isSelected {
                        Circle()
                            .fill(Color(hex: themeState.tokens.accentGlowHex))
                            .frame(width: max(4, round(6 * zoomState.scale)), height: max(4, round(6 * zoomState.scale)))
                    }
                    Text(title)
                        .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                        .foregroundColor(isSelected ? .white : .white.opacity(0.7))
                        .lineLimit(1)
                }
                .frame(width: cardWidth, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .task(id: wallpaperID) {
            if let id = wallpaperID {
                thumbnailImage = await WallpaperManager.shared.loadThumbnail(id: id)
            }
        }
    }
}
