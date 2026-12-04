// WindowFilter.swift
// Decides which windows the switcher lists. Default rules: only windows on screen right now (what Mission
// Control shows: not on other Spaces, not minimized, not in hidden apps), on the screen under the pointer, normal
// windows only (layer 0, alpha above 0.01, at least 40 pt on each side), never our own windows, never system
// overlays. Settings (WindowFilterOptions, built from AppSettings) can include minimized and hidden windows, can
// drop full-screen windows, and can list every screen (ScreenScope.allScreens). An option that includes a window
// also exempts it from the on-screen-now rule, so the rule does not hide what the user asked for. `rejection`
// names the first rule that drops a window, and `listed` is built on it, so the list and the diagnostic reasons
// cannot drift apart.
//
// Gotchas:
// - System windows (WindowManager, Dock) are dropped silently. They must never decide whether the switcher
//   shows: a layer-19 WindowManager window was read as "Mission Control is open" and hid the UI.
// - Screen membership uses the window CENTER in Cocoa coordinates (bottom-left origin), so a window straddling
//   two displays belongs to the display that holds its center. A window whose center is on no screen is
//   rejected as wrong-screen in both scopes.
// - Screens are an array of Cocoa frames. A screen's index is its position in that array, and ListedWindow
//   .screenIndex refers to it. The app must pass the same array it maps those indexes back to.
// - pointerScreenIndex is the screen the switcher opens on. With .currentScreen only that screen counts; an
//   index outside the array means no screen counts. With .allScreens it is not used for membership.
// - Rule order only decides which reason is reported. Identity first (own, system, excluded), then state
//   (minimized, hidden, on screen now, full screen), then geometry (screen, layer, alpha, size).
// - "On screen now" is read by the app from CGWindowList's on-screen list. A window that list does not
//   contain must arrive with isOnScreenNow = false. A window with no CG layer must arrive with a layer the
//   filter rejects (the app uses Int.max), never 0, or it would be listed.
// - A minimized window is not in CGWindowList's on-screen list, so with includeMinimized the app must still
//   read its CG layer and alpha (not Int.max), or the layer rule drops it. WindowProvider reads all windows.
// - Full-screen windows (isFullscreen, from AXFullScreen) are listed by default; includeFullscreen = false drops them.
// - Pure value logic: no AppKit, no Accessibility. The app converts AX frames before calling this.

import CoreGraphics

/// One window as the app read it, with its frame in Cocoa coordinates (bottom-left origin).
public struct WindowCandidate: Equatable, Sendable {
    public let id: UInt32
    public let processID: Int32
    public let bundleID: String?
    public let title: String
    public let frame: CGRect
    public let layer: Int
    public let isMinimized: Bool
    public let isAppHidden: Bool
    /// True when CGWindowList's on-screen list contains this window right now.
    public let isOnScreenNow: Bool
    /// The CG window alpha, from 0 (invisible) to 1. 0 when the window has no CG entry.
    public let alpha: Double
    /// True when Accessibility reports the window as full screen (AXFullScreen).
    public let isFullscreen: Bool

    public init(
        id: UInt32,
        processID: Int32,
        bundleID: String?,
        title: String,
        frame: CGRect,
        layer: Int,
        isMinimized: Bool,
        isAppHidden: Bool,
        isOnScreenNow: Bool,
        alpha: Double,
        isFullscreen: Bool = false
    ) {
        self.id = id
        self.processID = processID
        self.bundleID = bundleID
        self.title = title
        self.frame = frame
        self.layer = layer
        self.isMinimized = isMinimized
        self.isAppHidden = isAppHidden
        self.isOnScreenNow = isOnScreenNow
        self.alpha = alpha
        self.isFullscreen = isFullscreen
    }
}

