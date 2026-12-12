// ArrangedCycle.swift
// Option+Tab in custom mode: the rows stay in the owner's slot order, but the cycle visits them in recency order.
// This maps the recency list of window IDs to row indexes, so the switcher knows which row comes next.
//
// Gotchas:
// - The result is a permutation of 0..<rowIDs.count. Rows with no recency entry (a window never used since the
//   app started) are added at the end in row order, the same way MRUOrdering.sorted puts unknown windows last.
//   Without that, those windows could never be reached with Option+Tab.
// - Duplicate IDs in recencyIDs are skipped, and a row is listed once even if its ID appears twice.
// - Never sort by CG z-order: it changes on every click (see MRUOrdering).
// - Window IDs are plain UInt32 (CGWindowID), so this file needs no CoreGraphics or AppKit.

public enum ArrangedCycle {
    /// The row indexes in the order Option+Tab visits them.
    /// - Parameters:
    ///   - recencyIDs: window IDs, most recent first (from MRUOrdering).
    ///   - rowIDs: the window IDs of the rows on screen, top to bottom.
    public static func rowOrder(recencyIDs: [UInt32], rowIDs: [UInt32]) -> [Int] {
        var firstRow: [UInt32: Int] = [:]
        for (row, id) in rowIDs.enumerated() where firstRow[id] == nil {
            firstRow[id] = row
        }

        var order: [Int] = []
        var seen = Set<Int>()
        for id in recencyIDs {
            guard let row = firstRow[id], !seen.contains(row) else { continue }
            seen.insert(row)
            order.append(row)
        }
        for row in rowIDs.indices where !seen.contains(row) {
            seen.insert(row)
            order.append(row)
        }
        return order
    }
}
