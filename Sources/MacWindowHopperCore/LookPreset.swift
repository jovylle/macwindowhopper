// LookPreset.swift
// The look presets: six named looks for the switcher panel. Each one is a bundle of the four appearance settings
// (theme, density, position glyph, app name), a drawing style (keycap or plain hint letter, selected row as a bar or
// a pill, panel corner radius) and a palette with a dark and a light side. Pure data: no AppKit. The app turns the
// hex values into colors (HopPalette in HopHintsView.swift).
//
// Gotchas:
// - Raw values are stored in UserDefaults ("mwh.lookPreset") and must not be renamed.
// - Decoding never fails. An unknown raw value, or a value that is not a string, decodes as .hop.
// - `hop` is the default look and must draw what the switcher drew before presets existed. LookPresetTests checks
//   each hex value of hop against those original constants.
// - A preset that supports one theme only (ocean and neon: dark; paper: light) has the same colors on both sides of
//   its palette. A theme the user picks in Customize then still shows the preset's colors.
// - Palettes are 0xRRGGBB values. Text on background and accentText on accent are at least 4.5:1 in every theme a
//   preset supports (LookPresetTests). The secondary text color is not held to that bar.

import CoreGraphics
import Foundation

public enum LookPreset: String, Codable, CaseIterable, Sendable {
    case hop
    case compact
    case mono
    case ocean
    case paper
    case neon

    /// The look used when nothing is stored, and the fallback for an unknown value.
    public static let defaultPreset: LookPreset = .hop

    /// How a row's keycap shows its hint letter.
    public enum HintStyle: String, Codable, CaseIterable, Sendable {
        /// A rounded keycap outline, filled with the accent when the row is selected. The original look.
        case keycap
        /// The letter alone, in the secondary text color, and in the accent when the row is selected.
        case plain
    }

    /// How the selected row is marked.
    public enum RowStyle: String, Codable, CaseIterable, Sendable {
        /// A 3 pt accent bar on the left edge over a faint accent fill. The original look.
        case bar
        /// A full rounded pill filled with the accent at a low alpha.
        case pill
    }

    /// The non-color parts of a look.
    public struct Definition: Equatable, Sendable {
        public let theme: AppSettings.Theme
        public let density: AppSettings.Density
        public let showPositionGlyph: Bool
        public let showAppName: Bool
        public let hintStyle: HintStyle
        public let rowStyle: RowStyle
        /// The corner radius of the panel, in points.
        public let cornerRadius: CGFloat

        public init(
            theme: AppSettings.Theme,
            density: AppSettings.Density,
            showPositionGlyph: Bool,
            showAppName: Bool,
            hintStyle: HintStyle,
            rowStyle: RowStyle,
            cornerRadius: CGFloat
        ) {
            self.theme = theme
            self.density = density
            self.showPositionGlyph = showPositionGlyph
            self.showAppName = showAppName
            self.hintStyle = hintStyle
            self.rowStyle = rowStyle
            self.cornerRadius = cornerRadius
        }
    }

    /// The colors of a look: one set for dark appearance and one for light. Values are 0xRRGGBB.
    public struct Palette: Equatable, Sendable {
        public struct Colors: Equatable, Sendable {
            public let background: UInt32
            public let text: UInt32
            public let secondaryText: UInt32
            public let hairline: UInt32
            public let accent: UInt32
            /// The text drawn on the accent: the letter of a selected keycap.
            public let accentText: UInt32

            public init(
                background: UInt32,
                text: UInt32,
                secondaryText: UInt32,
                hairline: UInt32,
                accent: UInt32,
                accentText: UInt32
            ) {
                self.background = background
                self.text = text
                self.secondaryText = secondaryText
                self.hairline = hairline
                self.accent = accent
                self.accentText = accentText
            }
        }

        public let dark: Colors
        public let light: Colors

        public init(dark: Colors, light: Colors) {
            self.dark = dark
            self.light = light
        }
    }

    /// The name shown on the card and in the menu.
    public var displayName: String {
        switch self {
        case .hop: return "Hop"
        case .compact: return "Compact"
        case .mono: return "Mono"
        case .ocean: return "Ocean"
        case .paper: return "Paper"
        case .neon: return "Neon"
        }
    }

