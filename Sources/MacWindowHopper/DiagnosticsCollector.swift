// DiagnosticsCollector.swift
// Builds a DiagnosticsSnapshot from the live state: Accessibility, the event tap, Secure Event Input, the two hotkey
// registrations, the shortcut-check counts, the window listing, and the bundle and system facts. Core turns the
// snapshot into findings and text. This file only reads the system and passes plain values in.
//
// Gotchas:
// - WindowProvider.snapshot walks every app's windows over Accessibility on the calling thread. An unresponsive app
//   costs up to 0.2 s per element. The Diagnostics window calls this once a second, so one slow app can make it lag.
// - Rejection counts use WindowFilter.rejection, the same rule the switcher uses, with the user's filter settings and
//   the screen under the pointer. There is no second copy of the rules here.
// - Carbon status codes are mapped to HotkeyState here. eventHotKeyExistsErr means another app owns the keys. Other
//   codes stay as numbers. Core never sees a Carbon constant.
// - The architecture is the one this binary was built for (arm64 or x86_64). Under Rosetta it is still x86_64.
// - The caller decides what the event tap and hotkey values are. `--diagnose` runs without the triggers, so it passes
//   them as not running, and the report says so (DiagnoseCommand.swift).

import AppKit
import ApplicationServices
import Carbon
import MacWindowHopperCore

enum DiagnosticsCollector {
    /// The live snapshot. `optionTabStatus` and `stickyStatus` are the RegisterEventHotKey statuses (nil when never
    /// attempted). `checks` holds the shortcut-check counts. `filterOptions` are the user's listing settings.
    static func snapshot(
        eventTapActive: Bool,
        optionTabStatus: OSStatus?,
        stickyStatus: OSStatus?,
        checks: TriggerStats,
        filterOptions: WindowFilterOptions
    ) -> DiagnosticsSnapshot {
        let secure = SecureInput.reading()
        let windows = WindowProvider.snapshot()
        let listing = listingCounts(windows: windows, options: filterOptions)
        let info = Bundle.main.infoDictionary
        let os = ProcessInfo.processInfo.operatingSystemVersion

        return DiagnosticsSnapshot(
            accessibilityGranted: AXIsProcessTrusted(),
            eventTapActive: eventTapActive,
            secureInputOn: secure.isOn,
            secureInputHolder: secure.holder,
            optionTabHotkey: hotkeyState(optionTabStatus),
            stickyHotkey: hotkeyState(stickyStatus),
            tapKeyCount: checks.keyListenerCount,
            hotkeyKeyCount: checks.hotkeyCount,
            listedWindows: listing.listed,
            totalWindows: windows.count,
            rejectionCounts: listing.counts,
            appVersion: info?["CFBundleShortVersionString"] as? String ?? "unknown",
            buildNumber: info?["CFBundleVersion"] as? String ?? "unknown",
            osVersion: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
            architecture: architecture
        )
    }

    /// Maps a RegisterEventHotKey status to the Core state.
    static func hotkeyState(_ status: OSStatus?) -> HotkeyState {
        guard let status else { return .notAttempted }
        if status == noErr { return .registered }
        if status == OSStatus(eventHotKeyExistsErr) { return .takenByAnotherApp }
        return .failed(status)
    }

    /// How many windows the switcher would list, and how many were dropped by each rejection reason.
    private static func listingCounts(
        windows: [SwitchableWindow],
        options: WindowFilterOptions
    ) -> (listed: Int, counts: [String: Int]) {
        let screens = NSScreen.screens
        let frames = screens.map(\.frame)
        let pointer = WindowProvider.screenUnderPointer()
        let pointerIndex = pointer.flatMap { screen in screens.firstIndex(where: { $0 === screen }) } ?? -1
        var listed = 0
        var counts: [String: Int] = [:]
        for window in windows {
            let reason = WindowFilter.rejection(
                for: window.candidate,
                screens: frames,
                pointerScreenIndex: pointerIndex,
                ownProcessID: WindowProvider.ownProcessID,
                options: options
            )
            if let reason {
                counts[reason.rawValue, default: 0] += 1
            } else {
                listed += 1
            }
        }
        return (listed, counts)
    }

    private static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }
}
