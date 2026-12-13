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

    // A popup of the same app (same pid, its own window number) opened from the main window. Switching between
    // them does not activate the app, so only the switch itself can record the window being left.
    @Test func windowLeftForASameAppPopupStaysSecondAfterTheSwitch() {
        let main: UInt32 = 10
        let popup: UInt32 = 11
        let other: UInt32 = 12
        var mru = MRUOrdering(ids: [main, other])

        // The popup never got an MRU entry, so it sorts last.
        #expect(mru.sorted([other, popup, main]) { $0 } == [main, other, popup])

        // Option+Tab from the popup: the window being left is recorded first, then the chosen main window.
        mru.noteUsed(popup)
        mru.noteUsed(main)
        #expect(mru.sorted([other, popup, main]) { $0 } == [main, popup, other])
    }

    @Test func switchingBackToThePopupKeepsTheMainWindowSecond() {
        let main: UInt32 = 10
        let popup: UInt32 = 11
        var mru = MRUOrdering(ids: [popup, main])
        mru.noteUsed(main)
        mru.noteUsed(popup)
        #expect(mru.ids == [popup, main])
    }
}
