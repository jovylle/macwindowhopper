// SettingsWindow.swift
// The Settings window: a titled, closable NSWindow that hosts SettingsView (SwiftUI) at a fixed width. One window
// is made the first time and then shown again. It is not released on close.
//
// Gotchas:
// - The app is an accessory app with no Dock icon. The window activates the app before it orders front, or it
//   would open behind the app the user is in.
// - Launch at login is copied from SMAppService each time the window is shown, so the toggle matches System
//   Settings even after a change made there.
// - The window keeps the system look. The Theme setting changes only the switcher panel.

import AppKit
import MacWindowHopperCore
import SwiftUI

final class SettingsWindowController {
    private let store: SettingsStore
    private let arrangement: ArrangementStore
    private var window: NSWindow?

    init(store: SettingsStore, arrangement: ArrangementStore) {
        self.store = store
        self.arrangement = arrangement
    }

    /// Shows the window, creating it the first time, and brings it to the front.
    func show() {
        store.update { $0.launchAtLogin = LoginItem.isEnabled }
        let window = self.window ?? makeWindow()
        self.window = window
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let view = SettingsView(store: store, arrangement: arrangement) { RunningApps.choices(excluding: $0) }
        let hosting = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: SettingsView.width, height: 600),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "\(AppInfo.displayName) Settings"
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        let height = hosting.fittingSize.height
        window.setContentSize(NSSize(width: SettingsView.width, height: height > 0 ? ceil(height) : 600))
        window.center()
        return window
    }
}
