// ListViewportTests.swift
// The visible page of a long list moves only when the selection leaves it, and never shows empty rows.

import Testing
@testable import MacWindowHopperCore

@Suite("Switcher list viewport")
struct ListViewportTests {
    @Test func shortListNeverScrolls() {
        #expect(ListViewport.start(count: 5, selected: 4, current: 3, rows: 9) == 0)
        #expect(ListViewport.start(count: 9, selected: 8, current: 0, rows: 9) == 0)
    }

    @Test func selectionBelowTheViewportScrollsDown() {
        // Rows 0..8 are visible; selecting row 9 shows rows 1..9.
        #expect(ListViewport.start(count: 20, selected: 9, current: 0, rows: 9) == 1)
    }

    @Test func selectionAboveTheViewportScrollsUp() {
        #expect(ListViewport.start(count: 20, selected: 3, current: 10, rows: 9) == 3)
    }

    @Test func selectionInsideTheViewportKeepsStart() {
        #expect(ListViewport.start(count: 20, selected: 12, current: 10, rows: 9) == 10)
    }

    @Test func wrapAroundToTheLastRowShowsTheLastPageOnly() {
        // 12 rows: the last page starts at 3, so rows 3..11 fill the panel with no empty rows.
        #expect(ListViewport.start(count: 12, selected: 11, current: 0, rows: 9) == 3)
    }

    @Test func wrapAroundToTheFirstRowResetsToZero() {
        #expect(ListViewport.start(count: 12, selected: 0, current: 3, rows: 9) == 0)
    }

    @Test func staleStartIsClampedWhenTheListShrinks() {
        #expect(ListViewport.start(count: 10, selected: 2, current: 7, rows: 9) == 1)
    }

    @Test func emptyOrZeroRowCountIsStartZero() {
        #expect(ListViewport.start(count: 0, selected: 0, current: 4, rows: 9) == 0)
        #expect(ListViewport.start(count: 5, selected: 4, current: 2, rows: 0) == 0)
    }
}
