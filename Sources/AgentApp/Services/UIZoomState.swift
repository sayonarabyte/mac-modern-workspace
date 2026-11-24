import SwiftUI

/// Observable application-wide zoom state supporting magnification across all text and UI views.
@Observable
@MainActor
public final class UIZoomState {
    public static let shared = UIZoomState()

    public var scale: CGFloat {
        didSet {
            UserDefaults.standard.set(Double(scale), forKey: "UIZoomScale")
        }
    }

    public var isHUDVisible: Bool = false
    private var hideHUDTask: Task<Void, Never>?

    public init() {
        let saved = UserDefaults.standard.double(forKey: "UIZoomScale")
        self.scale = saved >= 0.7 && saved <= 2.0 ? CGFloat(saved) : 1.0
    }

    public func fontSize(_ base: CGFloat) -> CGFloat {
        max(8, round(base * scale))
    }

    public func zoomIn() {
        scale = min(2.0, (round((scale + 0.1) * 10)) / 10.0)
        triggerHUD()
    }

    public func zoomOut() {
        scale = max(0.7, (round((scale - 0.1) * 10)) / 10.0)
        triggerHUD()
    }

    public func resetZoom() {
        scale = 1.0
        triggerHUD()
    }

    private func triggerHUD() {
        isHUDVisible = true
        hideHUDTask?.cancel()
        hideHUDTask = Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if !Task.isCancelled {
                withAnimation(.easeOut(duration: 0.25)) {
                    self.isHUDVisible = false
                }
            }
        }
    }
}

public struct UIZoomStateKey: EnvironmentKey {
    public static var defaultValue: UIZoomState {
        MainActor.assumeIsolated {
            UIZoomState.shared
        }
    }
}

extension EnvironmentValues {
    public var zoomState: UIZoomState {
        get { self[UIZoomStateKey.self] }
        set { self[UIZoomStateKey.self] = newValue }
    }
}