    /// One short line under the name on the card.
    public var tagline: String {
        switch self {
        case .hop: return "Amber on warm dark, the original"
        case .compact: return "Dense list, titles only"
        case .mono: return "Quiet, high contrast, no color"
        case .ocean: return "Deep blue night"
        case .paper: return "Warm paper, green accent"
        case .neon: return "Dark with a bright mint accent"
        }
    }

    public var definition: Definition {
        switch self {
        case .hop:
            return Definition(
                theme: .system, density: .regular, showPositionGlyph: true, showAppName: true,
                hintStyle: .keycap, rowStyle: .bar, cornerRadius: 14
            )
        case .compact:
            return Definition(
                theme: .system, density: .compact, showPositionGlyph: true, showAppName: false,
                hintStyle: .keycap, rowStyle: .bar, cornerRadius: 12
            )
        case .mono:
            return Definition(
                theme: .system, density: .regular, showPositionGlyph: false, showAppName: true,
                hintStyle: .plain, rowStyle: .pill, cornerRadius: 10
            )
        case .ocean:
            return Definition(
                theme: .dark, density: .regular, showPositionGlyph: true, showAppName: true,
                hintStyle: .keycap, rowStyle: .pill, cornerRadius: 16
            )
        case .paper:
            return Definition(
                theme: .light, density: .regular, showPositionGlyph: true, showAppName: true,
                hintStyle: .keycap, rowStyle: .bar, cornerRadius: 8
            )
        case .neon:
            return Definition(
                theme: .dark, density: .compact, showPositionGlyph: true, showAppName: false,
                hintStyle: .keycap, rowStyle: .pill, cornerRadius: 18
            )
        }
    }

    public var palette: Palette {
        switch self {
        case .hop, .compact:
            return Palette(
                dark: Palette.Colors(
                    background: 0x15130F, text: 0xF2EDE3, secondaryText: 0xA39E92,
                    hairline: 0x2B2822, accent: 0xF2A33A, accentText: 0x15130F
                ),
                light: Palette.Colors(
                    background: 0xF6F1E7, text: 0x1B1A17, secondaryText: 0x6F6A5E,
                    hairline: 0xDDD5C5, accent: 0xC77A12, accentText: 0x1B1A17
                )
            )
        case .mono:
            return Palette(
                dark: Palette.Colors(
                    background: 0x0E0E0E, text: 0xF5F5F5, secondaryText: 0x9A9A9A,
                    hairline: 0x2A2A2A, accent: 0xF5F5F5, accentText: 0x0E0E0E
                ),
                light: Palette.Colors(
                    background: 0xFAFAFA, text: 0x111111, secondaryText: 0x6A6A6A,
                    hairline: 0xDADADA, accent: 0x111111, accentText: 0xFAFAFA
                )
            )
        case .ocean:
            let dark = Palette.Colors(
                background: 0x0B1220, text: 0xE6EEF9, secondaryText: 0x8DA2BF,
                hairline: 0x1C2A40, accent: 0x4DA3FF, accentText: 0x06121F
            )
            return Palette(dark: dark, light: dark)
        case .paper:
            let light = Palette.Colors(
                background: 0xF4EFE6, text: 0x2B2620, secondaryText: 0x7A7064,
                hairline: 0xD9CFBE, accent: 0x2F7D5B, accentText: 0xFFFFFF
            )
            return Palette(dark: light, light: light)
        case .neon:
            let dark = Palette.Colors(
                background: 0x0A0A12, text: 0xF3F3FF, secondaryText: 0x8E8EB5,
                hairline: 0x23233A, accent: 0x39FF9C, accentText: 0x04140C
            )
            return Palette(dark: dark, light: dark)
        }
    }

    // MARK: Codable

    /// Reads a string and maps it to a preset. Anything else (unknown name, number, null) is the default preset.
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try? container.decode(String.self)
        self = raw.flatMap { LookPreset(rawValue: $0) } ?? LookPreset.defaultPreset
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