/// Which screens the switcher lists windows from. The raw values are stored in UserDefaults and in JSON; do not rename them.
public enum ScreenScope: String, Codable, CaseIterable, Equatable, Sendable {
    /// Only windows on the screen the switcher opens on (the screen under the pointer). This is the default.
    case currentScreen
    /// Windows on every screen. Each window is listed under the screen that holds its center.
    case allScreens
}

/// A window the switcher lists, with the index of its screen in the `screens` array the filter was given.
public struct ListedWindow: Equatable, Sendable {
    public let candidate: WindowCandidate
    public let screenIndex: Int

    public init(candidate: WindowCandidate, screenIndex: Int) {
        self.candidate = candidate
        self.screenIndex = screenIndex
    }
}

/// Settings for `WindowFilter`. Add a field here instead of a new function when a setting is added.
public struct WindowFilterOptions: Equatable, Sendable {
    /// A listed window needs alpha above this value.
    public static let defaultMinimumAlpha: Double = 0.01
    /// A listed window needs at least this width and height, in points.
    public static let defaultMinimumSide: CGFloat = 40

    public var screenScope: ScreenScope
    public var includeMinimized: Bool
    public var includeHidden: Bool
    /// When false, full-screen windows are dropped. True (listed) by default.
    public var includeFullscreen: Bool
    /// When true, a window must be on screen right now (not on another Space). A minimized window is exempt
    /// when includeMinimized is set, and a window of a hidden app is exempt when includeHidden is set.
    public var requireOnScreenNow: Bool
    public var minimumAlpha: Double
    public var minimumSide: CGFloat
    public var excludedBundleIDs: Set<String>

    /// The out-of-the-box behavior: on screen now, current screen, no minimized, no hidden, full screen listed,
    /// nothing excluded.
    public static let defaults = WindowFilterOptions(
        screenScope: .currentScreen,
        includeMinimized: false,
        includeHidden: false,
        includeFullscreen: true,
        requireOnScreenNow: true,
        minimumAlpha: WindowFilterOptions.defaultMinimumAlpha,
        minimumSide: WindowFilterOptions.defaultMinimumSide,
        excludedBundleIDs: []
    )

    public init(
        screenScope: ScreenScope = .currentScreen,
        includeMinimized: Bool = false,
        includeHidden: Bool = false,
        includeFullscreen: Bool = true,
        requireOnScreenNow: Bool = true,
        minimumAlpha: Double = WindowFilterOptions.defaultMinimumAlpha,
        minimumSide: CGFloat = WindowFilterOptions.defaultMinimumSide,
        excludedBundleIDs: Set<String> = []
    ) {
        self.screenScope = screenScope
        self.includeMinimized = includeMinimized
        self.includeHidden = includeHidden
        self.includeFullscreen = includeFullscreen
        self.requireOnScreenNow = requireOnScreenNow
        self.minimumAlpha = minimumAlpha
        self.minimumSide = minimumSide
        self.excludedBundleIDs = excludedBundleIDs
    }
}

/// The first rule that dropped a window. The raw values are printed by `MacWindowHopper --list --all` and
/// must not change.
public enum RejectionReason: String, Equatable, Sendable, CaseIterable {
    case ownWindow = "own-window"
    case systemApp = "system-app"
    case excludedApp = "excluded-app"
    case minimized = "minimized"
    case appHidden = "app-hidden"
    case notOnScreenNow = "not-on-screen-now"
    case fullscreen = "fullscreen"
    case wrongScreen = "wrong-screen"
    case layer = "layer"
    case alpha = "alpha"
    case tooSmall = "too-small"
}

public enum WindowFilter {
    /// Owners whose windows are never listed, whatever the options say.
    public static let systemBundleIDs: Set<String> = [
        "com.apple.WindowManager",
        "com.apple.dock",
        "com.apple.controlcenter",
        "com.apple.systemuiserver",
        "com.apple.notificationcenterui",
    ]

