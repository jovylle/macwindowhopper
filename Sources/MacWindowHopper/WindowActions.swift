// WindowActions.swift
// The two actions a switcher row can take: close its window (press the window's AX close button) and quit its
// app (NSRunningApplication.terminate). Neither asks for confirmation: an app decides for itself whether to
// prompt about unsaved changes.
//
// Gotchas:
// - A window with no close button (some panels and sheets) cannot be closed this way. closeWindow returns
//   false, and the controller shows "This window cannot be closed".
// - terminate() asks the app to quit, so the app may still be running when this returns. forceTerminate is never
//   used. The controller re-reads the windows 150 ms later to show what is left.
// - The close button is read through AXRead.element, which sets the same messaging timeout as the listing.
// - Runs on the main thread, like the rest of the Accessibility calls.

import AppKit
import ApplicationServices

enum WindowActions {
    /// Presses the window's close button. Returns false when the window has no close button or the press fails.
    static func closeWindow(_ window: SwitchableWindow) -> Bool {
        guard let button = AXRead.element(window.element, "AXCloseButton") else { return false }
        return AXUIElementPerformAction(button, "AXPress" as CFString) == .success
    }

    /// Asks the window's app to quit. Returns false when the app is not running or the request is refused.
    static func quitApp(_ window: SwitchableWindow) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: window.candidate.processID) else { return false }
        return app.terminate()
    }
}
