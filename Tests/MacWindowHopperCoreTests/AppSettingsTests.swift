// AppSettingsTests.swift
// The settings model: defaults, JSON round trip, resilient decoding (missing, unknown, wrong-typed and
// out-of-range values), clamping, and the mapping to WindowFilterOptions.
//
// Gotchas:
// - The raw strings are checked on purpose: they are stored in UserDefaults and must not change.
// - Look presets: applying(_:) sets the four appearance fields, isCustomized is computed, and a stored file with no
//   lookPreset key reads as hop with its own values kept.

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
        #expect(settings.lookPreset == .hop)
        #expect(settings.showHeader == true)
        #expect(settings.showHintLetters == true)
        #expect(settings.showAppIcon == true)
        #expect(settings.showScreenChip == true)
        #expect(settings.showKeyHints == true)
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
        #expect(AppSettings.WindowOrder.custom.rawValue == "custom")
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

    @Test func viewStyleDefaultsToCardsAndRoundTrips() throws {
        #expect(AppSettings.defaults.viewStyle == .cards)
        for style in AppSettings.ViewStyle.allCases {
            let data = try JSONEncoder().encode(AppSettings(viewStyle: style))
            #expect(try JSONDecoder().decode(AppSettings.self, from: data).viewStyle == style)
        }
        #expect(try Self.decode(#"{"viewStyle": "list"}"#).viewStyle == .list)
        #expect(try Self.decode(#"{"viewStyle": "mosaic"}"#).viewStyle == .cards)
        #expect(try Self.decode("{}").viewStyle == .cards)
    }

    @Test func viewStyleDoesNotChangeTheFilterOrTheLook() {
        #expect(AppSettings(viewStyle: .list).filterOptions == AppSettings.defaults.filterOptions)
        #expect(!AppSettings(viewStyle: .list).isCustomized)
        #expect(AppSettings(viewStyle: .list).applying(.compact).viewStyle == .list)
    }

    @Test func unknownEnumValueFallsBackToTheDefault() throws {
        let settings = try Self.decode(#"{"theme": "neon", "order": "zigzag", "holdModifier": "command"}"#)
        #expect(settings.theme == .system)
        #expect(settings.order == .recentlyUsed)
        #expect(settings.holdModifier == .option)
    }

    @Test func customOrderDecodesFromItsRawValue() throws {
        #expect(try Self.decode(#"{"order": "custom"}"#).order == .custom)
        #expect(try Self.decode(#"{"order": "byApp"}"#).order == .byApp)
    }

    @Test func customOrderIsNotTheDefault() {
        #expect(AppSettings.defaults.order == .recentlyUsed)
        #expect(AppSettings(order: .custom).order != AppSettings.defaults.order)
        #expect(AppSettings.WindowOrder.allCases.contains(.custom))
    }

    @Test func customOrderRoundTripsWithTheOtherFields() throws {
        let settings = AppSettings(includeHidden: true, order: .custom, holdModifier: .control)
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(AppSettings.self, from: data) == settings)
    }

    @Test func customOrderDoesNotChangeTheFilter() {
        #expect(AppSettings(order: .custom).filterOptions == AppSettings.defaults.filterOptions)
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

    // MARK: Look presets

    @Test func applyingAPresetSetsTheFourAppearanceFields() {
        let settings = AppSettings(theme: .dark, density: .compact, showPositionGlyph: false, showAppName: false)
            .applying(.hop)
        #expect(settings.lookPreset == .hop)
        #expect(settings.theme == .system)
        #expect(settings.density == .regular)
        #expect(settings.showPositionGlyph)
        #expect(settings.showAppName)
    }

    @Test func applyingAPresetKeepsEveryOtherField() {
        let base = AppSettings(
            includeHidden: true,
            screenScope: .allScreens,
            excludedBundleIDs: ["com.example.a"],
            order: .byApp,
            showDelayMilliseconds: 250,
            holdModifier: .control
        )
        let applied = base.applying(.neon)
        #expect(applied.includeHidden)
        #expect(applied.screenScope == .allScreens)
        #expect(applied.excludedBundleIDs == ["com.example.a"])
        #expect(applied.order == .byApp)
        #expect(applied.showDelayMilliseconds == 250)
        #expect(applied.holdModifier == .control)
        #expect(applied.theme == .dark)
        #expect(applied.density == .compact)
    }

    @Test func everyPresetAppliesWithoutBeingCustomized() {
        for look in LookPreset.allCases {
            let applied = AppSettings.defaults.applying(look)
            #expect(applied.lookPreset == look)
            #expect(!applied.isCustomized)
        }
    }

    @Test func changingOneValueAfterAPresetMarksItCustomized() {
        var settings = AppSettings.defaults.applying(.compact)
        #expect(!settings.isCustomized)
        settings.showAppName = true
        #expect(settings.lookPreset == .compact)
        #expect(settings.isCustomized)
        settings.showAppName = false
        #expect(!settings.isCustomized)
    }

    @Test func resetToPresetClearsTheCustomization() {
        var settings = AppSettings.defaults.applying(.ocean)
        settings.theme = .light
        #expect(settings.isCustomized)
        let reset = settings.applying(settings.lookPreset)
        #expect(!reset.isCustomized)
        #expect(reset.theme == .dark)
    }

    @Test func defaultsAreNotCustomized() {
        #expect(!AppSettings.defaults.isCustomized)
    }

    @Test func storedFileWithoutALookReadsAsHopWithItsOwnValues() throws {
        // A user from before looks: no lookPreset key. Their values stay; the look reads as hop.
        let plain = try Self.decode(#"{"includeHidden": true, "showAppName": true}"#)
        #expect(plain.lookPreset == .hop)
        #expect(plain.includeHidden)
        #expect(!plain.isCustomized)

        let dark = try Self.decode(#"{"theme": "dark"}"#)
        #expect(dark.lookPreset == .hop)
        #expect(dark.theme == .dark)
        #expect(dark.isCustomized)

        let compact = try Self.decode(#"{"density": "compact", "showAppName": false}"#)
        #expect(compact.density == .compact)
        #expect(compact.showAppName == false)
        #expect(compact.isCustomized)
    }

    @Test func unknownLookFallsBackToHopAndKeepsTheOtherValues() throws {
        let settings = try Self.decode(#"{"lookPreset": "zigzag", "theme": "dark"}"#)
        #expect(settings.lookPreset == .hop)
        #expect(settings.theme == .dark)
    }

    @Test func lookPresetRoundTripsWithTheOtherFields() throws {
        for look in LookPreset.allCases {
            let settings = AppSettings(lookPreset: look, theme: .light)
            let data = try JSONEncoder().encode(settings)
            #expect(try JSONDecoder().decode(AppSettings.self, from: data) == settings)
        }
    }

    // MARK: Show toggles

    @Test func eachShowToggleRoundTripsOnItsOwn() throws {
        let off: [AppSettings] = [
            AppSettings(showHeader: false),
            AppSettings(showHintLetters: false),
            AppSettings(showAppIcon: false),
            AppSettings(showScreenChip: false),
            AppSettings(showKeyHints: false),
            AppSettings(showPositionGlyph: false),
            AppSettings(showAppName: false),
        ]
        for settings in off {
            let data = try JSONEncoder().encode(settings)
            #expect(try JSONDecoder().decode(AppSettings.self, from: data) == settings)
        }
    }

    @Test func allShowTogglesOffRoundTrip() throws {
        let settings = AppSettings(
            showPositionGlyph: false,
            showAppName: false,
            showHeader: false,
            showHintLetters: false,
            showAppIcon: false,
            showScreenChip: false,
            showKeyHints: false
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(decoded == settings)
        #expect(!decoded.showHeader)
        #expect(!decoded.showHintLetters)
        #expect(!decoded.showAppIcon)
        #expect(!decoded.showScreenChip)
        #expect(!decoded.showKeyHints)
    }

    @Test func missingShowKeysReadAsTrue() throws {
        let settings = try Self.decode("{}")
        #expect(settings.showHeader)
        #expect(settings.showHintLetters)
        #expect(settings.showAppIcon)
        #expect(settings.showScreenChip)
        #expect(settings.showKeyHints)
    }

    @Test func showKeysStoredAsFalseDecodeAsFalse() throws {
        let settings = try Self.decode(#"{"showHeader": false, "showHintLetters": false, "showKeyHints": false}"#)
        #expect(!settings.showHeader)
        #expect(!settings.showHintLetters)
        #expect(!settings.showKeyHints)
        #expect(settings.showAppIcon)
        #expect(settings.showScreenChip)
    }

    @Test func wrongTypedShowKeysFallBackToTrue() throws {
        let settings = try Self.decode(#"{"showHeader": "no", "showAppIcon": 0, "showScreenChip": null}"#)
        #expect(settings.showHeader)
        #expect(settings.showAppIcon)
        #expect(settings.showScreenChip)
    }

    @Test func applyingAPresetLeavesTheShowTogglesAlone() {
        let base = AppSettings(
            showHeader: false,
            showHintLetters: false,
            showAppIcon: false,
            showScreenChip: false,
            showKeyHints: false
        )
        for look in LookPreset.allCases {
            let applied = base.applying(look)
            #expect(!applied.showHeader)
            #expect(!applied.showHintLetters)
            #expect(!applied.showAppIcon)
            #expect(!applied.showScreenChip)
            #expect(!applied.showKeyHints)
        }
    }

    @Test func showTogglesDoNotMarkTheLookCustomized() {
        var settings = AppSettings.defaults.applying(.mono)
        settings.showHeader = false
        settings.showHintLetters = false
        settings.showAppIcon = false
        settings.showScreenChip = false
        settings.showKeyHints = false
        #expect(settings.lookPreset == .mono)
        #expect(!settings.isCustomized)
    }
}
