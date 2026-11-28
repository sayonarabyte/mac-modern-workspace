import Foundation
import Security

/// Thread-safe, stateless service managing settings serialization in UserDefaults and secrets in macOS Keychain.
public final class AppSettingsStore: @unchecked Sendable {
    public static let shared = AppSettingsStore()

    private let userDefaultsKey = "com.antigravity.settings.v1"
    private let keychainService = "com.antigravity.settings"
    private let keychainAccount = "com.antigravity.inference.apikey"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var settings: AppSettings {
        load()
    }

    public func load() -> AppSettings {
        guard let data = defaults.data(forKey: userDefaultsKey) else {
            return AppSettings()
        }
        do {
            let decoder = JSONDecoder()
            return try decoder.decode(AppSettings.self, from: data)
        } catch {
            return AppSettings()
        }
    }

    public func save(_ settings: AppSettings) {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(settings)
            defaults.set(data, forKey: userDefaultsKey)
        } catch {
            // Keep existing defaults
        }
    }

    public func saveTheme(_ tokens: ThemeTokens) {
        var current = load()
        current.theme = tokens
        save(current)
    }

    public func saveWallpaper(_ wallpaper: WallpaperSettings) {
        var current = load()
        current.wallpaper = wallpaper
        save(current)
    }

    public func saveInference(_ inference: LLMInferenceSettings) {
        var current = load()
        current.inference = inference
        save(current)
    }

    public func saveBookmarkedWorkspaces(_ paths: [String]) {
        var current = load()
        current.bookmarkedWorkspacePaths = paths
        save(current)
    }

    public func addBookmarkedWorkspace(_ path: String) {
        var current = load()
        if !current.bookmarkedWorkspacePaths.contains(path) {
            current.bookmarkedWorkspacePaths.append(path)
            save(current)
        }
    }

    public func getApiKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public func saveApiKey(_ key: String?) throws {
        guard let key = key, !key.isEmpty else {
            try clearApiKey()
            var current = load()
            current.inference.hasCustomApiKey = false
            save(current)
            return
        }

        let keyData = Data(key.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]

        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecSuccess {
            let attributes: [String: Any] = [
                kSecValueData as String: keyData
            ]
            let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            if updateStatus != errSecSuccess {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(updateStatus))
            }
        } else {
            var attributes = query
            attributes[kSecValueData as String] = keyData
            let addStatus = SecItemAdd(attributes as CFDictionary, nil)
            if addStatus != errSecSuccess {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus))
            }
        }

        var current = load()
        current.inference.hasCustomApiKey = true
        save(current)
    }

    public func clearApiKey() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }
}
