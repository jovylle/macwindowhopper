// PressDeduperTests.swift
// A second Tab within 60 ms is ignored, a press after the window counts, and a rejected press does not
// extend the window.

import Testing
@testable import MacWindowHopperCore

@Suite("Press deduper")
struct PressDeduperTests {
    @Test func firstPressCounts() {
        var deduper = PressDeduper()
        let first = deduper.accept(at: 10)
        #expect(first)
    }

    @Test func secondPressWithinWindowIsIgnored() {
        var deduper = PressDeduper()
        let first = deduper.accept(at: 10)
        let second = deduper.accept(at: 10.03)
        #expect(first)
        #expect(!second)
    }

    @Test func pressAfterWindowCounts() {
        var deduper = PressDeduper()
        let first = deduper.accept(at: 10)
        let later = deduper.accept(at: 10.1)
        #expect(first)
        #expect(later)
    }

    @Test func rejectedPressDoesNotExtendWindow() {
        var deduper = PressDeduper()
        let first = deduper.accept(at: 10)
        let rejected = deduper.accept(at: 10.03)
        // 70 ms after the counted press, so it counts even though it is only 40 ms after the rejected one.
        let afterRejected = deduper.accept(at: 10.07)
        #expect(first)
        #expect(!rejected)
        #expect(afterRejected)
    }

    @Test func windowIsSixtyMilliseconds() {
        #expect(PressDeduper.window == 0.06)
    }
}
