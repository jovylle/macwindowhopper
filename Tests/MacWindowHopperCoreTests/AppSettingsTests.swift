// AppSettingsTests.swift
// The settings model: defaults, JSON round trip, resilient decoding (missing, unknown, wrong-typed and
// out-of-range values), clamping, and the mapping to WindowFilterOptions.
//
// Gotchas:
// - The raw strings are checked on purpose: they are stored in UserDefaults and must not change.

import Foundation
import Testing
@testable import MacWindowHopperCore

@Suite("App settings")
struct AppSettingsTests {
    static func decode(_ json: String) throws -> AppSettings {
        try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
    }

    // MARK: Defaults

    @Test func defaultsMatchTheSpec() {
        let settings = AppSettings.defaults
        #expect(settings.launchAtLogin == false)
        #expect(settings.showMenuBarIcon == true)
        #expect(settings.includeMinimized == false)
        #expect(settings.includeHidden == false)
        #expect(settings.includeFullscreen == true)
        #expect(settings.screenScope == .currentScreen)
        #expect(settings.excludedBundleIDs.isEmpty)
        #expect(settings.order == .recentlyUsed)
        #expect(settings.showDelayMilliseconds == 100)
        #expect(settings.holdModifier == .option)
        #expect(settings.theme == .system)
        #expect(settings.density == .regular)
        #expect(settings.showPositionGlyph == true)
        #expect(settings.showAppName == true)
    }

    @Test func emptyJSONDecodesToDefaults() throws {
        #expect(try Self.decode("{}") == AppSettings.defaults)
    }

    @Test func defaultFilterOptionsEqualTheOldBehavior() {
        // With defaults the switcher must list exactly what it listed before settings existed.
        #expect(AppSettings.defaults.filterOptions == WindowFilterOptions.defaults)
    }

    // MARK: Round trip

