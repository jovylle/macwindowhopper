// CardGridTests.swift
// The card view's columns, arrow navigation, visible rows, drop target and panel size.

import CoreGraphics
import Testing
@testable import MacWindowHopperCore

@Suite("Card grid")
struct CardGridTests {
    @Test func columnsFollowTheWindowCount() {
        let expected = [0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 3, 6: 3, 7: 4, 8: 4, 13: 4]
        for (count, columns) in expected {
            #expect(CardGrid(count: count).columns == columns, "count \(count)")
        }
    }

    @Test func rowCountRoundsUp() {
        #expect(CardGrid(count: 0).rowCount == 0)
        #expect(CardGrid(count: 4).rowCount == 1)
        #expect(CardGrid(count: 5).rowCount == 2)
        #expect(CardGrid(count: 7).rowCount == 2)
        #expect(CardGrid(count: 13).rowCount == 4)
    }

    @Test func rowAndColumnOfAnIndex() {
        let grid = CardGrid(count: 7)
        #expect(grid.row(of: 5) == 1)
        #expect(grid.column(of: 5) == 1)
        #expect(grid.row(of: 0) == 0)
    }

    @Test func leftAndRightWrapThroughTheList() {
        let grid = CardGrid(count: 5)
        #expect(grid.neighbor(of: 0, .left) == 4)
        #expect(grid.neighbor(of: 4, .right) == 0)
        #expect(grid.neighbor(of: 2, .right) == 3)
        #expect(grid.neighbor(of: 3, .left) == 2)
    }

    @Test func downMovesOneGridRowAndWrapsToTheTop() {
        let grid = CardGrid(count: 8)
        #expect(grid.neighbor(of: 1, .down) == 5)
        #expect(grid.neighbor(of: 5, .down) == 1)
    }

    @Test func upMovesOneGridRowAndWrapsToTheBottom() {
        let grid = CardGrid(count: 8)
        #expect(grid.neighbor(of: 5, .up) == 1)
        #expect(grid.neighbor(of: 2, .up) == 6)
    }

    @Test func aShortLastRowClampsToItsLastCard() {
        // 5 windows, 3 columns: row 0 is 0 1 2, row 1 is 3 4.
        let grid = CardGrid(count: 5)
        #expect(grid.neighbor(of: 2, .down) == 4)
        #expect(grid.neighbor(of: 2, .up) == 4)
        #expect(grid.neighbor(of: 0, .up) == 3)
    }

    @Test func navigationNeverLeavesTheList() {
        for count in 0...14 {
            let grid = CardGrid(count: count)
            for index in 0..<max(count, 1) {
                for direction in [GridDirection.left, .right, .up, .down] {
                    let next = grid.neighbor(of: index, direction)
                    #expect(next >= 0 && next < max(count, 1))
                }
            }
        }
    }

    @Test func navigationClampsAnOutOfRangeIndex() {
        let grid = CardGrid(count: 3)
        #expect(grid.neighbor(of: 9, .left) == 1)
        #expect(grid.neighbor(of: -4, .right) == 1)
    }

    @Test func fewGridRowsNeverScroll() {
        let grid = CardGrid(count: 12)
        #expect(grid.rowCount == 3)
        #expect(grid.firstVisibleRow(selected: 11, current: 0) == 0)
    }

    @Test func manyGridRowsScrollWithTheSelection() {
        let grid = CardGrid(count: 20)
        #expect(grid.rowCount == 5)
        #expect(grid.firstVisibleRow(selected: 19, current: 0) == 2)
        #expect(grid.firstVisibleRow(selected: 0, current: 2) == 0)
        #expect(grid.firstVisibleRow(selected: 9, current: 1) == 1)
    }

    @Test func visibleIndexesCoverThePage() {
        let grid = CardGrid(count: 18)
        #expect(grid.visibleRowCount(from: 0) == 3)
        #expect(grid.visibleIndexes(from: 0) == 0..<12)
        #expect(grid.visibleIndexes(from: 2) == 8..<18)
        #expect(grid.visibleRowCount(from: 2) == 3)
    }

