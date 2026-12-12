// WindowArrangementTests.swift
// The custom order's stored slots (ADR 0005): matching by exact title then app, new windows at the bottom,
// slots kept for windows that are not listed, the 100-entry cap, and moving a row inside the slots.
//
// Gotchas:
// - Tests use the app name as the app key, because the arrangement only compares strings.
// - "Rows" are the listed windows in display order. rowSlots is read from the Placement, never recomputed here.

import Foundation
import Testing
@testable import MacWindowHopperCore

@Suite("Window arrangement")
struct WindowArrangementTests {
    typealias Entry = WindowArrangement.ArrangementEntry

    static func entry(_ app: String, _ title: String = "") -> Entry {
        Entry(app: app, title: title)
    }

    /// The titles of the rows on screen, top to bottom, for readable assertions.
    static func rowTitles(_ placement: WindowArrangement.Placement, listed: [Entry]) -> [String] {
        placement.displayOrder.map { listed[$0].title }
    }

    // MARK: Placing new windows

    @Test func emptyArrangementListsWindowsInRecencyOrder() {
        let listed = [Self.entry("A", "a1"), Self.entry("B", "b1")]
        let placement = WindowArrangement().placing(listed)
        #expect(placement.displayOrder == [0, 1])
        #expect(placement.arrangement.slots == listed)
    }

    @Test func newWindowGoesToTheBottom() {
        let stored = WindowArrangement(slots: [Self.entry("A", "a"), Self.entry("B", "b")])
        // C is the most recent window, but it is new, so it goes below the known rows.
        let listed = [Self.entry("C", "c"), Self.entry("A", "a"), Self.entry("B", "b")]
        let placement = stored.placing(listed)
        #expect(Self.rowTitles(placement, listed: listed) == ["a", "b", "c"])
        #expect(placement.arrangement.slots.map(\.title) == ["a", "b", "c"])
    }

    @Test func newWindowsKeepRecencyOrderAmongThemselves() {
        let stored = WindowArrangement(slots: [Self.entry("A", "a")])
        let listed = [Self.entry("X", "x"), Self.entry("A", "a"), Self.entry("Y", "y")]
        let placement = stored.placing(listed)
        #expect(Self.rowTitles(placement, listed: listed) == ["a", "x", "y"])
    }

    // MARK: Matching

    @Test func exactTitleMatchKeepsTheSlotWhenRecencyChanges() {
        let stored = WindowArrangement(slots: [Self.entry("Mail", "inbox"), Self.entry("Notes", "todo")])
        // Notes is now the most recent window, but Mail keeps the top row.
        let listed = [Self.entry("Notes", "todo"), Self.entry("Mail", "inbox")]
        let placement = stored.placing(listed)
        #expect(Self.rowTitles(placement, listed: listed) == ["inbox", "todo"])
        #expect(placement.displayOrder == [1, 0])
        #expect(placement.arrangement.slots == stored.slots)
    }

    @Test func appOnlyMatchKeepsTheSlotAfterATitleChange() {
        let stored = WindowArrangement(slots: [Self.entry("Safari", "Old page"), Self.entry("Notes", "todo")])
        let listed = [Self.entry("Safari", "New page"), Self.entry("Notes", "todo")]
        let placement = stored.placing(listed)
        #expect(placement.displayOrder == [0, 1])
        #expect(placement.rowSlots == [0, 1])
        #expect(placement.arrangement.slots == [Self.entry("Safari", "New page"), Self.entry("Notes", "todo")])
    }

    @Test func exactMatchIsPreferredOverAnAppOnlyMatch() {
        let stored = WindowArrangement(slots: [Self.entry("Safari", "one"), Self.entry("Safari", "two")])
        let listed = [Self.entry("Safari", "two")]
        let placement = stored.placing(listed)
        // The exact match takes slot 1, so the window keeps its own row and slot 0 stays for "one".
        #expect(placement.rowSlots == [1])
        #expect(placement.arrangement.slots == [Self.entry("Safari", "one"), Self.entry("Safari", "two")])
    }