    @Test func roundTripKeepsEveryField() throws {
        let settings = AppSettings(
            launchAtLogin: true,
            showMenuBarIcon: false,
            includeMinimized: true,
            includeHidden: true,
            includeFullscreen: false,
            screenScope: .allScreens,
            excludedBundleIDs: ["com.example.a", "com.example.b"],
            order: .byApp,
            showDelayMilliseconds: 250,
            holdModifier: .control,
            theme: .dark,
            density: .compact,
            showPositionGlyph: false,
            showAppName: false
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(decoded == settings)
    }

    @Test func everyEnumCaseRoundTrips() throws {
        for order in AppSettings.WindowOrder.allCases {
            let settings = AppSettings(order: order)
            let data = try JSONEncoder().encode(settings)
            #expect(try JSONDecoder().decode(AppSettings.self, from: data).order == order)
        }
        for theme in AppSettings.Theme.allCases {
            let data = try JSONEncoder().encode(AppSettings(theme: theme))
            #expect(try JSONDecoder().decode(AppSettings.self, from: data).theme == theme)
        }
        for density in AppSettings.Density.allCases {
            let data = try JSONEncoder().encode(AppSettings(density: density))
            #expect(try JSONDecoder().decode(AppSettings.self, from: data).density == density)
        }
        for modifier in AppSettings.HoldModifier.allCases {
            let data = try JSONEncoder().encode(AppSettings(holdModifier: modifier))
            #expect(try JSONDecoder().decode(AppSettings.self, from: data).holdModifier == modifier)
        }
    }

    @Test func rawValuesAreStable() {
        // These strings are stored in UserDefaults and must not change.
        #expect(AppSettings.WindowOrder.recentlyUsed.rawValue == "recentlyUsed")
        #expect(AppSettings.WindowOrder.byApp.rawValue == "byApp")
        #expect(AppSettings.HoldModifier.option.rawValue == "option")
        #expect(AppSettings.HoldModifier.control.rawValue == "control")
        #expect(AppSettings.Theme.system.rawValue == "system")
        #expect(AppSettings.Theme.dark.rawValue == "dark")
        #expect(AppSettings.Theme.light.rawValue == "light")
        #expect(AppSettings.Density.regular.rawValue == "regular")
        #expect(AppSettings.Density.compact.rawValue == "compact")
    }

    // MARK: Missing, unknown and wrong values

    @Test func missingKeysTakeTheirDefaults() throws {
        let settings = try Self.decode(#"{"includeHidden": true}"#)
        #expect(settings.includeHidden == true)
        #expect(settings.includeFullscreen == true)
        #expect(settings.showDelayMilliseconds == 100)
        #expect(settings.holdModifier == .option)
    }

    @Test func unknownKeysAreIgnored() throws {
        let settings = try Self.decode(#"{"someFutureSetting": 42, "includeMinimized": true}"#)
        #expect(settings.includeMinimized == true)
        #expect(settings == AppSettings(includeMinimized: true))
    }

    @Test func unknownEnumValueFallsBackToTheDefault() throws {
        let settings = try Self.decode(#"{"theme": "neon", "order": "zigzag", "holdModifier": "command"}"#)
        #expect(settings.theme == .system)
        #expect(settings.order == .recentlyUsed)
        #expect(settings.holdModifier == .option)
    }

    @Test func wrongTypeFallsBackToTheDefault() throws {
        let settings = try Self.decode(#"{"includeHidden": "yes", "showDelayMilliseconds": "fast", "excludedBundleIDs": 7}"#)
        #expect(settings.includeHidden == false)
        #expect(settings.showDelayMilliseconds == 100)
        #expect(settings.excludedBundleIDs.isEmpty)
    }

    @Test func oneBadFieldDoesNotAffectTheOthers() throws {
        let settings = try Self.decode(#"{"theme": 3, "density": "compact"}"#)
        #expect(settings.theme == .system)
        #expect(settings.density == .compact)
    }

    @Test func excludedBundleIDsDecodeFromAnArray() throws {
        let settings = try Self.decode(#"{"excludedBundleIDs": ["com.example.a", "com.example.a"]}"#)
        #expect(settings.excludedBundleIDs == ["com.example.a"])
    }

    // MARK: Clamping

    @Test func delayAboveTheRangeIsClampedToTheMaximum() throws {
        #expect(try Self.decode(#"{"showDelayMilliseconds": 9999}"#).showDelayMilliseconds == 500)
        #expect(AppSettings(showDelayMilliseconds: 501).showDelayMilliseconds == 500)
    }

    @Test func delayBelowTheRangeIsClampedToZero() throws {
        #expect(try Self.decode(#"{"showDelayMilliseconds": -5}"#).showDelayMilliseconds == 0)
        #expect(AppSettings(showDelayMilliseconds: -1).showDelayMilliseconds == 0)
    }

    @Test func delayInsideTheRangeIsKept() {
        #expect(AppSettings(showDelayMilliseconds: 0).showDelayMilliseconds == 0)
        #expect(AppSettings(showDelayMilliseconds: 500).showDelayMilliseconds == 500)
        #expect(AppSettings(showDelayMilliseconds: 37).showDelayMilliseconds == 37)
    }

    @Test func assigningADelayClampsIt() {
        var settings = AppSettings.defaults
        settings.showDelayMilliseconds = 800
        #expect(settings.showDelayMilliseconds == 500)
        settings.showDelayMilliseconds = -20
        #expect(settings.showDelayMilliseconds == 0)
    }

    // MARK: Mapping to WindowFilterOptions

    @Test func filterOptionsCarryTheWindowSettings() {
        let settings = AppSettings(
            includeMinimized: true,
            includeHidden: true,
            includeFullscreen: false,
            excludedBundleIDs: ["com.example.a"]
        )
        let options = settings.filterOptions
        #expect(options.includeMinimized)
        #expect(options.includeHidden)
        #expect(!options.includeFullscreen)
        #expect(options.excludedBundleIDs == ["com.example.a"])
    }

    @Test func filterOptionsKeepTheFieldsSettingsDoNotOwn() {
        let options = AppSettings(includeMinimized: true, showDelayMilliseconds: 300, theme: .dark).filterOptions
        #expect(options.requireOnScreenNow)
        #expect(options.screenScope == ScreenScope.currentScreen)
        #expect(options.minimumAlpha == WindowFilterOptions.defaultMinimumAlpha)
        #expect(options.minimumSide == WindowFilterOptions.defaultMinimumSide)
    }

    @Test func orderDelayAndAppearanceDoNotChangeTheFilter() {
        let base = AppSettings.defaults.filterOptions
        #expect(AppSettings(order: .byApp).filterOptions == base)
        #expect(AppSettings(showDelayMilliseconds: 0).filterOptions == base)
        #expect(AppSettings(holdModifier: .control, density: .compact).filterOptions == base)
    }

    // MARK: Screen scope

    @Test func screenScopeDecodesFromItsRawValue() throws {
        #expect(try Self.decode(#"{"screenScope": "allScreens"}"#).screenScope == .allScreens)
        #expect(try Self.decode(#"{"screenScope": "currentScreen"}"#).screenScope == .currentScreen)
    }

    @Test func unknownOrWrongScreenScopeFallsBackToThisScreen() throws {
        #expect(try Self.decode(#"{"screenScope": "everywhere"}"#).screenScope == .currentScreen)
        #expect(try Self.decode(#"{"screenScope": 2}"#).screenScope == .currentScreen)
        // One bad value leaves the other window settings alone.
        let settings = try Self.decode(#"{"screenScope": "everywhere", "includeHidden": true}"#)
        #expect(settings.screenScope == .currentScreen)
        #expect(settings.includeHidden)
    }

    @Test func screenScopeIsCarriedIntoTheFilterOptions() {
        #expect(AppSettings(screenScope: .allScreens).filterOptions.screenScope == .allScreens)
        #expect(AppSettings(screenScope: .currentScreen).filterOptions.screenScope == .currentScreen)
        // Only the screen scope changes; every other filter field keeps the default.
        #expect(AppSettings(screenScope: .allScreens).filterOptions == WindowFilterOptions(screenScope: .allScreens))
    }
}
