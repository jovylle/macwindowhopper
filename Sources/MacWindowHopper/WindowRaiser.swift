// WindowRaiser.swift
// Brings one window forward: sets AXFrontmost on its app, un-minimizes it if needed, raises it, and then
// activates the app. Runs on the main thread.
//
// Gotchas:
// - AXRaise alone does not always move focus to the owning app, so the app is activated too.
// - Order matters: AXFrontmost can raise the app's other windows, so it runs first and AXRaise on the
//   target comes after it, leaving the target on top.
// - A minimized window must be un-minimized (AXMinimized = false) before AXRaise has any effect.
// - activate(options:) is deprecated on macOS 14+, so the newer activate() is used there.
// - The AX element is the one captured at listing time. If the window has closed since, the calls fail
//   silently and the switcher simply does nothing for that tile.

import AppKit

enum WindowRaiser {
    static func raise(_ window: SwitchableWindow) {
        let pid = window.candidate.processID
        let appElement = AXUIElementCreateApplication(pid)
        _ = AXUIElementSetMessagingTimeout(appElement, WindowProvider.messagingTimeout)
        _ = AXUIElementSetAttributeValue(appElement, "AXFrontmost" as CFString, kCFBooleanTrue)

        if window.candidate.isMinimized {
            _ = AXUIElementSetAttributeValue(window.element, "AXMinimized" as CFString, kCFBooleanFalse)
        }
        _ = AXUIElementSetAttributeValue(window.element, "AXMain" as CFString, kCFBooleanTrue)
        _ = AXUIElementPerformAction(window.element, "AXRaise" as CFString)

        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        if #available(macOS 14.0, *) {
            app.activate()
        } else {
            app.activate(options: [.activateIgnoringOtherApps])
        }
    }
}