    @Test func matchingRunsInRecencyOrder() {
        // Two windows of the same app and no exact title. The most recent one takes the first matching slot.
        let stored = WindowArrangement(slots: [Self.entry("Safari", "old"), Self.entry("Safari", "older")])
        let listed = [Self.entry("Safari", "fresh-a"), Self.entry("Safari", "fresh-b")]
        let placement = stored.placing(listed)
        #expect(placement.rowSlots == [0, 1])
        #expect(placement.arrangement.slots == [Self.entry("Safari", "fresh-a"), Self.entry("Safari", "fresh-b")])
    }

    @Test func aWindowMatchesOnlyOnce() {
        let stored = WindowArrangement(slots: [Self.entry("Safari", "only")])
        let listed = [Self.entry("Safari", "only"), Self.entry("Safari", "only")]
        let placement = stored.placing(listed)
        #expect(placement.rowSlots == [0, 1])
        #expect(placement.arrangement.slots.count == 2)
        #expect(placement.arrangement.slots[0] == Self.entry("Safari", "only"))
    }

    // MARK: Unlisted windows

    @Test func closedWindowKeepsItsSlotAndReturnsToIt() {
        let stored = WindowArrangement(slots: [Self.entry("A", "a"), Self.entry("B", "b"), Self.entry("C", "c")])

        // B is closed (not listed). A and C stay in place.
        let without = stored.placing([Self.entry("C", "c"), Self.entry("A", "a")])
        #expect(without.arrangement.slots == stored.slots)
        #expect(Self.rowTitles(without, listed: [Self.entry("C", "c"), Self.entry("A", "a")]) == ["a", "c"])

        // B comes back, and the rows show A, B, C in slot order.
        let listed = [Self.entry("B", "b"), Self.entry("C", "c"), Self.entry("A", "a")]
        let back = stored.placing(listed)
        #expect(Self.rowTitles(back, listed: listed) == ["a", "b", "c"])
        #expect(back.arrangement.slots == stored.slots)
    }

    @Test func unlistedEntriesStayWhereTheyAre() {
        let stored = WindowArrangement(slots: [Self.entry("A"), Self.entry("X"), Self.entry("B")])
        let placement = stored.placing([Self.entry("B"), Self.entry("A")])
        #expect(placement.arrangement.slots == stored.slots)
        #expect(placement.rowSlots == [0, 2])
    }

    // MARK: Cap

    static func fullArrangement(count: Int) -> WindowArrangement {
        WindowArrangement(slots: (0..<count).map { Self.entry("app\($0)", "t\($0)") })
    }

    @Test func maximumIsOneHundred() {
        #expect(WindowArrangement.maximumEntries == 100)
    }

    @Test func initTrimsToTheCapFromTheTop() {
        let arrangement = Self.fullArrangement(count: 105)
        #expect(arrangement.slots.count == 100)
        #expect(arrangement.slots.first == Self.entry("app5", "t5"))
        #expect(arrangement.slots.last == Self.entry("app104", "t104"))
    }

    @Test func capDropsTheOldestUnlistedEntryWhenANewWindowArrives() {
        let stored = Self.fullArrangement(count: 100)
        let placement = stored.placing([Self.entry("brand-new", "n")])
        #expect(placement.arrangement.slots.count == 100)
        #expect(placement.arrangement.slots.first == Self.entry("app1", "t1"))
        #expect(placement.arrangement.slots.last == Self.entry("brand-new", "n"))
        #expect(placement.rowSlots == [99])
    }

    @Test func capKeepsListedEntriesEvenWhenTheyAreAtTheTop() {
        let stored = Self.fullArrangement(count: 100)
        let placement = stored.placing([Self.entry("app0", "t0"), Self.entry("brand-new", "n")])
        // app0 is listed, so app1 (the next unlisted entry from the top) goes instead.
        #expect(placement.arrangement.slots.count == 100)
        #expect(placement.arrangement.slots.first == Self.entry("app0", "t0"))
        #expect(!placement.arrangement.slots.contains(Self.entry("app1", "t1")))
        #expect(placement.arrangement.slots.last == Self.entry("brand-new", "n"))
    }