    /// Returns the windows the switcher may list, in the order they were given, each with its screen index.
    /// - Parameters:
    ///   - screens: every screen's Cocoa frame, in the app's screen order. `.currentScreen` looks only at
    ///     `pointerScreenIndex`; `.allScreens` looks at all of them.
    ///   - pointerScreenIndex: the index of the screen the switcher opens on (the one under the pointer).
    ///   - ownProcessID: this app's process ID; its own windows are never listed.
    public static func listed(
        _ windows: [WindowCandidate],
        screens: [CGRect],
        pointerScreenIndex: Int,
        ownProcessID: Int32,
        options: WindowFilterOptions = .defaults
    ) -> [ListedWindow] {
        windows.compactMap { window in
            guard rejection(
                for: window,
                screens: screens,
                pointerScreenIndex: pointerScreenIndex,
                ownProcessID: ownProcessID,
                options: options
            ) == nil,
                  let index = screenIndex(
                      of: window,
                      screens: screens,
                      pointerScreenIndex: pointerScreenIndex,
                      scope: options.screenScope
                  ) else {
                return nil
            }
            return ListedWindow(candidate: window, screenIndex: index)
        }
    }

    /// The first rule that drops the window, or nil when the window is listed.
    /// - Parameters: the same as `listed`.
    public static func rejection(
        for window: WindowCandidate,
        screens: [CGRect],
        pointerScreenIndex: Int,
        ownProcessID: Int32,
        options: WindowFilterOptions = .defaults
    ) -> RejectionReason? {
        if window.processID == ownProcessID { return .ownWindow }
        if let bundleID = window.bundleID {
            if systemBundleIDs.contains(bundleID) { return .systemApp }
            if options.excludedBundleIDs.contains(bundleID) { return .excludedApp }
        }
        if !options.includeMinimized, window.isMinimized { return .minimized }
        if !options.includeHidden, window.isAppHidden { return .appHidden }
        if options.requireOnScreenNow, !window.isOnScreenNow, !isExemptFromOnScreenRule(window, options) {
            return .notOnScreenNow
        }
        if !options.includeFullscreen, window.isFullscreen { return .fullscreen }
        if screenIndex(of: window, screens: screens, pointerScreenIndex: pointerScreenIndex, scope: options.screenScope) == nil {
            return .wrongScreen
        }
        if window.layer != 0 { return .layer }
        if !(window.alpha > options.minimumAlpha) { return .alpha }
        let size = window.frame.size
        guard size.width > 0, size.height > 0,
              size.width >= options.minimumSide, size.height >= options.minimumSide else {
            return .tooSmall
        }
        return nil
    }

    /// The index of the first screen whose frame contains the window's center, or nil when none does. Used for
    /// diagnostics, so every window can name its screen whatever the scope.
    public static func screenIndex(containing window: WindowCandidate, screens: [CGRect]) -> Int? {
        let center = center(of: window)
        return screens.firstIndex { $0.contains(center) }
    }

    /// A window the user asked to include (minimized or hidden-app) is not hidden by the on-screen-now rule.
    private static func isExemptFromOnScreenRule(_ window: WindowCandidate, _ options: WindowFilterOptions) -> Bool {
        (options.includeMinimized && window.isMinimized) || (options.includeHidden && window.isAppHidden)
    }

    /// The screen the window belongs to under `scope`, or nil when it is not on a screen the scope considers.
    private static func screenIndex(
        of window: WindowCandidate,
        screens: [CGRect],
        pointerScreenIndex: Int,
        scope: ScreenScope
    ) -> Int? {
        switch scope {
        case .currentScreen:
            guard screens.indices.contains(pointerScreenIndex),
                  screens[pointerScreenIndex].contains(center(of: window)) else {
                return nil
            }
            return pointerScreenIndex
        case .allScreens:
            return screenIndex(containing: window, screens: screens)
        }
    }

    private static func center(of window: WindowCandidate) -> CGPoint {
        CGPoint(x: window.frame.midX, y: window.frame.midY)
    }
}
