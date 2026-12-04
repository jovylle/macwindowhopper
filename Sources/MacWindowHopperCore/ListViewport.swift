// ListViewport.swift
// Which rows of a long switcher list are visible. The panel shows at most `rows` rows; the viewport moves
// only when the selection would leave it, so the list does not jump on every Tab.
//
// Gotchas:
// - Returns the first visible row index, not a range. The caller builds rows start..<start+rows.
// - The result is always 0 ... max(count - rows, 0), so the last page never shows empty rows.
// - The current start is clamped first: the window list can shrink between two calls.

public enum ListViewport {
    /// The first visible row, so that `selected` is inside `start ..< start + rows`.
    /// - Parameters:
    ///   - count: how many rows exist.
    ///   - selected: the selected row index.
    ///   - current: the first visible row before this change.
    ///   - rows: how many rows fit in the panel.
    public static func start(count: Int, selected: Int, current: Int, rows: Int) -> Int {
        let maxStart = max(count - rows, 0)
        guard rows > 0, maxStart > 0 else { return 0 }
        var start = min(max(current, 0), maxStart)
        if selected < start {
            start = selected
        } else if selected >= start + rows {
            start = selected - rows + 1
        }
        return min(max(start, 0), maxStart)
    }
}
