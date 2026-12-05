// PressDeduper.swift
// Decides whether a Tab press should move the switcher selection. One physical press can reach the app
// twice: through the event tap, and through the Carbon Option+Tab hotkey that stands in for it under Secure
// Event Input. Only the first press inside a 60 ms window counts.
//
// Gotchas:
// - The window is measured from the last press that counted. A rejected press does not move it, so a
//   steady stream of presses still lets one through every 60 ms.
// - Times are seconds from one monotonic clock (the controller uses ProcessInfo.systemUptime). Only the
//   differences matter.

import Foundation

public struct PressDeduper: Sendable {
    /// Presses closer together than this are treated as one physical press.
    public static let window: TimeInterval = 0.06

    private var lastCounted: TimeInterval?

    public init() {}

    /// True when a press at `time` should count. A counted press becomes the new reference point.
    public mutating func accept(at time: TimeInterval) -> Bool {
        if let lastCounted, time - lastCounted < PressDeduper.window {
            return false
        }
        lastCounted = time
        return true
    }
}
