// StatusMenu.swift
// The menu bar item: "Show windows" (the trigger that never depends on the keyboard), a few plain status
// lines for diagnosis, Re-arm triggers, Open Accessibility settings, Reveal log, Settings, and Quit. The icon
// turns into a warning when a trigger is down. The item can be removed (Settings: show menu bar icon off).
//
// Gotchas:
// - With the icon hidden, the menu is not reachable. Settings opens from macwindowhopper://settings or by
//   launching the app again (AppDelegate.applicationShouldHandleReopen).
// - The menu object is built once. setIconVisible attaches it to a new status item or removes the item.
// - The status lines are updated by the health check every 2 s and after each re-arm; they are not live.
// - "Open Accessibility settings" only opens the pane. Nothing in System Settings is changed.
// - Use SF Symbols for the icon so it adapts to light and dark menu bars.
// - "Secure input" reads Secure Event Input and its holder (SecureInput.swift). "Hotkey fallback" shows whether
//   the Carbon Option+Tab key that replaces the event tap under Secure Event Input registered. A taken key
//   (another app owns Option+Tab) is named as such and does not stop the menu.
// - "Diagnostics..." opens the Diagnostics window (DiagnosticsWindow.swift). It is the place for the live shortcut check;
//   the status lines above stay as they are.
// - "Report a problem..." opens the report window (ReportWindow.swift), above Diagnostics. It sends nothing by itself.
// - "Reveal log" shows the local trigger.log in Finder (TriggerLog.reveal). It never sends anything.

import AppKit
import Carbon

final class StatusMenu: NSObject {
    struct Actions {
        let showWindows: () -> Void
        let rearm: () -> Void
        let openAccessibilitySettings: () -> Void
        let openDiagnostics: () -> Void
        let openReport: () -> Void
        let openSettings: () -> Void
        let revealLog: () -> Void
    }

    private let actions: Actions
    /// The menu bar item, or nil while the icon is hidden in Settings.
    private var statusItem: NSStatusItem?
    private let menu = NSMenu()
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

    /// Shows or hides the menu bar item. Hiding removes it from the bar; showing puts it back with the same menu.
    func setIconVisible(_ visible: Bool) {
        if visible {
            guard statusItem == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.menu = menu
            statusItem = item
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    /// Updates the icon and the diagnostic lines. `optionTabStatus` is nil when Option+Tab was never attempted.
    /// `holdModifierName` names the hold key in the fallback line ("Option" or "Control").
    func update(
        accessibilityTrusted: Bool,
        tapActive: Bool,
        tapFailure: String?,
        hotKeyRegistered: Bool,
        optionTabStatus: OSStatus?,
        holdModifierName: String
    ) {
        let healthy = accessibilityTrusted && tapActive
        let symbol = healthy ? "rectangle.on.rectangle" : "exclamationmark.triangle"
        statusItem?.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: AppInfo.displayName)
        statusItem?.button?.toolTip = healthy ? AppInfo.displayName : "\(AppInfo.displayName): a trigger is down"

        accessibilityLine.title = "Accessibility: " + (accessibilityTrusted ? "granted" : "not granted")
        if tapActive {
            tapLine.title = "Event tap: active"
        } else {
            tapLine.title = "Event tap: inactive" + (tapFailure.map { " (\($0))" } ?? "")
        }
        hotKeyLine.title = "Open shortcut (Option+Shift+V): " + (hotKeyRegistered ? "registered" : "not registered")
        secureInputLine.title = SecureInput.statusText()
        fallbackLine.title = StatusMenu.fallbackText(optionTabStatus, holdKey: holdModifierName + "+Tab")
    }

    private static func fallbackText(_ status: OSStatus?, holdKey: String) -> String {
        guard let status else { return "Hotkey fallback: not registered yet" }
        if status == noErr { return "Hotkey fallback: active" }
        if status == OSStatus(eventHotKeyExistsErr) { return "Hotkey fallback: \(holdKey) taken by another app" }
        return "Hotkey fallback: \(holdKey) not registered (error \(status))"
    }

    private func buildMenu() {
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
        menu.addItem(item("Report a problem...", #selector(openReport)))
        menu.addItem(item("Diagnostics...", #selector(openDiagnostics)))
        menu.addItem(item("Reveal log", #selector(revealLog)))
        menu.addItem(item("Settings...", #selector(openSettings), key: ","))
        menu.addItem(item("Quit \(AppInfo.displayName)", #selector(quit), key: "q"))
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

    @objc private func openDiagnostics() {
        actions.openDiagnostics()
    }

    @objc private func openReport() {
        actions.openReport()
    }

    @objc private func openSettings() {
        actions.openSettings()
    }

    @objc private func revealLog() {
        actions.revealLog()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
