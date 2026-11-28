import Foundation

/// Root configuration payload for application visual appearance, wallpaper library, and LLM inference endpoints.
public struct AppSettings: Codable, Sendable, Equatable {
    public var version: Int
    public var theme: ThemeTokens
    public var wallpaper: WallpaperSettings
    public var inference: LLMInferenceSettings
    public var lastKnownGoodInference: LLMInferenceSettings?
    public var bookmarkedWorkspacePaths: [String]

    public init(
        version: Int = 1,
        theme: ThemeTokens = .defaultPS2,
        wallpaper: WallpaperSettings = .defaultNebula,
        inference: LLMInferenceSettings = .defaultOllama,
        lastKnownGoodInference: LLMInferenceSettings? = nil,
        bookmarkedWorkspacePaths: [String] = []
    ) {
        self.version = version
        self.theme = theme
        self.wallpaper = wallpaper
        self.inference = inference
        self.lastKnownGoodInference = lastKnownGoodInference
        self.bookmarkedWorkspacePaths = bookmarkedWorkspacePaths
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case theme
        case wallpaper
        case inference
        case lastKnownGoodInference
        case bookmarkedWorkspacePaths
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.theme = try container.decodeIfPresent(ThemeTokens.self, forKey: .theme) ?? .defaultPS2
        self.wallpaper = try container.decodeIfPresent(WallpaperSettings.self, forKey: .wallpaper) ?? .defaultNebula
        self.inference = try container.decodeIfPresent(LLMInferenceSettings.self, forKey: .inference) ?? .defaultOllama
        self.lastKnownGoodInference = try container.decodeIfPresent(LLMInferenceSettings.self, forKey: .lastKnownGoodInference)
        self.bookmarkedWorkspacePaths = try container.decodeIfPresent([String].self, forKey: .bookmarkedWorkspacePaths) ?? []
    }
}

/// Dynamic color tokens persisted as versioned `#RRGGBB` hex strings.
public struct ThemeTokens: Codable, Sendable, Equatable {
    public var accentGlowHex: String
    public var cardBackgroundHex: String
    public var primaryTextHex: String
    public var userMessageTextHex: String
    public var agentMessageTextHex: String
    public var toolOutputTextHex: String

    public init(
        accentGlowHex: String = "#00C0FF",
        cardBackgroundHex: String = "#0A0818",
        primaryTextHex: String = "#FFFFFF",
        userMessageTextHex: String = "#FFFFFF",
        agentMessageTextHex: String = "#E8EEF8",
        toolOutputTextHex: String = "#00E5FF"
    ) {
        self.accentGlowHex = accentGlowHex
        self.cardBackgroundHex = cardBackgroundHex
        self.primaryTextHex = primaryTextHex
        self.userMessageTextHex = userMessageTextHex
        self.agentMessageTextHex = agentMessageTextHex
        self.toolOutputTextHex = toolOutputTextHex
    }

    public static let defaultPS2 = ThemeTokens()

    /// Helper parsing `#RRGGBB` into sRGB 0..1 channels.
    public static func parseRGB(hex: String) -> (r: Double, g: Double, b: Double) {
        var cleanHex = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleanHex.hasPrefix("#") {
            cleanHex.removeFirst()
        }
        guard cleanHex.count == 6, let rgb = UInt64(cleanHex, radix: 16) else {
            return (0.0, 0.0, 0.0)
        }
        let r = Double((rgb >> 16) & 0xFF) / 255.0
        let g = Double((rgb >> 8) & 0xFF) / 255.0
        let b = Double(rgb & 0xFF) / 255.0
        return (r, g, b)
    }

    /// Evaluates WCAG 2.1 gamma-linearized relative luminance for a given hex color string.
    public static func relativeLuminance(of hex: String) -> Double {
        let (r, g, b) = parseRGB(hex: hex)
        let linearR = r <= 0.04045 ? r / 12.92 : pow((r + 0.055) / 1.055, 2.4)
        let linearG = g <= 0.04045 ? g / 12.92 : pow((g + 0.055) / 1.055, 2.4)
        let linearB = b <= 0.04045 ? b / 12.92 : pow((b + 0.055) / 1.055, 2.4)
        return 0.2126 * linearR + 0.7152 * linearG + 0.0722 * linearB
    }

    /// Evaluates contrast ratio between primary text and card background.
    public func primaryTextContrastRatio() -> Double {
        let l1 = ThemeTokens.relativeLuminance(of: primaryTextHex)
        let l2 = ThemeTokens.relativeLuminance(of: cardBackgroundHex)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }
}

/// Preferences governing background wallpaper presentation.
public struct WallpaperSettings: Codable, Sendable, Equatable {
    public var selectedWallpaperID: String?
    public var vignetteOpacity: Double

    public init(
        selectedWallpaperID: String? = nil,
        vignetteOpacity: Double = 0.65
    ) {
        self.selectedWallpaperID = selectedWallpaperID
        self.vignetteOpacity = vignetteOpacity
    }

    public static let defaultNebula = WallpaperSettings()
}

/// Preferences governing local and remote LLM inference connections and agent turn limits.
public struct LLMInferenceSettings: Codable, Sendable, Equatable {
    public var baseURL: String
    public var model: String
    public var hasCustomApiKey: Bool
    public var maxTurns: Int

    public init(
        baseURL: String = "http://localhost:11434/v1",
        model: String = "gemma4:latest",
        hasCustomApiKey: Bool = false,
        maxTurns: Int = 25
    ) {
        self.baseURL = baseURL
        self.model = model
        self.hasCustomApiKey = hasCustomApiKey
        self.maxTurns = maxTurns
    }

    private enum CodingKeys: String, CodingKey {
        case baseURL
        case model
        case hasCustomApiKey
        case maxTurns
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.baseURL = try container.decodeIfPresent(String.self, forKey: .baseURL) ?? "http://localhost:11434/v1"
        self.model = try container.decodeIfPresent(String.self, forKey: .model) ?? "gemma4:latest"
        self.hasCustomApiKey = try container.decodeIfPresent(Bool.self, forKey: .hasCustomApiKey) ?? false
        self.maxTurns = try container.decodeIfPresent(Int.self, forKey: .maxTurns) ?? 25
    }

    public static let defaultOllama = LLMInferenceSettings()
}

/// Immutable descriptor representing an imported or built-in wallpaper asset in the library.
public struct WallpaperItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let fileURL: URL
    public let thumbnailURL: URL
    public let isDefault: Bool

    public init(
        id: String,
        title: String,
        fileURL: URL,
        thumbnailURL: URL,
        isDefault: Bool = false
    ) {
        self.id = id
        self.title = title
        self.fileURL = fileURL
        self.thumbnailURL = thumbnailURL
        self.isDefault = isDefault
    }
}
