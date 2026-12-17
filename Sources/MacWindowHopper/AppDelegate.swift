// AppDelegate.swift
// Wires the app together: starts the triggers (event tap, hotkey, URL scheme, CLI, menu bar item), asks for
// Accessibility on launch, and re-arms the triggers after sleep and display changes. Trigger events and errors go
// to the local trigger.log through TriggerLog.
//
// Gotchas:
// - AXIsProcessTrustedWithOptions with the prompt flag is called once on launch. Without the grant the
//   hotkey, menu and URL triggers still open the switcher; the window list is empty and the icon warns.
// - Re-arm means: rebuild the event tap and re-register every hotkey (Option+Shift+V and the Option+Tab
//   fallback). Both are needed after wake, because a tap can look enabled while macOS has stopped delivering
//   events to it.
// - The hold session's own Option+key hotkeys are added and removed by the controller's session callback, so
//   they are wired here once and never registered directly.
// - The first launch ever opens Settings once (mwh.firstRunShown), because the menu bar item is easy to miss.
// - When Accessibility is granted while the app runs, the app relaunches itself once (relaunchIfGrantArrived):
//   a process that gained trust mid-run can read incomplete window lists until it restarts.
// - The URL scheme is macwindowhopper://switch (host "switch"), macwindowhopper://settings (host "settings"),
//   macwindowhopper://diagnostics (host "diagnostics") and macwindowhopper://report (host "report"). Other URLs are ignored.
// - The report window reads its endpoint from Info.plist once, when it is first made (ReportConfig.swift). Nothing is sent
//   until the user presses Send in it.
// - One TriggerStats object is shared by the controller, the event tap, the hotkey trigger and the Diagnostics window.
//   The window's "Test Option+Tab" box sets its isChecking flag; while it is set, Option+Tab only counts.
// - Settings changes reach the triggers through one Combine sink on the store. It sets the hold key on the event
//   tap, re-registers the hotkeys when the hold key changes, and shows or hides the menu bar item. The sink runs
//   once at launch with the stored values.
// - Reopening the app (launching it again, which the hidden menu bar icon relies on) opens Settings.
// - `MacWindowHopper switch` (SwitchCommand) posts a distributed notification that this delegate observes. It opens
//   the sticky switcher like the URL scheme; the handler hops to the main queue before touching the UI.

