import XCTest
@testable import AgentCore

final class AppSettingsTests: XCTestCase {

    func testDefaultAppSettingsValues() {
        let settings = AppSettings()
        XCTAssertEqual(settings.version, 1)
        XCTAssertEqual(settings.theme.accentGlowHex, "#00C0FF")
        XCTAssertEqual(settings.theme.cardBackgroundHex, "#0A0818")
        XCTAssertEqual(settings.theme.primaryTextHex, "#FFFFFF")
        XCTAssertEqual(settings.theme.userMessageTextHex, "#FFFFFF")
        XCTAssertEqual(settings.theme.agentMessageTextHex, "#E8EEF8")
        XCTAssertEqual(settings.theme.toolOutputTextHex, "#00E5FF")

        XCTAssertNil(settings.wallpaper.selectedWallpaperID)
        XCTAssertEqual(settings.wallpaper.vignetteOpacity, 0.65)

        XCTAssertEqual(settings.inference.baseURL, "http://localhost:11434/v1")
        XCTAssertEqual(settings.inference.model, "gemma4:latest")
        XCTAssertFalse(settings.inference.hasCustomApiKey)
        XCTAssertEqual(settings.inference.maxTurns, 25)
        XCTAssertNil(settings.lastKnownGoodInference)
    }

    func testAppSettingsCodableRoundTrip() throws {
        var custom = AppSettings()
        custom.theme.accentGlowHex = "#FFAA00"
        custom.theme.cardBackgroundHex = "#112233"
        custom.wallpaper.selectedWallpaperID = "test-uuid-1234"
        custom.wallpaper.vignetteOpacity = 0.80
        custom.inference.baseURL = "https://ai.internal.corp/v1"
        custom.inference.model = "qwen2.5-coder-32b"
        custom.inference.hasCustomApiKey = true
        custom.inference.maxTurns = 45
        custom.lastKnownGoodInference = custom.inference

        let encoder = JSONEncoder()
        let data = try encoder.encode(custom)

        let decoder = JSONDecoder()
        let decoded = try decoder.decode(AppSettings.self, from: data)

        XCTAssertEqual(decoded, custom)
        XCTAssertEqual(decoded.theme.accentGlowHex, "#FFAA00")
        XCTAssertEqual(decoded.wallpaper.selectedWallpaperID, "test-uuid-1234")
        XCTAssertEqual(decoded.inference.model, "qwen2.5-coder-32b")
        XCTAssertEqual(decoded.inference.maxTurns, 45)
        XCTAssertEqual(decoded.lastKnownGoodInference?.baseURL, "https://ai.internal.corp/v1")
    }

    func testLLMInferenceSettingsDecodeWithoutMaxTurnsDefaultsTo25() throws {
        let json = """
        {
            "baseURL": "http://test:1234/v1",
            "model": "custom-model",
            "hasCustomApiKey": false
        }
        """
        let decoded = try JSONDecoder().decode(LLMInferenceSettings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.maxTurns, 25)
        XCTAssertEqual(decoded.model, "custom-model")
    }

    func testRelativeLuminanceAndContrastRatio() {
        // Pure black relative luminance is 0.0
        let blackLuminance = ThemeTokens.relativeLuminance(of: "#000000")
        XCTAssertEqual(blackLuminance, 0.0, accuracy: 0.001)

        // Pure white relative luminance is 1.0
        let whiteLuminance = ThemeTokens.relativeLuminance(of: "#FFFFFF")
        XCTAssertEqual(whiteLuminance, 1.0, accuracy: 0.001)

        // Contrast ratio between white and black is 21:1
        var tokens = ThemeTokens(
            accentGlowHex: "#00C0FF",
            cardBackgroundHex: "#000000",
            primaryTextHex: "#FFFFFF"
        )
        let maxContrast = tokens.primaryTextContrastRatio()
        XCTAssertEqual(maxContrast, 21.0, accuracy: 0.1)

        // Identical colors yield 1:1 contrast ratio
        tokens.primaryTextHex = "#000000"
        let zeroContrast = tokens.primaryTextContrastRatio()
        XCTAssertEqual(zeroContrast, 1.0, accuracy: 0.01)

        // Known default PS2 tokens yield high contrast (> 10:1)
        let defaultRatio = ThemeTokens.defaultPS2.primaryTextContrastRatio()
        XCTAssertGreaterThan(defaultRatio, 10.0)
    }

    func testKeychainStorageAndRetrieval() throws {
        let store = AppSettingsStore.shared
        let testKey = "sk-test-secret-key-12345"

        try store.saveApiKey(testKey)
        let retrieved = store.getApiKey()
        XCTAssertEqual(retrieved, testKey)

        // Cleanup
        try store.saveApiKey(nil)
        let afterDelete = store.getApiKey()
        XCTAssertNil(afterDelete)
    }

    func testCorruptedUserDefaultsFallback() {
        let store = AppSettingsStore.shared
        let original = store.load()

        // Temporarily write invalid data to UserDefaults
        UserDefaults.standard.set(Data("corrupt-invalid-json".utf8), forKey: "com.antigravity.settings.v1")

        // load() should safely return defaults rather than crashing
        let fallback = store.load()
        XCTAssertEqual(fallback.version, 1)
        XCTAssertEqual(fallback.theme, ThemeTokens.defaultPS2)
        XCTAssertEqual(fallback.wallpaper, WallpaperSettings.defaultNebula)

        // Restore original
        store.saveTheme(original.theme)
        store.saveWallpaper(original.wallpaper)
        store.saveInference(original.inference)
    }
}
