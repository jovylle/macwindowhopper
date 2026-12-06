// ReorderDrop.swift
// Drag to reorder in the custom order: turns the pointer's height over the rows into the row it is over.
// The panel shows the rows of one page, so the target is always on that page.
//
// Gotchas:
// - The visible page is at most 9 rows. The drag does not scroll, so a pointer above or below the page clamps to
//   the first or last visible row.
// - Rows count down from firstRowY in steps of pitch (row height plus spacing). The caller must pass pointY and
//   firstRowY in the same coordinate space, and in the direction the rows run (the app checks this when it wires
//   the drag).
// - Returns nil for an empty list, a zero or negative pitch, a page with no rows, or a NaN pointer.

import CoreGraphics

public enum ReorderDrop {
    /// The absolute row index under the pointer, clamped to the visible page.
    /// - Parameters:
    ///   - pointY: the pointer's y in the rows' coordinate space.
    ///   - firstRowY: the y of the top edge of row `firstVisible`.
    ///   - pitch: the distance from one row's top edge to the next.
    ///   - firstVisible: the index of the first row on the page.
    ///   - visibleCount: how many rows are on the page.
    ///   - rowCount: how many rows the switcher has in all.
    public static func targetRow(
        pointY: CGFloat,
        firstRowY: CGFloat,
        pitch: CGFloat,
        firstVisible: Int,
        visibleCount: Int,
        rowCount: Int
    ) -> Int? {
        guard rowCount > 0, visibleCount > 0, pitch > 0, pointY.isFinite, firstRowY.isFinite else { return nil }
        let first = max(firstVisible, 0)
        let last = min(firstVisible + visibleCount, rowCount) - 1
        guard last >= first else { return nil }

        let span = CGFloat(last - first)
        let offset = ((pointY - firstRowY) / pitch).rounded(.down)
        let clamped = min(max(offset, 0), span)
        return first + Int(clamped)
    }
}