    @Test func listedWindowsOverTheCapLoseTheirSlotsAtTheBottom() {
        let stored = WindowArrangement()
        let listed = (0..<102).map { Self.entry("w\($0)", "t\($0)") }
        let placement = stored.placing(listed)
        #expect(placement.arrangement.slots.count == 100)
        #expect(placement.displayOrder == Array(0..<102))
        #expect(placement.rowSlots.count == 102)
        #expect(placement.rowSlots[99] == 99)
        #expect(placement.rowSlots[100] == nil)
        #expect(placement.rowSlots[101] == nil)
    }

    // MARK: Moving

    @Test func moveReordersListedRowsAndLeavesUnlistedEntriesInPlace() {
        // X is closed; A, B and C are listed. Moving C to the top changes only the listed rows.
        let stored = WindowArrangement(slots: [Self.entry("A"), Self.entry("X"), Self.entry("B"), Self.entry("C")])
        let placement = stored.placing([Self.entry("A"), Self.entry("B"), Self.entry("C")])
        #expect(placement.rowSlots == [0, 2, 3])

        let moved = placement.arrangement.moving(from: 2, to: 0, rowSlots: placement.rowSlots)
        #expect(moved.slots == [Self.entry("C"), Self.entry("X"), Self.entry("A"), Self.entry("B")])
    }

    @Test func moveOneStepShiftsOnlyTheNeighbour() {
        let arrangement = WindowArrangement(slots: [Self.entry("A"), Self.entry("B"), Self.entry("C")])
        let rows: [Int?] = [0, 1, 2]
        let down = arrangement.moving(from: 0, to: 1, rowSlots: rows)
        #expect(down.slots == [Self.entry("B"), Self.entry("A"), Self.entry("C")])
        let up = arrangement.moving(from: 2, to: 1, rowSlots: rows)
        #expect(up.slots == [Self.entry("A"), Self.entry("C"), Self.entry("B")])
    }

    @Test func moveOutOfRangeOrSameIndexIsANoOp() {
        let arrangement = WindowArrangement(slots: [Self.entry("A"), Self.entry("B")])
        let rows: [Int?] = [0, 1]
        #expect(arrangement.moving(from: 0, to: 0, rowSlots: rows) == arrangement)
        #expect(arrangement.moving(from: -1, to: 1, rowSlots: rows) == arrangement)
        #expect(arrangement.moving(from: 0, to: 2, rowSlots: rows) == arrangement)
        #expect(arrangement.moving(from: 5, to: 0, rowSlots: rows) == arrangement)
    }

    @Test func moveAcrossARowWithoutASlotIsANoOp() {
        let arrangement = WindowArrangement(slots: [Self.entry("A"), Self.entry("B")])
        #expect(arrangement.moving(from: 0, to: 1, rowSlots: [0, nil]) == arrangement)
        #expect(arrangement.moving(from: 1, to: 0, rowSlots: [nil, 1]) == arrangement)
    }

    @Test func movedArrangementStillHasTheSameCount() {
        let stored = Self.fullArrangement(count: 100)
        let placement = stored.placing(stored.slots)
        let moved = placement.arrangement.moving(from: 0, to: 99, rowSlots: placement.rowSlots)
        #expect(moved.slots.count == 100)
        #expect(moved.slots.first == Self.entry("app1", "t1"))
        #expect(moved.slots.last == Self.entry("app0", "t0"))
    }

    // MARK: Codable

    @Test func roundTripKeepsTheSlots() throws {
        let arrangement = WindowArrangement(slots: [Self.entry("A", "x"), Self.entry("B", "")])
        let data = try JSONEncoder().encode(arrangement)
        #expect(try JSONDecoder().decode(WindowArrangement.self, from: data) == arrangement)
    }

    @Test func decodingOverTheCapTrimsTheStoredSlots() throws {
        let original = Self.fullArrangement(count: 105)
        // Encode a list longer than the cap, as an older or edited file might contain.
        let entries = (0..<105).map { Self.entry("app\($0)", "t\($0)") }
        let data = try JSONEncoder().encode(["slots": entries])
        let decoded = try JSONDecoder().decode(WindowArrangement.self, from: data)
        #expect(decoded == original)
    }
}
