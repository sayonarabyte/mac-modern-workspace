import SwiftUI
import Foundation
import AgentCore
import os

/// Observable theme manager that holds dynamic theme tokens and wallpaper settings.
/// Dispatches updates to SwiftUI via `@Environment(\.themeState)` and synchronizes with `PS2ThemeSnapshotCache`.
@Observable
@MainActor
public final class ThemeState {
    public static let shared = ThemeState()

    public var tokens: ThemeTokens {
        didSet {
            PS2ThemeSnapshotCache.update(with: tokens)
            scheduleDebouncedPersistence()
        }
    }

    public var wallpaper: WallpaperSettings {
        didSet {
            AppSettingsStore.shared.saveWallpaper(wallpaper)
        }
    }

    @ObservationIgnored
    private var debouncePersistenceTask: Task<Void, Never>?

    private init() {
        let saved = AppSettingsStore.shared.load()
        self.tokens = saved.theme
        self.wallpaper = saved.wallpaper
        PS2ThemeSnapshotCache.update(with: saved.theme)
    }

    /// Schedules a 300ms debounced persistence call to prevent disk thrashing during color picker sliding.
    private func scheduleDebouncedPersistence() {
        debouncePersistenceTask?.cancel()
        debouncePersistenceTask = Task { [tokens] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            AppSettingsStore.shared.saveTheme(tokens)
        }
    }

    /// Immediately restores factory theme tokens and wallpaper settings.
    public func resetToFactoryDefaults() {
        debouncePersistenceTask?.cancel()
        self.tokens = .defaultPS2
        self.wallpaper = .defaultNebula
        PS2ThemeSnapshotCache.update(with: .defaultPS2)
        AppSettingsStore.shared.saveTheme(.defaultPS2)
        AppSettingsStore.shared.saveWallpaper(.defaultNebula)
    }
}

public struct ThemeStateKey: EnvironmentKey {
    public static var defaultValue: ThemeState {
        MainActor.assumeIsolated {
            ThemeState.shared
        }
    }
}

public extension EnvironmentValues {
    var themeState: ThemeState {
        get { self[ThemeStateKey.self] }
        set { self[ThemeStateKey.self] = newValue }
    }
}
