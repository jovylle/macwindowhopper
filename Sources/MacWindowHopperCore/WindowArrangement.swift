// WindowArrangement.swift
// The owner's custom window order (ADR 0005): a list of fixed slots, top to bottom. Each slot remembers the app
// and title of the window that last held it. Listing matches the current windows to the slots, places new windows
// at the bottom, keeps the slots of windows that are not listed right now, and moves a row to another slot.
//
// Gotchas:
// - Pure value logic. Window identity is the app (bundle id or name) and the title; no window IDs are stored, so the
//   arrangement survives restarts and window ids that change.
// - Matching runs in recency order. The most recent window claims an exact (app and title) match first, then the
//   other windows claim an app-only match. Windows left without a match are new and go to the bottom in recency order.
// - The cap is 100 stored entries. Trimming drops unlisted entries first, from the top of the slot list (the entries
//   with no timestamp, so "oldest" means earliest in slot order). Only if the listed windows alone are over the cap
//   does it drop listed entries, from the bottom. Those windows get no slot (rowSlots is nil for them).
// - rowSlots is strictly increasing for rows that have a slot. Moving rows writes them back into the slot positions
//   they already hold, so unlisted entries never change position.
// - Decoding goes through init(slots:), so stored JSON over the cap is trimmed when it is read.

public struct WindowArrangement: Equatable, Sendable {
    /// One stored slot: the app that held it and the title it had when last matched.
    public struct ArrangementEntry: Codable, Equatable, Hashable, Sendable {
        /// The bundle identifier, or the app name when there is no bundle identifier.
        public var app: String
        /// The window title when the entry was last matched.
        public var title: String

        public init(app: String, title: String) {
            self.app = app
            self.title = title
        }
    }

    /// The result of matching the listed windows against the arrangement.
    public struct Placement: Equatable, Sendable {
        /// The stored arrangement after matching, placing new windows and trimming to the cap.
        public let arrangement: WindowArrangement
        /// For each row, top to bottom, the index of the listed window shown there. Matched windows come first in
        /// slot order; new windows follow in recency order.
        public let displayOrder: [Int]
        /// For each row, top to bottom, the slot index in `arrangement.slots`. nil when the row has no stored slot
        /// (only when the listed windows alone exceed the cap).
        public let rowSlots: [Int?]
    }

    /// The most entries the arrangement keeps.
    public static let maximumEntries = 100

    /// The stored slots, top to bottom. Never more than `maximumEntries`.
    public private(set) var slots: [ArrangementEntry]

    /// Creates an arrangement from stored slots. When there are more than `maximumEntries`, the entries at the top
    /// are dropped first.
    public init(slots: [ArrangementEntry] = []) {
        let kept = Self.keptIndexes(count: slots.count, protecting: [])
        self.slots = kept.map { slots[$0] }
    }

    /// Matches `listed` (the current windows in recency order) to the stored slots and places the new ones.
    /// - Parameter listed: one entry per listed window, most recent first.
    public func placing(_ listed: [ArrangementEntry]) -> Placement {
        var working = slots
        var claimed = Set<Int>()
        var slotOf = [Int?](repeating: nil, count: listed.count)

        // Pass 1: exact match (same app and title), first unclaimed slot.
        for (window, entry) in listed.enumerated() {
            if let index = working.indices.first(where: { !claimed.contains($0) && working[$0] == entry }) {
                claimed.insert(index)
                slotOf[window] = index
            }
        }

        // Pass 2: app match (same app, title changed), first unclaimed slot. The slot takes the new title.
        for (window, entry) in listed.enumerated() where slotOf[window] == nil {
            if let index = working.indices.first(where: { !claimed.contains($0) && working[$0].app == entry.app }) {
                claimed.insert(index)
                slotOf[window] = index
                working[index] = entry
            }
        }

        // Pass 3: new windows go to the bottom, in recency order.
        var newWindows: [Int] = []
        for (window, entry) in listed.enumerated() where slotOf[window] == nil {
            working.append(entry)
            let index = working.count - 1
            claimed.insert(index)
            slotOf[window] = index
            newWindows.append(window)
        }

        let matched = listed.indices
            .filter { !newWindows.contains($0) }
            .sorted { (slotOf[$0] ?? 0) < (slotOf[$1] ?? 0) }
        let displayOrder = matched + newWindows

        // Trim to the cap, then renumber the slots that survive.
        let kept = Self.keptIndexes(count: working.count, protecting: claimed)
        var newIndex: [Int: Int] = [:]
        for (position, old) in kept.enumerated() {
            newIndex[old] = position
        }
        let rowSlots: [Int?] = displayOrder.map { window in
            slotOf[window].flatMap { newIndex[$0] }
        }
        let placed = WindowArrangement(slots: kept.map { working[$0] })
        return Placement(arrangement: placed, displayOrder: displayOrder, rowSlots: rowSlots)
    }

    /// Returns a copy where the row at `from` moves to row `to`. Rows between them shift one place to make room.
    /// The rows are written back into the slot positions they already hold, so unlisted slots stay where they are.
    /// `rowSlots` comes from the Placement that produced the rows on screen.
    /// Returns the arrangement unchanged when the indexes are out of range, equal, or the rows in between have no slot.
    public func moving(from: Int, to: Int, rowSlots: [Int?]) -> WindowArrangement {
        guard from != to, rowSlots.indices.contains(from), rowSlots.indices.contains(to) else { return self }
        let span = min(from, to)...max(from, to)
        let positions = span.compactMap { rowSlots[$0] }
        guard positions.count == span.count, positions.allSatisfy({ slots.indices.contains($0) }) else { return self }

        var entries = positions.map { slots[$0] }
        let moved = entries.remove(at: from - span.lowerBound)
        entries.insert(moved, at: to - span.lowerBound)

        var next = slots
        for (position, entry) in zip(positions, entries) {
            next[position] = entry
        }
        return WindowArrangement(slots: next)
    }

    /// The slot indexes to keep when `count` entries must fit the cap. Unprotected entries go first, from the top.
    /// Protected entries (listed windows) go only when nothing else is left, from the bottom.
    static func keptIndexes(count: Int, protecting protected: Set<Int>) -> [Int] {
        var excess = count - maximumEntries
        guard excess > 0 else { return Array(0..<count) }
        var dropped = Set<Int>()
        for index in 0..<count where excess > 0 && !protected.contains(index) {
            dropped.insert(index)
            excess -= 1
        }
        for index in stride(from: count - 1, through: 0, by: -1) where excess > 0 && !dropped.contains(index) {
            dropped.insert(index)
            excess -= 1
        }
        return (0..<count).filter { !dropped.contains($0) }
    }
}

extension WindowArrangement: Codable {
    private enum CodingKeys: String, CodingKey {
        case slots
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(slots: try container.decode([ArrangementEntry].self, forKey: .slots))
    }
}
