// WindowFilter.swift
// Decides which windows the switcher lists. Default rules: only windows on the current screen, not
// minimized, not hidden (their app is not hidden), normal windows only (layer 0, non-zero size), never our
// own windows, never system overlays. The options struct carries the settings a later version can change;
// the app uses only the defaults today.
//
// Gotchas:
// - System windows (WindowManager, Dock) are dropped silently. They must never decide whether the switcher
//   shows: a layer-19 WindowManager window was read as "Mission Control is open" and hid the UI.
// - Screen membership uses the window CENTER in Cocoa coordinates (bottom-left origin), so a window
//   straddling two displays belongs to the display that holds its center.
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

    public init(
        id: UInt32,
        processID: Int32,
        bundleID: String?,
        title: String,
        frame: CGRect,
        layer: Int,
        isMinimized: Bool,
        isAppHidden: Bool
    ) {
        self.id = id
        self.processID = processID
        self.bundleID = bundleID
        self.title = title
        self.frame = frame
        self.layer = layer
        self.isMinimized = isMinimized
        self.isAppHidden = isAppHidden
    }
}

public enum ScreenScope: Equatable, Sendable {
    /// Only windows on the screen the switcher opens on. This is the default.
    case currentScreen
}

/// Settings for `WindowFilter`. Add a field here instead of a new function when a setting is added.
public struct WindowFilterOptions: Equatable, Sendable {
    public var screenScope: ScreenScope
    public var includeMinimized: Bool
    public var includeHidden: Bool
    public var excludedBundleIDs: Set<String>

    /// The out-of-the-box behavior: current screen, no minimized, no hidden, nothing excluded.
    public static let defaults = WindowFilterOptions(
        screenScope: .currentScreen,
        includeMinimized: false,
        includeHidden: false,
        excludedBundleIDs: []
    )

    public init(
        screenScope: ScreenScope = .currentScreen,
        includeMinimized: Bool = false,
        includeHidden: Bool = false,
        excludedBundleIDs: Set<String> = []
    ) {
        self.screenScope = screenScope
        self.includeMinimized = includeMinimized
        self.includeHidden = includeHidden
        self.excludedBundleIDs = excludedBundleIDs
    }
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

    /// Returns the windows the switcher may list, in the order they were given.
    /// - Parameters:
    ///   - screenFrame: the Cocoa frame of the screen the switcher opens on.
    ///   - ownProcessID: this app's process ID; its own windows are never listed.
    public static func listed(
        _ windows: [WindowCandidate],
        onScreen screenFrame: CGRect,
        ownProcessID: Int32,
        options: WindowFilterOptions = .defaults
    ) -> [WindowCandidate] {
        windows.filter { window in
            guard window.processID != ownProcessID else { return false }
            guard window.layer == 0 else { return false }
            guard window.frame.width > 0, window.frame.height > 0 else { return false }
            if let bundleID = window.bundleID {
                guard !systemBundleIDs.contains(bundleID) else { return false }
                guard !options.excludedBundleIDs.contains(bundleID) else { return false }
            }
            guard options.includeMinimized || !window.isMinimized else { return false }
            guard options.includeHidden || !window.isAppHidden else { return false }
            return isOnScreen(window, screenFrame: screenFrame, scope: options.screenScope)
        }
    }

    private static func isOnScreen(_ window: WindowCandidate, screenFrame: CGRect, scope: ScreenScope) -> Bool {
        switch scope {
        case .currentScreen:
            let center = CGPoint(x: window.frame.midX, y: window.frame.midY)
            return screenFrame.contains(center)
        }
    }
}
