// AppGroupingTests.swift
// The "by app" order: windows of one app are kept together, apps keep the place of their most recent window,
// and windows inside an app keep their recency order.
//
// Gotchas:
// - The inputs are written in recency order, as SwitcherController passes them. The expectations assume that.

import Testing
@testable import MacWindowHopperCore

@Suite("Group windows by app")
struct AppGroupingTests {
    /// (window id, process id), in recency order: the first entry is the most recently used window.
    typealias Window = (id: UInt32, pid: Int32)

    static func group(_ windows: [Window]) -> [UInt32] {
        AppGrouping.groupedByApp(windows, appKey: { $0.pid }).map(\.id)
    }

    @Test func emptyListStaysEmpty() {
        #expect(Self.group([]).isEmpty)
    }

    @Test func oneWindowPerAppKeepsRecencyOrder() {
        #expect(Self.group([(1, 10), (2, 20), (3, 30)]) == [1, 2, 3])
    }

    @Test func windowsOfOneAppAreGatheredTogether() {
        // Recency: A1, B1, A2, C1, B2. Grouped: A's windows first (A is most recent), then B, then C.
        let windows: [Window] = [(1, 10), (2, 20), (3, 10), (4, 30), (5, 20)]
        #expect(Self.group(windows) == [1, 3, 2, 5, 4])
    }

    @Test func appsAreOrderedByTheirMostRecentWindow() {
        // B is used most recently (B1 first), then A, then C.
        let windows: [Window] = [(1, 20), (2, 10), (3, 30), (4, 20), (5, 10)]
        #expect(Self.group(windows) == [1, 4, 2, 5, 3])
    }

    @Test func windowsInsideAnAppKeepRecencyOrder() {
        let windows: [Window] = [(9, 10), (4, 10), (7, 10)]
        #expect(Self.group(windows) == [9, 4, 7])
    }

    @Test func groupingKeepsEveryWindowExactlyOnce() {
        let windows: [Window] = [(1, 10), (2, 20), (3, 10), (4, 30), (5, 20), (6, 40)]
        let grouped = Self.group(windows)
        #expect(grouped.count == windows.count)
        #expect(Set(grouped) == Set(windows.map(\.id)))
    }

    @Test func alreadyGroupedInputIsUnchanged() {
        let windows: [Window] = [(1, 10), (2, 10), (3, 20), (4, 20)]
        #expect(Self.group(windows) == [1, 2, 3, 4])
    }
}