import AppKit
import ApplicationServices
import Combine
import MacWindowHopperCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsStore(defaults: .standard)
    private let arrangement = ArrangementStore(defaults: .standard)
    private let triggerStats = TriggerStats()
    private lazy var controller = SwitcherController(settings: settings, checks: triggerStats, arrangement: arrangement)
    private lazy var settingsWindow = SettingsWindowController(store: settings, arrangement: arrangement)
    private lazy var diagnosticsWindow = DiagnosticsWindowController(
        stats: triggerStats,
        snapshot: { [weak self] in self?.diagnosticsSnapshot() ?? DiagnosticsSnapshot() },
        rearm: { [weak self] in self?.rearmTriggers(reason: "diagnostics window") },
        openAccessibility: { [weak self] in self?.openAccessibilitySettings() }
    )
    private lazy var reportWindow = ReportWindowController(
        config: ReportConfig(info: Bundle.main.infoDictionary),
        defaults: .standard,
        snapshot: { [weak self] in self?.diagnosticsSnapshot() ?? DiagnosticsSnapshot() }
    )
    private var settingsSink: AnyCancellable?
    private lazy var eventTap = EventTapTrigger(input: controller, stats: triggerStats)
    private lazy var hotKey = HotKeyTrigger(
        onSticky: { [weak self] in self?.controller.openSticky() },
        onHoldTab: { [weak self] shift in self?.controller.holdTab(shift: shift) },
        onHoldCommand: { [weak self] command in self?.controller.holdCommand(command) },
        stats: triggerStats
    )
    private lazy var statusMenu = StatusMenu(actions: StatusMenu.Actions(
        showWindows: { [weak self] in
            TriggerLog.record("menu trigger", "Show windows")
            self?.controller.openSticky()
        },
        rearm: { [weak self] in self?.rearmTriggers(reason: "menu") },
        openAccessibilitySettings: { [weak self] in self?.openAccessibilitySettings() },
        openDiagnostics: { [weak self] in self?.openDiagnostics() },
        openReport: { [weak self] in self?.openReport() },
        openSettings: { [weak self] in self?.openSettings() },
        revealLog: { TriggerLog.reveal() }
    ))

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)

        eventTap.onChange = { [weak self] in self?.refreshStatus() }
        controller.onHoldSessionChanged = { [weak self] enabled, letters in
            self?.hotKey.setHoldKeysEnabled(enabled, letters: letters)
        }
        settingsSink = settings.$settings.sink { [weak self] value in
            self?.applySettings(value)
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
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(cliSwitchRequested),
            name: SwitchCommand.notificationName,
            object: nil
        )
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let trust = AXIsProcessTrusted() ? "granted" : "not granted"
        TriggerLog.record("app launched", "version \(version); Accessibility \(trust)")
        refreshStatus()
        showSettingsOnFirstRun()
    }

    /// The menu bar item is easy to miss, so the very first launch opens Settings once. Later launches stay quiet.
    private func showSettingsOnFirstRun() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: SettingsKey.firstRunShown) else { return }
        defaults.set(true, forKey: SettingsKey.firstRunShown)
        openSettings()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == AppInfo.urlScheme {
            TriggerLog.record("url trigger", url.host ?? "unknown")
            switch url.host {
            case "switch": controller.openSticky()
            case "settings": openSettings()
            case "diagnostics": openDiagnostics()
            case "report": openReport()
            default: break
            }
        }
    }

    /// Launching the app again (the way back to Settings when the menu bar icon is hidden) opens Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    func openSettings() {
        settingsWindow.show()
    }

    func openDiagnostics() {
        diagnosticsWindow.show()
    }

    func openReport() {
        reportWindow.show()
    }

    /// The live snapshot the Diagnostics window reads once a second. Reads only; nothing is changed.
    private func diagnosticsSnapshot() -> DiagnosticsSnapshot {
        DiagnosticsCollector.snapshot(
            eventTapActive: eventTap.isActive,
            optionTabStatus: hotKey.optionTabStatus,
            stickyStatus: hotKey.stickyStatus,
            checks: triggerStats,
            filterOptions: settings.current.filterOptions
        )
    }

    /// Applies the settings that the triggers and the menu bar item hold. Called on every change.
    private func applySettings(_ value: AppSettings) {
        eventTap.holdModifier = value.holdModifier
        hotKey.setHoldModifier(value.holdModifier)
        statusMenu.setIconVisible(value.showMenuBarIcon)
        refreshStatus()
    }

    /// Rebuilds the event tap and re-registers the hotkey, then refreshes the menu bar status. `reason` goes in the
    /// trigger log (menu, diagnostics window, wake, display change).
    func rearmTriggers(reason: String) {
        TriggerLog.record("re-arm triggers", reason)
        eventTap.rebuild()
        hotKey.register()
        refreshStatus()
    }

    /// Whether Accessibility was already granted when this process started.
    private let trustedAtLaunch = AXIsProcessTrusted()
    private var relaunching = false

    /// macOS can hand a process incomplete Accessibility data (some apps' windows missing) when the grant arrives
    /// while it is running. A fresh process reads everything, so the app starts itself again once, only for this case.
    private func relaunchIfGrantArrived() {
        guard !trustedAtLaunch, !relaunching, AXIsProcessTrusted() else { return }
        relaunching = true
        let bundlePath = Bundle.main.bundlePath
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", "sleep 1; /usr/bin/open -n \"$0\"", bundlePath]
        do {
            try helper.run()
            TriggerLog.record("accessibility granted while running", "relaunching the app")
            NSApp.terminate(nil)
        } catch {
            relaunching = false
        }
    }

    private func refreshStatus() {
        relaunchIfGrantArrived()
        statusMenu.update(
            accessibilityTrusted: AXIsProcessTrusted(),
            tapActive: eventTap.isActive,
            tapFailure: eventTap.lastFailure,
            hotKeyRegistered: hotKey.stickyRegistered,
            optionTabStatus: hotKey.optionTabStatus,
            holdModifierName: settings.current.holdModifier.displayName
        )
    }

    func openAccessibilitySettings() {
        // Opens the pane only. Nothing is changed in System Settings.
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func systemDidWake() {
        rearmTriggers(reason: "wake")
    }

    @objc private func screensDidChange() {
        rearmTriggers(reason: "display change")
    }

    @objc private func cliSwitchRequested(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            TriggerLog.record("cli trigger", "switch")
            self?.controller.openSticky()
        }
    }
}
