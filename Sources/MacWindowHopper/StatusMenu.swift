// StatusMenu.swift
// The menu bar item: "Show windows" (the trigger that never depends on the keyboard), a few plain status
// lines for diagnosis, Re-arm triggers, Open Accessibility settings, and Quit. The icon turns into a warning
// when a trigger is down.
//
// Gotchas:
// - The status lines are updated by the health check every 2 s and after each re-arm; they are not live.
// - "Open Accessibility settings" only opens the pane. Nothing in System Settings is changed.
// - Use SF Symbols for the icon so it adapts to light and dark menu bars.
// - "Secure input" reads Secure Event Input and its holder (SecureInput.swift). "Hotkey fallback" shows whether
//   the Carbon Option+Tab key that replaces the event tap under Secure Event Input registered. A taken key
//   (another app owns Option+Tab) is named as such and does not stop the menu.

import AppKit
import Carbon

final class StatusMenu: NSObject {
    struct Actions {
        let showWindows: () -> Void
        let rearm: () -> Void
        let openAccessibilitySettings: () -> Void
    }

    private let actions: Actions
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let accessibilityLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let tapLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let hotKeyLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let secureInputLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let fallbackLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    init(actions: Actions) {
        self.actions = actions
        super.init()
        buildMenu()
    }

    /// Updates the icon and the diagnostic lines. `optionTabStatus` is nil when Option+Tab was never attempted.
    func update(
        accessibilityTrusted: Bool,
        tapActive: Bool,
        tapFailure: String?,
        hotKeyRegistered: Bool,
        optionTabStatus: OSStatus?
    ) {
        let healthy = accessibilityTrusted && tapActive
        let symbol = healthy ? "rectangle.on.rectangle" : "exclamationmark.triangle"
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: AppInfo.displayName)
        statusItem.button?.toolTip = healthy ? AppInfo.displayName : "\(AppInfo.displayName): a trigger is down"

        accessibilityLine.title = "Accessibility: " + (accessibilityTrusted ? "granted" : "not granted")
        if tapActive {
            tapLine.title = "Event tap: active"
        } else {
            tapLine.title = "Event tap: inactive" + (tapFailure.map { " (\($0))" } ?? "")
        }
        hotKeyLine.title = "Open shortcut (Option+Shift+V): " + (hotKeyRegistered ? "registered" : "not registered")
        secureInputLine.title = SecureInput.statusText()
        fallbackLine.title = StatusMenu.fallbackText(optionTabStatus)
    }

    private static func fallbackText(_ status: OSStatus?) -> String {
        guard let status else { return "Hotkey fallback: not registered yet" }
        if status == noErr { return "Hotkey fallback: active" }
        if status == OSStatus(eventHotKeyExistsErr) { return "Hotkey fallback: Option+Tab taken by another app" }
        return "Hotkey fallback: Option+Tab not registered (error \(status))"
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.addItem(item("Show windows", #selector(showWindows)))
        menu.addItem(.separator())
        for line in [accessibilityLine, tapLine, hotKeyLine, secureInputLine, fallbackLine] {
            line.isEnabled = false
            menu.addItem(line)
        }
        menu.addItem(.separator())
        menu.addItem(item("Re-arm triggers", #selector(rearm)))
        menu.addItem(item("Open Accessibility settings", #selector(openAccessibilitySettings)))
        menu.addItem(.separator())
        menu.addItem(item("Quit \(AppInfo.displayName)", #selector(quit), key: "q"))
        statusItem.menu = menu
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
        menuItem.target = self
        return menuItem
    }

    @objc private func showWindows() {
        actions.showWindows()
    }

    @objc private func rearm() {
        actions.rearm()
    }

    @objc private func openAccessibilitySettings() {
        actions.openAccessibilitySettings()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
