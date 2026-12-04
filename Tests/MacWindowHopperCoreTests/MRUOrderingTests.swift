// MRUOrderingTests.swift
// Most-recently-used ordering: activation moves a window to the front, unseen windows keep their order
// after the known ones, and closed windows are pruned.

import Testing
@testable import MacWindowHopperCore

@Suite("MRU ordering")
struct MRUOrderingTests {
    @Test func usedWindowMovesToTheFront() {
        var mru = MRUOrdering()
        mru.noteUsed(1)
        mru.noteUsed(2)
        mru.noteUsed(1)
        #expect(mru.ids == [1, 2])
    }

    @Test func sortPutsKnownWindowsFirstByRankAndKeepsUnknownOrder() {
        let mru = MRUOrdering(ids: [30, 10])
        let sorted = mru.sorted([5, 10, 7, 30, 9]) { $0 }
        #expect(sorted == [30, 10, 5, 7, 9])
    }

    @Test func pruneDropsClosedWindows() {
        var mru = MRUOrdering(ids: [1, 2, 3])
        mru.prune(keeping: [1, 3])
        #expect(mru.ids == [1, 3])
    }

    @Test func duplicateIDsInInitializerAreCollapsed() {
        #expect(MRUOrdering(ids: [4, 4, 2]).ids == [4, 2])
    }
}
