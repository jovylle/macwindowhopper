// ReorderDropTests.swift
// Drag to reorder: the pointer's y over the visible rows gives the target row. The target stays on the visible page
// and is nil when there is nothing to drop onto.
//
// Gotchas:
// - Values are chosen so that the row boundaries are exact (row k starts at firstRowY + k * pitch).

import CoreGraphics
import Testing
@testable import MacWindowHopperCore

@Suite("Reorder drop")
struct ReorderDropTests {
    /// Rows of 44 pt starting at y = 100, page of 5 rows from row 0, nine rows in all.
    static func target(_ y: CGFloat, firstVisible: Int = 0, visible: Int = 5, rows: Int = 9) -> Int? {
        ReorderDrop.targetRow(
            pointY: y,
            firstRowY: 100,
            pitch: 44,
            firstVisible: firstVisible,
            visibleCount: visible,
            rowCount: rows
        )
    }

    @Test func pointerInsideARowGivesThatRow() {
        #expect(Self.target(100) == 0)
        #expect(Self.target(143.9) == 0)
        #expect(Self.target(144) == 1)
        #expect(Self.target(100 + 44 * 4 + 1) == 4)
    }

    @Test func pointerAboveThePageClampsToTheFirstVisibleRow() {
        #expect(Self.target(50) == 0)
        #expect(Self.target(-1000) == 0)
    }

    @Test func pointerBelowThePageClampsToTheLastVisibleRow() {
        #expect(Self.target(900) == 4)
    }

    @Test func targetIsAbsoluteWhenThePageIsNotAtTheTop() {
        // The page shows rows 3...6. Row 3 is the first visible one.
        #expect(Self.target(100, firstVisible: 3, visible: 4) == 3)
        #expect(Self.target(100 + 44 * 2 + 5, firstVisible: 3, visible: 4) == 5)
        #expect(Self.target(1000, firstVisible: 3, visible: 4) == 6)
    }

    @Test func pageEndingAtTheLastRowIsClampedToTheRowCount() {
        // A page of 9 starting at row 6 of 8 rows only has rows 6 and 7.
        #expect(Self.target(1000, firstVisible: 6, visible: 9, rows: 8) == 7)
        #expect(Self.target(100, firstVisible: 6, visible: 9, rows: 8) == 6)
    }

    @Test func zeroRowsGivesNil() {
        #expect(Self.target(120, visible: 0, rows: 0) == nil)
        #expect(Self.target(120, visible: 3, rows: 0) == nil)
    }

    @Test func emptyPageGivesNil() {
        #expect(Self.target(120, visible: 0, rows: 5) == nil)
    }

    @Test func zeroOrNegativePitchGivesNil() {
        #expect(ReorderDrop.targetRow(pointY: 120, firstRowY: 100, pitch: 0, firstVisible: 0, visibleCount: 3, rowCount: 3) == nil)
        #expect(ReorderDrop.targetRow(pointY: 120, firstRowY: 100, pitch: -44, firstVisible: 0, visibleCount: 3, rowCount: 3) == nil)
    }

    @Test func nonFinitePointerGivesNil() {
        #expect(Self.target(.nan) == nil)
        #expect(Self.target(.infinity) == nil)
    }

    @Test func isOnPageIsTrueOnlyInsideTheVisibleRows() {
        // Page of 5 rows from y = 100, pitch 44: the page runs from 100 up to 320.
        func onPage(_ y: CGFloat, visible: Int = 5, pitch: CGFloat = 44) -> Bool {
            ReorderDrop.isOnPage(pointY: y, firstRowY: 100, pitch: pitch, visibleCount: visible)
        }
        #expect(onPage(100))
        #expect(onPage(319.9))
        #expect(!onPage(99.9))
        #expect(!onPage(320))
        #expect(!onPage(900))
        #expect(!onPage(-1000))
    }

    @Test func isOnPageIsFalseForNoRowsZeroPitchOrNaN() {
        #expect(!ReorderDrop.isOnPage(pointY: 120, firstRowY: 100, pitch: 44, visibleCount: 0))
        #expect(!ReorderDrop.isOnPage(pointY: 120, firstRowY: 100, pitch: 0, visibleCount: 3))
        #expect(!ReorderDrop.isOnPage(pointY: .nan, firstRowY: 100, pitch: 44, visibleCount: 3))
        #expect(!ReorderDrop.isOnPage(pointY: 120, firstRowY: .infinity, pitch: 44, visibleCount: 3))
    }

    @Test func pageOfNineRowsUsesEveryRow() {
        for row in 0..<9 {
            #expect(Self.target(100 + CGFloat(row) * 44 + 1, firstVisible: 0, visible: 9, rows: 9) == row)
        }
    }
}
