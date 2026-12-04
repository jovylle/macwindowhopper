// DiagnosticsSnapshot.swift
// The facts the Diagnostics window, `--diagnose` and the later "Report a problem" feature all read. The app fills it
// in from live state (DiagnosticsCollector.swift); Core only holds the values and turns them into findings and text
// (DiagnosticsVerdict.swift, DiagnosticsSummary.swift).
//
// Gotchas:
// - Core has no AppKit. Anything that needs AppKit, Carbon or Accessibility is read by the app and passed in as a
//   plain value. The app maps an OSStatus to a HotkeyState itself, because only the app knows the Carbon codes.
// - The snapshot holds no window titles and no window app names. The only app name it may hold is the Secure Event
//   Input holder. Keep it that way: the summary line is meant to be copied into bug reports.
// - rejectionCounts is keyed by RejectionReason.rawValue, so the text matches what `--list --all` prints.

/// What the Option+Tab or Option+Shift+V hotkey registration came to.
public enum HotkeyState: Equatable, Sendable {
    case registered
    /// Another app owns the key combination (the Carbon "already registered" error).
    case takenByAnotherApp
    /// Any other RegisterEventHotKey status.
    case failed(Int32)
    /// No registration was attempted (the diagnosing process does not run the triggers).
    case notAttempted
}

public struct DiagnosticsSnapshot: Equatable, Sendable {
    public let accessibilityGranted: Bool
    public let eventTapActive: Bool
    public let secureInputOn: Bool
    /// The app name of the Secure Event Input holder, "pid N" when that app is gone, or nil when unknown.
    public let secureInputHolder: String?
    public let optionTabHotkey: HotkeyState
    public let stickyHotkey: HotkeyState
    /// Option+Tab presses the event tap saw during a shortcut check.
    public let tapKeyCount: Int
    /// Option+Tab presses the Carbon hotkey fallback saw during a shortcut check.
    public let hotkeyKeyCount: Int
    /// Windows the switcher would list right now.
    public let listedWindows: Int
    /// Every window Accessibility returned.
    public let totalWindows: Int
    /// Rejection reason (RejectionReason.rawValue) to the number of windows it dropped. Reasons with no windows are absent.
    public let rejectionCounts: [String: Int]
    public let appVersion: String
    public let buildNumber: String
    public let osVersion: String
    public let architecture: String

    public init(
        accessibilityGranted: Bool = true,
        eventTapActive: Bool = true,
        secureInputOn: Bool = false,
        secureInputHolder: String? = nil,
        optionTabHotkey: HotkeyState = .registered,
        stickyHotkey: HotkeyState = .registered,
        tapKeyCount: Int = 0,
        hotkeyKeyCount: Int = 0,
        listedWindows: Int = 0,
        totalWindows: Int = 0,
        rejectionCounts: [String: Int] = [:],
        appVersion: String = "0.0.0",
        buildNumber: String = "0",
        osVersion: String = "0.0.0",
        architecture: String = "arm64"
    ) {
        self.accessibilityGranted = accessibilityGranted
        self.eventTapActive = eventTapActive
        self.secureInputOn = secureInputOn
        self.secureInputHolder = secureInputHolder
        self.optionTabHotkey = optionTabHotkey
        self.stickyHotkey = stickyHotkey
        self.tapKeyCount = tapKeyCount
        self.hotkeyKeyCount = hotkeyKeyCount
        self.listedWindows = listedWindows
        self.totalWindows = totalWindows
        self.rejectionCounts = rejectionCounts
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.osVersion = osVersion
        self.architecture = architecture
    }
}
