// OptionReleaseDetector.swift
// Turns a series of Option-key samples, polled from the keyboard state, into one "released" answer. A hold
// session starts while Option is down, so the detector starts from "held".
//
// Gotchas:
// - Returns true only on the sample where Option goes from held to not held. Later samples with Option still
//   up return false, so the caller can end a session once and ignore the rest.
// - Feed it samples from one source only. The app reads CGEventSource.flagsState(.combinedSessionState).

import Foundation

public struct OptionReleaseDetector: Sendable {
    private var optionWasHeld: Bool

    /// Starts from "held" by default, because a hold session begins with Option down.
    public init(optionHeldAtStart: Bool = true) {
        optionWasHeld = optionHeldAtStart
    }

    /// Feeds one sample. Returns true when Option was held in the previous sample and is not held now.
    public mutating func isReleased(optionHeldNow: Bool) -> Bool {
        let released = optionWasHeld && !optionHeldNow
        optionWasHeld = optionHeldNow
        return released
    }
}
