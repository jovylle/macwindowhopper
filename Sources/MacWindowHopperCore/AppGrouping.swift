// AppGrouping.swift
// The "by app" window order. Given windows already in recency order, it moves every window of an app next to
// the app's other windows. Apps keep the place of their most recent window, and windows inside an app keep
// their recency order. Pure: the caller supplies the app key.
//
// Gotchas:
// - The input must already be in recency order (MRUOrdering.sorted). The first window of each app then marks
//   the app's most recent window, so the result needs no timestamps.
// - Never sort by CG z-order here either; it changes on every click.
// - Windows with an unknown app are keyed by whatever the caller returns; the app key is the process ID, so
//   two windows of one app always share a key.

public enum AppGrouping {
    /// Returns `items` grouped by `appKey`. Groups appear in the order their first item appears in `items`.
    /// Items inside a group keep their order.
    public static func groupedByApp<Item>(_ items: [Item], appKey: (Item) -> Int32) -> [Item] {
        var groupOrder: [Int32] = []
        var groups: [Int32: [Item]] = [:]
        for item in items {
            let key = appKey(item)
            if groups[key] == nil {
                groupOrder.append(key)
                groups[key] = []
            }
            groups[key]?.append(item)
        }
        return groupOrder.flatMap { groups[$0] ?? [] }
    }
}
