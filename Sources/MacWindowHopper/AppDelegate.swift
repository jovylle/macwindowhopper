// AppDelegate.swift
// Wires the app together: starts the triggers (event tap, hotkey, URL scheme, menu bar item), asks for
// Accessibility on launch, and re-arms the triggers after sleep and display changes.
//
// Gotchas:
// - AXIsProcessTrustedWithOptions with the prompt flag is called once on launch. Without the grant the
//   hotkey, menu and URL triggers still open the switcher; the window list is empty and the icon warns.
// - Re-arm means: rebuild the event tap and re-register every hotkey (Option+Shift+V and the Option+Tab
//   fallback). Both are needed after wake, because a tap can look enabled while macOS has stopped delivering
//   events to it.
// - The hold session's own Option+key hotkeys are added and removed by the controller's session callback, so
//   they are wired here once and never registered directly.
// - The URL scheme is macwindowhopper://switch (host "switch"). Other URLs are ignored.

import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = SwitcherController()
    private lazy var eventTap = EventTapTrigger(input: controller)
    private lazy var hotKey = HotKeyTrigger(
        onSticky: { [weak self] in self?.controller.openSticky() },
        onHoldTab: { [weak self] shift in self?.controller.holdTab(shift: shift) },
        onHoldCommand: { [weak self] command in self?.controller.holdCommand(command) }
    )
    private lazy var statusMenu = StatusMenu(actions: StatusMenu.Actions(
        showWindows: { [weak self] in self?.controller.openSticky() },
        rearm: { [weak self] in self?.rearmTriggers() },
        openAccessibilitySettings: { [weak self] in self?.openAccessibilitySettings() }
    ))

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)

        eventTap.onChange = { [weak self] in self?.refreshStatus() }
        controller.onHoldSessionChanged = { [weak self] enabled, letters in
            self?.hotKey.setHoldKeysEnabled(enabled, letters: letters)
        }
        eventTap.start()
        hotKey.register()

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        refreshStatus()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == AppInfo.urlScheme && url.host == "switch" {
            controller.openSticky()
        }
    }

    /// Rebuilds the event tap and re-registers the hotkey, then refreshes the menu bar status.
    func rearmTriggers() {
        eventTap.rebuild()
        hotKey.register()
        refreshStatus()
    }

    private func refreshStatus() {
        statusMenu.update(
            accessibilityTrusted: AXIsProcessTrusted(),
            tapActive: eventTap.isActive,
            tapFailure: eventTap.lastFailure,
            hotKeyRegistered: hotKey.stickyRegistered,
            optionTabStatus: hotKey.optionTabStatus
        )
    }

    private func openAccessibilitySettings() {
        // Opens the pane only. Nothing is changed in System Settings.
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func systemDidWake() {
        rearmTriggers()
    }

    @objc private func screensDidChange() {
        rearmTriggers()
    }
}
