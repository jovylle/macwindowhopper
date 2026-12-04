// LookPresetTests.swift
// The six look presets: the hop look equals the original constants, names and taglines are set and unique, each
// preset's definition and palette match the spec, Codable round trips, resilient decoding, and the WCAG contrast of
// text and accent text in every theme a preset supports.
//
// Gotchas:
// - The hop hex values are the switcher's original colors. If one changes, the default panel changes.
// - Contrast is checked for text on background and for accentText on accent, in each supported theme. The
//   secondary text color is not checked here. Paper's secondary text is about 4.2:1 on its background; the palette
//   is a product decision, so it is reported, not changed.

import Foundation
import Testing
@testable import MacWindowHopperCore

@Suite("Look presets")
struct LookPresetTests {
    private struct Holder: Codable {
        let look: LookPreset
    }

    /// The color sets a preset draws in: its dark side, its light side, or both when it follows the system.
    static func supportedColors(_ look: LookPreset) -> [LookPreset.Palette.Colors] {
        switch look.definition.theme {
        case .system: return [look.palette.dark, look.palette.light]
        case .dark: return [look.palette.dark]
        case .light: return [look.palette.light]
        }
    }

    /// True when the red, green and blue channels of a 0xRRGGBB value are equal.
    static func isGray(_ value: UInt32) -> Bool {
        let red = (value >> 16) & 0xFF
        let green = (value >> 8) & 0xFF
        let blue = value & 0xFF
        return red == green && green == blue
    }

    // MARK: Default and the hop look

    @Test func theDefaultIsHop() {
        #expect(LookPreset.defaultPreset == .hop)
        #expect(AppSettings.defaults.lookPreset == .hop)
    }