    @Test func emptyGridHasNoPage() {
        let grid = CardGrid(count: 0)
        #expect(grid.visibleRowCount(from: 0) == 0)
        #expect(grid.visibleIndexes(from: 0).isEmpty)
        #expect(grid.dropIndex(pointX: 5, pointY: 5, originX: 0, originY: 0, firstRow: 0, cardHeight: 100) == nil)
    }

    @Test func dropFindsTheCardUnderThePointer() {
        let grid = CardGrid(count: 8)
        let height = CardGrid.regularCardHeight
        // Second column, second row: x 150+10+5, y 128+10+5.
        let index = grid.dropIndex(pointX: 165, pointY: height + 15, originX: 0, originY: 0, firstRow: 0, cardHeight: height)
        #expect(index == 5)
    }

    @Test func dropUsesTheFirstVisibleRowAsOffset() {
        let grid = CardGrid(count: 20)
        let height = CardGrid.compactCardHeight
        let index = grid.dropIndex(pointX: 5, pointY: 5, originX: 0, originY: 0, firstRow: 2, cardHeight: height)
        #expect(index == 8)
    }

    @Test func dropOutsideThePageIsNil() {
        let grid = CardGrid(count: 8)
        let height = CardGrid.regularCardHeight
        #expect(grid.dropIndex(pointX: -1, pointY: 10, originX: 0, originY: 0, firstRow: 0, cardHeight: height) == nil)
        #expect(grid.dropIndex(pointX: 10, pointY: 5000, originX: 0, originY: 0, firstRow: 0, cardHeight: height) == nil)
        #expect(grid.dropIndex(pointX: 5000, pointY: 10, originX: 0, originY: 0, firstRow: 0, cardHeight: height) == nil)
        #expect(grid.dropIndex(pointX: .nan, pointY: 10, originX: 0, originY: 0, firstRow: 0, cardHeight: height) == nil)
    }

    @Test func dropInTheGapClampsToTheNearestCardAndTheLastCard() {
        let grid = CardGrid(count: 5)
        let height = CardGrid.regularCardHeight
        // Row 1 has two cards (3, 4). A drop in the empty third slot lands on the last card.
        let index = grid.dropIndex(pointX: 330, pointY: height + 20, originX: 0, originY: 0, firstRow: 0, cardHeight: height)
        #expect(index == 4)
    }

    @Test func cardHeightFollowsTheDensity() {
        #expect(CardGrid.cardHeight(for: .regular) == 128)
        #expect(CardGrid.cardHeight(for: .compact) == 108)
    }

    @Test func contentWidthHoldsCardsAndGaps() {
        #expect(CardGrid.contentWidth(columns: 0) == 0)
        #expect(CardGrid.contentWidth(columns: 1) == 150)
        #expect(CardGrid.contentWidth(columns: 4) == CGFloat(4 * 150 + 3 * 10))
    }

    @Test func panelHeightCountsVisibleGridRowsHeaderAndFooter() {
        let layout = PanelLayout()
        // 8 windows, 4 columns, 2 grid rows: 128 + 10 + 128, plus padding, header and footer.
        let list: CGFloat = 128 + 10 + 128
        #expect(layout.cardListHeight(count: 8) == list)
        #expect(layout.cardsHeight(count: 8) == 20 + list + (22 + 6) + (6 + 22))
    }

    @Test func panelHeightCapsAtThreeGridRows() {
        let layout = PanelLayout()
        #expect(layout.cardListHeight(count: 30) == CGFloat(3 * 128 + 2 * 10))
    }

    @Test func panelHeightWithNothingShownIsTheListOnly() {
        let layout = PanelLayout(showsHeader: false, showsKeyHints: false)
        #expect(layout.cardsHeight(count: 2) == CGFloat(20 + 128))
    }

    @Test func compactCardsAreShorter() {
        let layout = PanelLayout(density: .compact)
        #expect(layout.cardListHeight(count: 2) == 108)
    }

    @Test func emptyPanelUsesTheMessageHeight() {
        #expect(PanelLayout().cardListHeight(count: 0) == PanelLayout.messageHeight)
    }

    @Test func panelWidthIsTheCardsPlusPadding() {
        let layout = PanelLayout()
        #expect(layout.cardsWidth(count: 8) == CGFloat(4 * 150 + 3 * 10 + 20))
        #expect(layout.cardsWidth(count: 1) == CGFloat(150 + 20))
    }
}
