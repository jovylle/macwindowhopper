// Settings.swift
// Where the settings live. Every UserDefaults key (all prefixed "mwh.") is defined in SettingsKey here, and
// SettingsStore is the one place that reads and writes an AppSettings. Also the platform side of the settings:
// the hold modifier as CGEventFlags and Carbon bits, the panel's appearance, and launch at login (SMAppService).
//
// Gotchas:
// - Writes go to UserDefaults on every real change. Reads happen once, when the store is made (launch).
// - SettingsStore is an ObservableObject. The switcher does not watch it: SwitcherController copies the settings
//   at the start of each session. Only the trigger registration and the menu bar icon react to changes.
// - Main thread only. The store is used by AppKit and SwiftUI code.
// - Launch at login is decided by SMAppService.mainApp.status, not by UserDefaults. The settings window copies the
//   real status into the store when it opens, so a change made in System Settings is picked up.
// - A stored value of the wrong type reads as its default. Typed accessors do the check, so no cast can crash.
// - The store takes nil for "no storage" (the render demo uses it), so the demo never reads the real preferences.
// - ArrangementStore holds the custom window order (ADR 0005). It is not in AppSettings: it is state. It reads once
//   at launch and writes only when the arrangement changes. A stored value that does not decode is an empty order.
// - Both stores are main thread only.

import AppKit
import Carbon
import CoreGraphics
import Foundation
import MacWindowHopperCore
import ServiceManagement

/// Every UserDefaults key the app uses. Keys are prefixed "mwh." and must not be renamed once shipped.
enum SettingsKey {
    static let launchAtLogin = "mwh.launchAtLogin"
    static let firstRunShown = "mwh.firstRunShown"
    static let showMenuBarIcon = "mwh.showMenuBarIcon"
    static let includeMinimized = "mwh.includeMinimized"
    static let includeHidden = "mwh.includeHidden"
    static let includeFullscreen = "mwh.includeFullscreen"
    static let screenScope = "mwh.screenScope"
    static let excludedBundleIDs = "mwh.excludedBundleIDs"
    static let order = "mwh.order"
    static let viewStyle = "mwh.viewStyle"
    static let showDelayMilliseconds = "mwh.showDelayMilliseconds"
    static let holdModifier = "mwh.holdModifier"
    static let lookPreset = "mwh.lookPreset"
    static let theme = "mwh.theme"
    static let density = "mwh.density"
    static let showPositionGlyph = "mwh.showPositionGlyph"
    static let showAppName = "mwh.showAppName"
    static let showHeader = "mwh.showHeader"
    static let showHintLetters = "mwh.showHintLetters"
    static let showAppIcon = "mwh.showAppIcon"
    static let showScreenChip = "mwh.showScreenChip"
    static let showKeyHints = "mwh.showKeyHints"
    /// The email the "Report a problem" form remembers (ReportModel.swift). It is not a setting.
    static let reportEmail = "mwh.reportEmail"
    /// The custom window order's slots (ArrangementStore). State, not a setting: it is not part of AppSettings.
    static let customArrangement = "mwh.customArrangement"
}

final class SettingsStore: ObservableObject {
    @Published private(set) var settings: AppSettings
    private let defaults: UserDefaults?

    /// `defaults` nil means no storage: the store holds the defaults and never writes.
    init(defaults: UserDefaults?) {
        self.defaults = defaults
        self.settings = defaults.map(SettingsStore.read) ?? .defaults
    }

    /// The settings right now. SwitcherController reads this at the start of each session.
    var current: AppSettings {
        settings
    }

    /// Applies `change` to a copy, publishes the result, and writes it to UserDefaults when it differs.
    func update(_ change: (inout AppSettings) -> Void) {
        var next = settings
        change(&next)
        guard next != settings else { return }
        settings = next
        if let defaults {
            SettingsStore.write(next, to: defaults)
        }
    }

    /// Builds the settings from UserDefaults. Each value falls back to its default on a missing or wrong type.
    static func read(_ defaults: UserDefaults) -> AppSettings {
        let fallback = AppSettings.defaults
        let excluded = (defaults.array(forKey: SettingsKey.excludedBundleIDs) as? [String]) ?? []
        return AppSettings(
            launchAtLogin: bool(SettingsKey.launchAtLogin, defaults) ?? fallback.launchAtLogin,
            showMenuBarIcon: bool(SettingsKey.showMenuBarIcon, defaults) ?? fallback.showMenuBarIcon,
            includeMinimized: bool(SettingsKey.includeMinimized, defaults) ?? fallback.includeMinimized,
            includeHidden: bool(SettingsKey.includeHidden, defaults) ?? fallback.includeHidden,
            includeFullscreen: bool(SettingsKey.includeFullscreen, defaults) ?? fallback.includeFullscreen,
            screenScope: rawValue(SettingsKey.screenScope, defaults) ?? fallback.screenScope,
            excludedBundleIDs: Set(excluded),
            order: rawValue(SettingsKey.order, defaults) ?? fallback.order,
            viewStyle: rawValue(SettingsKey.viewStyle, defaults) ?? fallback.viewStyle,
            showDelayMilliseconds: (defaults.object(forKey: SettingsKey.showDelayMilliseconds) as? Int)
                ?? fallback.showDelayMilliseconds,
            holdModifier: rawValue(SettingsKey.holdModifier, defaults) ?? fallback.holdModifier,
            lookPreset: rawValue(SettingsKey.lookPreset, defaults) ?? fallback.lookPreset,
            theme: rawValue(SettingsKey.theme, defaults) ?? fallback.theme,
            density: rawValue(SettingsKey.density, defaults) ?? fallback.density,
            showPositionGlyph: bool(SettingsKey.showPositionGlyph, defaults) ?? fallback.showPositionGlyph,
            showAppName: bool(SettingsKey.showAppName, defaults) ?? fallback.showAppName,
            showHeader: bool(SettingsKey.showHeader, defaults) ?? fallback.showHeader,
            showHintLetters: bool(SettingsKey.showHintLetters, defaults) ?? fallback.showHintLetters,
            showAppIcon: bool(SettingsKey.showAppIcon, defaults) ?? fallback.showAppIcon,
            showScreenChip: bool(SettingsKey.showScreenChip, defaults) ?? fallback.showScreenChip,
            showKeyHints: bool(SettingsKey.showKeyHints, defaults) ?? fallback.showKeyHints
        )
    }

