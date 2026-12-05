// OptionReleaseDetectorTests.swift
// The poll reports one release per Option-up transition: a release before the first sample counts, a
// release is not repeated while Option stays up, and a re-press can be released again.

import Testing
@testable import MacWindowHopperCore

@Suite("Option release detector")
struct OptionReleaseDetectorTests {
    @Test func releaseIsReportedOnceWhenOptionGoesUp() {
        var detector = OptionReleaseDetector()
        let held = detector.isReleased(optionHeldNow: true)
        let released = detector.isReleased(optionHeldNow: false)
        let releasedAgain = detector.isReleased(optionHeldNow: false)
        #expect(!held)
        #expect(released)
        #expect(!releasedAgain)
    }

    @Test func releaseBeforeTheFirstSampleCounts() {
        var detector = OptionReleaseDetector()
        let released = detector.isReleased(optionHeldNow: false)
        #expect(released)
    }

    @Test func repressedOptionCanBeReleasedAgain() {
        var detector = OptionReleaseDetector()
        let first = detector.isReleased(optionHeldNow: false)
        let repressed = detector.isReleased(optionHeldNow: true)
        let second = detector.isReleased(optionHeldNow: false)
        #expect(first)
        #expect(!repressed)
        #expect(second)
    }

    @Test func startingReleasedReportsNothing() {
        var detector = OptionReleaseDetector(optionHeldAtStart: false)
        let released = detector.isReleased(optionHeldNow: false)
        #expect(!released)
    }
}
