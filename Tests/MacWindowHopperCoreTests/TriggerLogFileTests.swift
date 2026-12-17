// TriggerLogFileTests.swift
// The trigger log line format and the trim rule: UTC timestamp, event name, optional detail, newlines flattened to
// spaces, and the newest lines kept when the file is over the limit.
//
// Gotchas:
// - The date is the Unix epoch, which ISO 8601 internet date time prints as 1970-01-01T00:00:00Z in UTC.

import Foundation
import Testing
@testable import MacWindowHopperCore

@Suite("Trigger log file")
struct TriggerLogFileTests {
    private let epoch = Date(timeIntervalSince1970: 0)

    @Test func lineHasUTCTimestampEventAndDetail() {
        let text = TriggerLogFile.line(date: epoch, event: "event tap trigger", detail: "Option+Tab")
        #expect(text == "1970-01-01T00:00:00Z event tap trigger: Option+Tab\n")
    }

    @Test func lineWithoutDetailHasNoColon() {
        let text = TriggerLogFile.line(date: epoch, event: "app launched")
        #expect(text == "1970-01-01T00:00:00Z app launched\n")
    }

    @Test func emptyDetailIsLeftOff() {
        let text = TriggerLogFile.line(date: epoch, event: "start", detail: "")
        #expect(text == "1970-01-01T00:00:00Z start\n")
    }

    @Test func newlinesInEventAndDetailBecomeSpaces() {
        let text = TriggerLogFile.line(date: epoch, event: "url\ntrigger", detail: "one\ntwo")
        #expect(text == "1970-01-01T00:00:00Z url trigger: one two\n")
    }

    @Test func trimmedKeepsNewestLinesWhenOverLimit() {
        let text = (1...5).map { "line \($0)" }.joined(separator: "\n") + "\n"
        #expect(TriggerLogFile.trimmed(text, maxLines: 3) == "line 3\nline 4\nline 5\n")
    }

    @Test func trimmedLeavesTextAtOrUnderLimit() {
        let text = "a\nb\n"
        #expect(TriggerLogFile.trimmed(text, maxLines: 2) == text)
        #expect(TriggerLogFile.trimmed("a", maxLines: 5) == "a")
    }

    @Test func trimmedTreatsZeroLimitAsOne() {
        let text = "old\nnew\n"
        #expect(TriggerLogFile.trimmed(text, maxLines: 0) == "new\n")
    }
}