    @Test func hopDefinitionIsTheOriginalLook() {
        #expect(LookPreset.hop.definition == LookPreset.Definition(
            theme: .system, density: .regular, showPositionGlyph: true, showAppName: true,
            hintStyle: .keycap, rowStyle: .bar, cornerRadius: 14
        ))
    }

    @Test func hopPaletteEqualsTheOriginalHexValues() {
        let dark = LookPreset.hop.palette.dark
        #expect(dark.background == 0x15130F)
        #expect(dark.text == 0xF2EDE3)
        #expect(dark.secondaryText == 0xA39E92)
        #expect(dark.hairline == 0x2B2822)
        #expect(dark.accent == 0xF2A33A)
        #expect(dark.accentText == 0x15130F)
        let light = LookPreset.hop.palette.light
        #expect(light.background == 0xF6F1E7)
        #expect(light.text == 0x1B1A17)
        #expect(light.secondaryText == 0x6F6A5E)
        #expect(light.hairline == 0xDDD5C5)
        #expect(light.accent == 0xC77A12)
        #expect(light.accentText == 0x1B1A17)
    }

    // MARK: Names and taglines

    @Test func namesAreUniqueAndNonEmpty() {
        let names = LookPreset.allCases.map(\.displayName)
        #expect(Set(names).count == LookPreset.allCases.count)
        #expect(names.allSatisfy { !$0.isEmpty })
        #expect(LookPreset.allCases.allSatisfy { !$0.tagline.isEmpty })
    }

    @Test func taglinesMatchTheSpec() {
        #expect(LookPreset.compact.tagline == "Dense list, titles only")
        #expect(LookPreset.mono.tagline == "Quiet, high contrast, no color")
        #expect(LookPreset.ocean.tagline == "Deep blue night")
        #expect(LookPreset.paper.tagline == "Warm paper, green accent")
        #expect(LookPreset.neon.tagline == "Dark with a bright mint accent")
    }

    // MARK: Each preset

    @Test func compactUsesTheHopPaletteWithItsOwnLayout() {
        #expect(LookPreset.compact.palette == LookPreset.hop.palette)
        #expect(LookPreset.compact.definition == LookPreset.Definition(
            theme: .system, density: .compact, showPositionGlyph: true, showAppName: false,
            hintStyle: .keycap, rowStyle: .bar, cornerRadius: 12
        ))
    }

    @Test func monoIsGrayscaleWithPlainHintsAndPills() {
        let palette = LookPreset.mono.palette
        #expect(palette.dark == LookPreset.Palette.Colors(
            background: 0x0E0E0E, text: 0xF5F5F5, secondaryText: 0x9A9A9A,
            hairline: 0x2A2A2A, accent: 0xF5F5F5, accentText: 0x0E0E0E
        ))
        #expect(palette.light == LookPreset.Palette.Colors(
            background: 0xFAFAFA, text: 0x111111, secondaryText: 0x6A6A6A,
            hairline: 0xDADADA, accent: 0x111111, accentText: 0xFAFAFA
        ))
        #expect(LookPreset.mono.definition == LookPreset.Definition(
            theme: .system, density: .regular, showPositionGlyph: false, showAppName: true,
            hintStyle: .plain, rowStyle: .pill, cornerRadius: 10
        ))
        for colors in [palette.dark, palette.light] {
            for value in [colors.background, colors.text, colors.secondaryText, colors.hairline, colors.accent, colors.accentText] {
                #expect(Self.isGray(value))
            }
        }
    }

    @Test func oceanIsDarkBlueAndDarkOnly() {
        #expect(LookPreset.ocean.palette.dark == LookPreset.Palette.Colors(
            background: 0x0B1220, text: 0xE6EEF9, secondaryText: 0x8DA2BF,
            hairline: 0x1C2A40, accent: 0x4DA3FF, accentText: 0x06121F
        ))
        #expect(LookPreset.ocean.definition == LookPreset.Definition(
            theme: .dark, density: .regular, showPositionGlyph: true, showAppName: true,
            hintStyle: .keycap, rowStyle: .pill, cornerRadius: 16
        ))
    }

    @Test func paperIsWarmAndLightOnly() {
        #expect(LookPreset.paper.palette.light == LookPreset.Palette.Colors(
            background: 0xF4EFE6, text: 0x2B2620, secondaryText: 0x7A7064,
            hairline: 0xD9CFBE, accent: 0x2F7D5B, accentText: 0xFFFFFF
        ))
        #expect(LookPreset.paper.definition == LookPreset.Definition(
            theme: .light, density: .regular, showPositionGlyph: true, showAppName: true,
            hintStyle: .keycap, rowStyle: .bar, cornerRadius: 8
        ))
    }

    @Test func neonIsDarkMintAndCompact() {
        #expect(LookPreset.neon.palette.dark == LookPreset.Palette.Colors(
            background: 0x0A0A12, text: 0xF3F3FF, secondaryText: 0x8E8EB5,
            hairline: 0x23233A, accent: 0x39FF9C, accentText: 0x04140C
        ))
        #expect(LookPreset.neon.definition == LookPreset.Definition(
            theme: .dark, density: .compact, showPositionGlyph: true, showAppName: false,
            hintStyle: .keycap, rowStyle: .pill, cornerRadius: 18
        ))
    }

    // MARK: Contrast

    @Test func textAndBackgroundReachContrastOf4_5InEverySupportedTheme() {
        for look in LookPreset.allCases {
            for colors in Self.supportedColors(look) {
                #expect(ContrastRatio.ratio(colors.text, colors.background) >= 4.5)
            }
        }
    }

    @Test func accentTextAndAccentReachContrastOf4_5InEverySupportedTheme() {
        for look in LookPreset.allCases {
            for colors in Self.supportedColors(look) {
                #expect(ContrastRatio.ratio(colors.accentText, colors.accent) >= 4.5)
            }
        }
    }

    // MARK: Codable

    @Test func everyPresetRoundTrips() throws {
        for look in LookPreset.allCases {
            let data = try JSONEncoder().encode(Holder(look: look))
            #expect(try JSONDecoder().decode(Holder.self, from: data).look == look)
        }
    }

    @Test func rawValuesAreStable() {
        // These strings are stored in UserDefaults and must not change.
        #expect(LookPreset.hop.rawValue == "hop")
        #expect(LookPreset.compact.rawValue == "compact")
        #expect(LookPreset.mono.rawValue == "mono")
        #expect(LookPreset.ocean.rawValue == "ocean")
        #expect(LookPreset.paper.rawValue == "paper")
        #expect(LookPreset.neon.rawValue == "neon")
    }

    @Test func unknownOrWrongValueDecodesAsHop() throws {
        let unknown = try JSONDecoder().decode(Holder.self, from: Data(#"{"look": "zigzag"}"#.utf8))
        #expect(unknown.look == .hop)
        let number = try JSONDecoder().decode(Holder.self, from: Data(#"{"look": 3}"#.utf8))
        #expect(number.look == .hop)
        let null = try JSONDecoder().decode(Holder.self, from: Data(#"{"look": null}"#.utf8))
        #expect(null.look == .hop)
    }
}
