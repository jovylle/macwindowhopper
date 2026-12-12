// ArrangedCycleTests.swift
// Option+Tab in custom mode visits the rows in recency order. These tests check the mapping from window IDs to row
// indexes, and that the result always covers every row once.
//
// Gotchas:
// - Each test that expects a full cycle also checks that it is a permutation of the row indexes.

import Testing
@testable import MacWindowHopperCore

@Suite("Arranged cycle")
struct ArrangedCycleTests {
    @Test func identityWhenTheListsMatch() {
        let order = ArrangedCycle.rowOrder(recencyIDs: [1, 2, 3], rowIDs: [1, 2, 3])
        #expect(order == [0, 1, 2])
    }

    @Test func mapsRecencyToRowIndexes() {
        // Rows are top to bottom: 10, 20, 30. The most recent window is 30 (row 2).
        let order = ArrangedCycle.rowOrder(recencyIDs: [30, 10, 20], rowIDs: [10, 20, 30])
        #expect(order == [2, 0, 1])
    }

    @Test func unknownIDsInRecencyAreSkipped() {
        let order = ArrangedCycle.rowOrder(recencyIDs: [99, 20, 98], rowIDs: [10, 20])
        #expect(order == [1, 0])
    }

    @Test func duplicateRecencyIDsAreSkipped() {
        let order = ArrangedCycle.rowOrder(recencyIDs: [20, 20, 10, 20], rowIDs: [10, 20])
        #expect(order == [1, 0])
    }

    @Test func rowsWithoutARecencyEntryComeLastInRowOrder() {
        // Window 30 was never used since the app started. It is still reachable, after the known ones.
        let order = ArrangedCycle.rowOrder(recencyIDs: [30], rowIDs: [10, 20, 30, 40])
        #expect(order == [2, 0, 1, 3])
    }

    @Test func emptyRowsGiveAnEmptyCycle() {
        #expect(ArrangedCycle.rowOrder(recencyIDs: [1, 2], rowIDs: []).isEmpty)
    }

    @Test func emptyRecencyGivesRowOrder() {
        #expect(ArrangedCycle.rowOrder(recencyIDs: [], rowIDs: [5, 6, 7]) == [0, 1, 2])
    }

    @Test func resultIsAPermutationOfTheRows() {
        let rows: [UInt32] = [4, 8, 15, 16, 23, 42]
        let order = ArrangedCycle.rowOrder(recencyIDs: [42, 7, 4, 4, 99, 16], rowIDs: rows)
        #expect(order.sorted() == Array(rows.indices))
        #expect(order == [5, 0, 3, 1, 2, 4])
    }
}
