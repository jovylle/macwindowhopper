// PanelLayoutTests.swift
// The panel layout helper: which parts are drawn for the Show settings, the title offsets, the width reserved beside
// the titles, and the panel height for a row count. The all-on numbers are the original panel's.
//
// Gotchas:
// - The expected heights are worked out from the metrics: 10 pt padding, 22 pt bars, 6 pt gaps, 44 pt rows (36 compact),
//   2 pt between rows, 64 pt for the message, at most 9 visible rows.

import Foundation
import Testing
@testable import MacWindowHopperCore

@Suite("Panel layout")
struct PanelLayoutTests {
    static let allOff = AppSettings(
        showPositionGlyph: false,
        showAppName: false,
        showHeader: false,
        showHintLetters: false,
        showAppIcon: false,
        showScreenChip: false,
        showKeyHints: false
    )

    // MARK: Flags

    @Test func defaultSettingsDrawEveryPart() {
        let layout = PanelLayout(settings: .defaults)
        #expect(layout == PanelLayout())
        #expect(layout.showsHeader)
        #expect(layout.showsHintLetters)
        #expect(layout.showsAppIcon)
        #expect(layout.showsAppName)
        #expect(layout.showsGlyph)
        #expect(layout.showsScreenChip)
        #expect(layout.showsKeyHints)
        #expect(layout.density == .regular)
    }

    @Test func allOffTurnsEveryPartOff() {
        let layout = PanelLayout(settings: Self.allOff)
        #expect(!layout.showsHeader)
        #expect(!layout.showsHintLetters)
        #expect(!layout.showsAppIcon)
        #expect(!layout.showsAppName)
        #expect(!layout.showsGlyph)
        #expect(!layout.showsScreenChip)
        #expect(!layout.showsKeyHints)
    }

    @Test func eachSettingMapsToItsPart() {
        #expect(!PanelLayout(settings: AppSettings(showHeader: false)).showsHeader)
        #expect(!PanelLayout(settings: AppSettings(showHintLetters: false)).showsHintLetters)
        #expect(!PanelLayout(settings: AppSettings(showAppIcon: false)).showsAppIcon)
        #expect(!PanelLayout(settings: AppSettings(showAppName: false)).showsAppName)
        #expect(!PanelLayout(settings: AppSettings(showPositionGlyph: false)).showsGlyph)
        #expect(!PanelLayout(settings: AppSettings(showScreenChip: false)).showsScreenChip)
        #expect(!PanelLayout(settings: AppSettings(showKeyHints: false)).showsKeyHints)
        #expect(PanelLayout(settings: AppSettings(density: .compact)).density == .compact)
    }

    // MARK: Height

    @Test func allOnThreeRowsIsTheOriginalHeight() {
        // 20 padding + 28 header (bar and gap) + 136 list + 28 footer (gap and bar).
        #expect(PanelLayout(settings: .defaults).height(rowCount: 3) == 212)
    }

    @Test func allOffThreeRowsIsTheListAlone() {
        // 20 padding + 136 list. No header, no footer.
        #expect(PanelLayout(settings: Self.allOff).height(rowCount: 3) == 156)
    }

    @Test func allOffWithAMessageAddsTheFooterRow() {
        // The Accessibility note or a notice keeps the footer row, even with Key hints off.
        #expect(PanelLayout(settings: Self.allOff).height(rowCount: 3, hasMessage: true) == 184)
    }

    @Test func allOffWithNoRowsIsThePaddingAndTheMessage() {
        #expect(PanelLayout(settings: Self.allOff).height(rowCount: 0) == 84)
        #expect(PanelLayout(settings: Self.allOff).height(rowCount: 0, hasMessage: true) == 112)
    }

    @Test func allOnWithNoRowsKeepsTheHeaderAndTheMessage() {
        #expect(PanelLayout(settings: .defaults).height(rowCount: 0) == 112)
        #expect(PanelLayout(settings: .defaults).height(rowCount: 0, hasMessage: true) == 140)
    }

    @Test func compactDensityUsesThirtySixPointRows() {
        // 20 + 28 + 28 + (3 x 36 + 2 x 2) = 188.
        #expect(PanelLayout(settings: AppSettings(density: .compact)).height(rowCount: 3) == 188)
    }

    @Test func headerOffRemovesOnlyItsBarAndGap() {
        // 20 + 136 + 28 footer.
        #expect(PanelLayout(settings: AppSettings(showHeader: false)).height(rowCount: 3) == 184)
    }

    @Test func keyHintsOffRemovesOnlyTheFooterRow() {
        // 20 + 28 header + 136.
        #expect(PanelLayout(settings: AppSettings(showKeyHints: false)).height(rowCount: 3) == 184)
    }

    @Test func hintLettersAndIconDoNotChangeTheHeight() {
        let all = PanelLayout(settings: .defaults).height(rowCount: 3)
        #expect(PanelLayout(settings: AppSettings(showHintLetters: false)).height(rowCount: 3) == all)
        #expect(PanelLayout(settings: AppSettings(showAppIcon: false)).height(rowCount: 3) == all)
        #expect(PanelLayout(settings: AppSettings(showPositionGlyph: false)).height(rowCount: 3) == all)
    }

    @Test func listIsCappedAtNineVisibleRows() {
        // 9 x 44 + 8 x 2 = 412; 20 + 28 + 28 + 412 = 488, however many rows there are.
        #expect(PanelLayout(settings: .defaults).height(rowCount: 9) == 488)
        #expect(PanelLayout(settings: .defaults).height(rowCount: 12) == 488)
    }

    // MARK: Footer

    @Test func footerShowsWithRowsAndKeyHints() {
        let layout = PanelLayout(settings: .defaults)
        #expect(layout.showsFooter(rowCount: 2, hasMessage: false))
        #expect(!layout.showsFooter(rowCount: 0, hasMessage: false))
        #expect(layout.showsFooter(rowCount: 0, hasMessage: true))
    }

    @Test func footerHidesWithKeyHintsOffUnlessItHasAMessage() {
        let layout = PanelLayout(settings: AppSettings(showKeyHints: false))
        #expect(!layout.showsFooter(rowCount: 2, hasMessage: false))
        #expect(layout.showsFooter(rowCount: 2, hasMessage: true))
    }

    // MARK: Title position and width

    @Test func titleSitsAfterTheKeycapAndIconColumns() {
        let layout = PanelLayout(settings: .defaults)
        #expect(layout.iconX == 44)
        #expect(layout.titleX == 84)
    }

    @Test func hidingTheKeycapAndIconMovesTheTitleLeft() {
        #expect(PanelLayout(settings: AppSettings(showHintLetters: false)).titleX == 50)
        #expect(PanelLayout(settings: AppSettings(showAppIcon: false)).titleX == 44)
        #expect(PanelLayout(settings: Self.allOff).titleX == 10)
        #expect(PanelLayout(settings: Self.allOff).iconX == 10)
    }

    @Test func chromeWidthIsTheOriginalWidthWithEverythingOn() {
        // 84 title column + 54 glyph room + 20 padding = 158, plus 26 for the screen chip.
        let layout = PanelLayout(settings: .defaults)
        #expect(layout.chromeWidth(showsChips: false) == 158)
        #expect(layout.chromeWidth(showsChips: true) == 184)
    }

    @Test func chromeWidthShrinksWhenPartsAreOff() {
        let layout = PanelLayout(settings: Self.allOff)
        #expect(layout.chromeWidth(showsChips: false) == 42)
        #expect(layout.chromeWidth(showsChips: true) == 68)
    }
}