    static func write(_ settings: AppSettings, to defaults: UserDefaults) {
        defaults.set(settings.launchAtLogin, forKey: SettingsKey.launchAtLogin)
        defaults.set(settings.showMenuBarIcon, forKey: SettingsKey.showMenuBarIcon)
        defaults.set(settings.includeMinimized, forKey: SettingsKey.includeMinimized)
        defaults.set(settings.includeHidden, forKey: SettingsKey.includeHidden)
        defaults.set(settings.includeFullscreen, forKey: SettingsKey.includeFullscreen)
        defaults.set(settings.screenScope.rawValue, forKey: SettingsKey.screenScope)
        defaults.set(settings.excludedBundleIDs.sorted(), forKey: SettingsKey.excludedBundleIDs)
        defaults.set(settings.order.rawValue, forKey: SettingsKey.order)
        defaults.set(settings.viewStyle.rawValue, forKey: SettingsKey.viewStyle)
        defaults.set(settings.showDelayMilliseconds, forKey: SettingsKey.showDelayMilliseconds)
        defaults.set(settings.holdModifier.rawValue, forKey: SettingsKey.holdModifier)
        defaults.set(settings.lookPreset.rawValue, forKey: SettingsKey.lookPreset)
        defaults.set(settings.theme.rawValue, forKey: SettingsKey.theme)
        defaults.set(settings.density.rawValue, forKey: SettingsKey.density)
        defaults.set(settings.showPositionGlyph, forKey: SettingsKey.showPositionGlyph)
        defaults.set(settings.showAppName, forKey: SettingsKey.showAppName)
        defaults.set(settings.showHeader, forKey: SettingsKey.showHeader)
        defaults.set(settings.showHintLetters, forKey: SettingsKey.showHintLetters)
        defaults.set(settings.showAppIcon, forKey: SettingsKey.showAppIcon)
        defaults.set(settings.showScreenChip, forKey: SettingsKey.showScreenChip)
        defaults.set(settings.showKeyHints, forKey: SettingsKey.showKeyHints)
    }

    private static func bool(_ key: String, _ defaults: UserDefaults) -> Bool? {
        defaults.object(forKey: key) as? Bool
    }

    private static func rawValue<T: RawRepresentable>(_ key: String, _ defaults: UserDefaults) -> T?
    where T.RawValue == String {
        guard let raw = defaults.string(forKey: key) else { return nil }
        return T(rawValue: raw)
    }
}

/// The custom window order's stored slots (ADR 0005). It is state, not a setting, so it sits apart from SettingsStore.
/// The switcher reads it when a session lists windows, and writes it when the order changes.
final class ArrangementStore {
    /// The slots right now. A stored value that does not decode reads as an empty arrangement.
    private(set) var current: WindowArrangement
    private let defaults: UserDefaults?

    /// `defaults` nil means no storage: the store holds an empty arrangement and never writes.
    init(defaults: UserDefaults?) {
        self.defaults = defaults
        self.current = defaults.map(ArrangementStore.read) ?? WindowArrangement()
    }

    /// Makes `arrangement` the current one and writes it to UserDefaults, only when it differs.
    func save(_ arrangement: WindowArrangement) {
        guard arrangement != current else { return }
        current = arrangement
        guard let defaults, let data = try? JSONEncoder().encode(arrangement) else { return }
        defaults.set(data, forKey: SettingsKey.customArrangement)
    }

    /// Clears every stored slot. The next session lists windows in the order they arrive.
    func reset() {
        current = WindowArrangement()
        defaults?.removeObject(forKey: SettingsKey.customArrangement)
    }

    private static func read(_ defaults: UserDefaults) -> WindowArrangement {
        guard let data = defaults.data(forKey: SettingsKey.customArrangement) else { return WindowArrangement() }
        return (try? JSONDecoder().decode(WindowArrangement.self, from: data)) ?? WindowArrangement()
    }
}

extension AppSettings.HoldModifier {
    /// The modifier bit the event tap and the option-release poll read.
    var eventFlag: CGEventFlags {
        switch self {
        case .option: return .maskAlternate
        case .control: return .maskControl
        }
    }

    /// The other hold modifier. A hold key press must not also carry it.
    var otherEventFlag: CGEventFlags {
        switch self {
        case .option: return .maskControl
        case .control: return .maskAlternate
        }
    }

    /// The Carbon modifier bit that RegisterEventHotKey takes.
    var carbonModifier: Int {
        switch self {
        case .option: return optionKey
        case .control: return controlKey
        }
    }
}

extension AppSettings.Theme {
    /// The panel's appearance. nil follows the system. The Settings window does not use this.
    var panelAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .dark: return NSAppearance(named: .darkAqua)
        case .light: return NSAppearance(named: .aqua)
        }
    }
}

/// Launch at login through SMAppService. Works only from the app bundle; `swift run` has no bundle to register.
enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
