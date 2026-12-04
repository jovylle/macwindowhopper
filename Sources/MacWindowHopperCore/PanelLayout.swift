// PanelLayout.swift
// Which parts of the switcher panel are drawn, and how big the panel is, worked out from AppSettings. The header
// line, the hint keycaps, the app icon, the app name, the position glyph, the screen chip and the key hints can each
// be switched off. The title is always drawn. This file holds the layout numbers too, so the app draws with the same
// values the tests check. Pure: no AppKit.
//
// Gotchas:
// - With every Show setting on, the numbers are the layout the panel always had. The default panel is unchanged.
// - The header and the footer each take a bar and a gap. The list takes its own height. Turning off the header
//   removes its bar and gap, so the panel gets shorter.
// - The footer is drawn only when it has something to say: a notice, the Accessibility note, or the key hints while
//   there are rows and Key hints are on. Nothing else draws in it, so with nothing to say it is not drawn at all.
// - With Hint letters off the keycap column is gone, and so is jump-by-letter (the controller and the hotkey
//   trigger check showsHintLetters). Nothing invisible can fire.
// - Hiding the icon or the keycap moves the title left. The title always takes the rest of the row.

import CoreGraphics
import Foundation

public struct PanelLayout: Equatable, Sendable {
    // MARK: Metrics, in points

    public static let padding: CGFloat = 10
    public static let barHeight: CGFloat = 22
    public static let gap: CGFloat = 6
    /// Row heights for the two densities (AppSettings.Density).
    public static let regularRowHeight: CGFloat = 44
    public static let compactRowHeight: CGFloat = 36
    public static let rowSpacing: CGFloat = 2
    public static let maxVisibleRows = 9
    /// The list area when there are no rows (the message).
    public static let messageHeight: CGFloat = 64
    /// The left inset of the first column: the keycap, or the icon when the keycap is off.
    public static let leftInset: CGFloat = 10
    /// The keycap column: a 24 pt keycap and its gap.
    public static let keycapColumnWidth: CGFloat = 34
    /// The icon column: a 28 pt icon and its gap.
    public static let iconColumnWidth: CGFloat = 40
    /// The room on the right for the position glyph: the glyph (30 pt), its gap and the margin.
    public static let glyphColumnWidth: CGFloat = 54
    /// The right margin when the position glyph is off.
    public static let plainRightMargin: CGFloat = 12
    /// The room the screen-number chip takes on the right, with its gap.
    public static let screenChipReserve: CGFloat = 26

    // MARK: Parts

    public var density: AppSettings.Density
    public var showsHeader: Bool
    public var showsHintLetters: Bool
    public var showsAppIcon: Bool
    public var showsAppName: Bool
    public var showsGlyph: Bool
    /// The chip is drawn only when the rows come from more than one screen; this is the setting alone.
    public var showsScreenChip: Bool
    public var showsKeyHints: Bool

    /// Every part on, regular density: the original panel.
    public init(
        density: AppSettings.Density = .regular,
        showsHeader: Bool = true,
        showsHintLetters: Bool = true,
        showsAppIcon: Bool = true,
        showsAppName: Bool = true,
        showsGlyph: Bool = true,
        showsScreenChip: Bool = true,
        showsKeyHints: Bool = true
    ) {
        self.density = density
        self.showsHeader = showsHeader
        self.showsHintLetters = showsHintLetters
        self.showsAppIcon = showsAppIcon
        self.showsAppName = showsAppName
        self.showsGlyph = showsGlyph
        self.showsScreenChip = showsScreenChip
        self.showsKeyHints = showsKeyHints
    }

    /// The parts the settings ask for.
    public init(settings: AppSettings) {
        self.init(
            density: settings.density,
            showsHeader: settings.showHeader,
            showsHintLetters: settings.showHintLetters,
            showsAppIcon: settings.showAppIcon,
            showsAppName: settings.showAppName,
            showsGlyph: settings.showPositionGlyph,
            showsScreenChip: settings.showScreenChip,
            showsKeyHints: settings.showKeyHints
        )
    }

    // MARK: Derived values

    /// The height of one row for the density.
    public var rowHeight: CGFloat {
        density == .compact ? Self.compactRowHeight : Self.regularRowHeight
    }

    /// The x where the icon starts (after the keycap column when it is drawn).
    public var iconX: CGFloat {
        Self.leftInset + (showsHintLetters ? Self.keycapColumnWidth : 0)
    }

    /// The x where the title starts: after the keycap and icon columns that are drawn.
    public var titleX: CGFloat {
        iconX + (showsAppIcon ? Self.iconColumnWidth : 0)
    }

    /// The room on the right of a row that the glyph (or a plain margin) takes.
    public var rightReserve: CGFloat {
        showsGlyph ? Self.glyphColumnWidth : Self.plainRightMargin
    }

    /// The width the panel takes beside the titles: the left columns, the right reserve, the padding on both sides,
    /// and the screen chip room when `showsChips` is true. The panel is at least the minimum width, set by the app.
    public func chromeWidth(showsChips: Bool) -> CGFloat {
        titleX + rightReserve + Self.padding * 2 + (showsChips ? Self.screenChipReserve : 0)
    }

    /// True when the footer row is drawn: it has a message (a notice, or the Accessibility note), or the key hints
    /// are on and there are rows to hint at.
    public func showsFooter(rowCount: Int, hasMessage: Bool) -> Bool {
        hasMessage || (rowCount > 0 && showsKeyHints)
    }

    /// The panel's height in points, without the shadow margin, for `rowCount` rows.
    public func height(rowCount: Int, hasMessage: Bool = false) -> CGFloat {
        let listHeight: CGFloat
        if rowCount == 0 {
            listHeight = Self.messageHeight
        } else {
            let visible = min(rowCount, Self.maxVisibleRows)
            listHeight = CGFloat(visible) * rowHeight + CGFloat(visible - 1) * Self.rowSpacing
        }
        var total = Self.padding * 2 + listHeight
        if showsHeader {
            total += Self.barHeight + Self.gap
        }
        if showsFooter(rowCount: rowCount, hasMessage: hasMessage) {
            total += Self.gap + Self.barHeight
        }
        return total
    }
}
