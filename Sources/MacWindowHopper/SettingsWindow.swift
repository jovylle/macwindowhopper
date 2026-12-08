// SettingsWindow.swift
// The Settings window: a titled, closable NSWindow that hosts SettingsView (SwiftUI) at a fixed width and a fixed
// height (capped at the screen height). One window is made the first time and then shown again. It is not released
// on close.
//
// Gotchas:
// - The window height is SettingsView.height, not the height of the content. Tall tabs scroll inside the window, so
//   the window never grows taller than the screen.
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
            contentRect: NSRect(x: 0, y: 0, width: SettingsView.width, height: windowHeight),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "\(AppInfo.displayName) Settings"
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.setContentSize(NSSize(width: SettingsView.width, height: windowHeight))
        window.center()
        return window
    }

    /// The tab height, or less when the screen is shorter, so the window never runs off the top or bottom.
    private var windowHeight: CGFloat {
        let screenHeight = NSScreen.main?.visibleFrame.height ?? SettingsView.height
        return min(SettingsView.height, screenHeight - 40)
    }
}
