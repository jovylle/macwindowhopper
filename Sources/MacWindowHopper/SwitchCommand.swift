// SwitchCommand.swift
// The `MacWindowHopper switch` console command: a small CLI that opens the switcher in the running app, for
// Shortcuts, scripts and other launchers. When a copy of the app is running it posts a distributed notification to
// it; when none is running it opens macwindowhopper://switch, which launches the app and delivers the link.
//
// Gotchas:
// - main.swift calls run() before NSApplication starts, so the command never creates its own UI or triggers.
// - A copy running as a bare SwiftPM binary has no bundle identifier, so the running check misses it and the URL
//   fallback opens the installed or last-run .app instead.
// - The distributed notification needs no Accessibility or other permission. Any local process can post it; it only
//   opens the switcher, like the URL scheme.
// - The notification name must match the observer in AppDelegate.
// - Prints one line to stderr and returns 1 when the URL scheme has no handler (the app was never opened or
//   installed).

import AppKit
import Foundation

enum SwitchCommand {
    static let notificationName = Notification.Name("\(AppInfo.bundleIdentifier).switch")

    static func run() -> Int32 {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: AppInfo.bundleIdentifier)
            .contains { $0.processIdentifier != selfPID }
        if running {
            DistributedNotificationCenter.default().postNotificationName(
                notificationName,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            return 0
        }
        guard let url = URL(string: "\(AppInfo.urlScheme)://switch") else {
            return 1
        }
        if NSWorkspace.shared.open(url) {
            return 0
        }
        let message = "MacWindowHopper switch: the app is not running and \(AppInfo.urlScheme):// has no handler. "
            + "Open \(AppInfo.displayName).app once first.\n"
        FileHandle.standardError.write(Data(message.utf8))
        return 1
    }
}
