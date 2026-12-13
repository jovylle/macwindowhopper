// MRUOrdering.swift
// Most-recently-used order for windows. The app calls noteUsed when an app activates (its focused window),
// when a switcher session starts (the window being left) and when the switcher raises a window. Listing sorts by this order; windows never seen keep their
// incoming order after the known ones.
//
// Gotchas:
// - Never sort by CG z-order: it changes on every click and reshuffles tiles under the pointer.
// - Window IDs are plain UInt32 (CGWindowID) so this file needs no CoreGraphics or AppKit.
// - prune(keeping:) drops closed windows so the list cannot grow without bound.

public struct MRUOrdering: Equatable, Sendable {
    /// Window IDs, most recent first. Never contains duplicates.
    public private(set) var ids: [UInt32]

    public init(ids: [UInt32] = []) {
        var unique: [UInt32] = []
        for id in ids where !unique.contains(id) {
            unique.append(id)
        }
        self.ids = unique
    }

    public mutating func noteUsed(_ id: UInt32) {
        ids.removeAll { $0 == id }
        ids.insert(id, at: 0)
    }

    public mutating func prune(keeping live: Set<UInt32>) {
        ids.removeAll { !live.contains($0) }
    }

    /// Stable sort: items with a known rank come first by rank; the rest keep their incoming order.
    public func sorted<Item>(_ items: [Item], id: (Item) -> UInt32) -> [Item] {
        let rank = Dictionary(
            ids.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        return items.enumerated()
            .sorted { lhs, rhs in
                let left = rank[id(lhs.element)] ?? Int.max
                let right = rank[id(rhs.element)] ?? Int.max
                if left != right { return left < right }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}
