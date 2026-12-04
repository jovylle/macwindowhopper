// ReportBuilderTests.swift
// The "Report a problem" text rules: the Send gate, the subject cut, the padded body, the optional email, the context
// only when diagnostics are on, the exact JSON keys, the copied text and the GitHub issue link.
//
// Gotchas:
// - Fixtures use example.com addresses and made-up text only. No test touches the network.
// - The JSON key test parses the real encoder output, so a renamed or extra key fails here, not on the server.
// - No fake window title may reach any of the outputs. The diagnostics snapshot holds none by design, and the test
//   keeps it that way.

import Foundation
import Testing
@testable import MacWindowHopperCore

@Suite("Report text rules")
struct ReportBuilderTests {
    private let sample = "Option+Tab shows nothing when I am in Terminal"
    private let titles = [
        "Quarterly Salary Review.xlsx",
        "Secret Project Notes",
        "Bank Login - Private",
        "/Users/someone/Documents/passwords.txt",
    ]

    private func diagnostics() -> DiagnosticsSnapshot {
        DiagnosticsSnapshot(
            accessibilityGranted: true,
            eventTapActive: false,
            secureInputOn: true,
            secureInputHolder: "Terminal",
            optionTabHotkey: .takenByAnotherApp,
            listedWindows: 4,
            totalWindows: 9,
            rejectionCounts: ["minimized": 2],
            appVersion: "1.0.0",
            buildNumber: "3",
            osVersion: "15.6.0",
            architecture: "arm64"
        )
    }

    private func jsonKeys(_ payload: ReportPayload) throws -> Set<String> {
        let data = try ReportBuilder.jsonData(payload)
        let object = try JSONSerialization.jsonObject(with: data)
        let dictionary = try #require(object as? [String: Any])
        return Set(dictionary.keys)
    }

    // MARK: Send gate

    @Test func sendNeedsThreeNonSpaceCharacters() {
        #expect(!ReportBuilder.canSend(""))
        #expect(!ReportBuilder.canSend("   \n\t  "))
        #expect(!ReportBuilder.canSend("ab"))
        #expect(!ReportBuilder.canSend("a b"))
        #expect(ReportBuilder.canSend("abc"))
        #expect(ReportBuilder.canSend("  a  b  c  "))
    }

    // MARK: Subject

    @Test func shortTextIsTheSubjectUnchanged() {
        #expect(ReportBuilder.subject(for: sample) == sample)
    }

    @Test func newlinesBecomeSpacesSoTheSubjectIsOneLine() {
        let subject = ReportBuilder.subject(for: "First line here\nsecond line\r\nthird")
        #expect(subject == "First line here second line third")
        #expect(!subject.contains("\n"))
        #expect(!subject.contains("\r"))
    }

    @Test func veryLongTextIsCutAtAWordBoundaryWithinEightyCharacters() {
        let long = String(repeating: "word ", count: 300)
        let subject = ReportBuilder.subject(for: long)
        #expect(subject.count <= 80)
        #expect(subject.count > 70)
        #expect(subject.hasSuffix("word"))
        #expect(long.hasPrefix(subject))
    }

    @Test func subjectKeepsWholeWordsWhenTheEightiethCharacterIsASpace() {
        // The first 80 characters end exactly before a space, so the subject is the whole first part.
        let head = String(repeating: "w", count: 40) + " " + String(repeating: "x", count: 39)
        let text = head + " yyy"
        #expect(ReportBuilder.subject(for: text) == head)
    }

    @Test func subjectDropsThePartialWordAtTheLimit() {
        let text = String(repeating: "w", count: 40) + " " + String(repeating: "x", count: 50)
        #expect(ReportBuilder.subject(for: text) == String(repeating: "w", count: 40))
    }

    @Test func subjectCutsInsideASingleLongWord() {
        let text = String(repeating: "q", count: 200)
        #expect(ReportBuilder.subject(for: text) == String(repeating: "q", count: 80))
    }

    @Test func subjectNeverGoesBelowThreeCharactersWhenTheFirstWordIsShort() {
        // A boundary at 2 characters would leave a subject under the minimum, so the cut falls back to 80 characters.
        let text = "ab " + String(repeating: "c", count: 100)
        let subject = ReportBuilder.subject(for: text)
        #expect(subject.count == 80)
        #expect(subject.hasPrefix("ab c"))
    }

    // MARK: Body

    @Test func longEnoughBodyIsTrimmedButNotPadded() {
        #expect(ReportBuilder.body(for: "  " + sample + "\n") == sample)
    }

    @Test func multilineBodyKeepsItsLineBreaks() {
        let text = "line one\nline two"
        #expect(ReportBuilder.body(for: text) == text)
    }

    @Test func shortBodyIsPaddedToTheIntakeMinimum() {
        let body = ReportBuilder.body(for: "abc")
        #expect(body == "abc " + ReportBuilder.padding)
        #expect(body.count >= 10)
        #expect(body.hasSuffix("(sent from the macwindowhopper report form)"))
    }

    @Test func bodyOfExactlyTenCharactersIsNotPadded() {
        #expect(ReportBuilder.body(for: "0123456789") == "0123456789")
    }

    // MARK: Payload

    @Test func contextIsAbsentWhenDiagnosticsAreOff() {
        let payload = ReportBuilder.payload(text: sample, email: nil, diagnostics: nil)
        #expect(payload.context == nil)
        #expect(!((try? jsonKeys(payload)) ?? []).contains("context"))
    }

    @Test func contextIsTheSummaryLineWhenDiagnosticsAreOn() {
        let snapshot = diagnostics()
        let payload = ReportBuilder.payload(text: sample, email: nil, diagnostics: snapshot)
        #expect(payload.context == DiagnosticsSummary.contextLine(snapshot))
    }

    @Test func contextNeverExceedsOneThousandCharacters() {
        let holder = String(repeating: "h", count: 3000)
        let snapshot = DiagnosticsSnapshot(secureInputOn: true, secureInputHolder: holder)
        let payload = ReportBuilder.payload(text: sample, email: nil, diagnostics: snapshot)
        #expect((payload.context?.count ?? 0) <= 1000)
        #expect((payload.context?.count ?? 0) > 0)
    }

    @Test func blankEmailIsOmittedAndTypedEmailIsTrimmed() {
        #expect(ReportBuilder.payload(text: sample, email: "   ", diagnostics: nil).email == nil)
        #expect(ReportBuilder.payload(text: sample, email: nil, diagnostics: nil).email == nil)
        #expect(ReportBuilder.payload(text: sample, email: " reply@example.com ", diagnostics: nil).email == "reply@example.com")
    }

    @Test func nameIsAlwaysAbsentAndSeverityIsAlwaysLow() {
        let payload = ReportBuilder.payload(text: sample, email: "reply@example.com", diagnostics: diagnostics())
        #expect(payload.name == nil)
        #expect(payload.severity == "low")
    }

    // MARK: JSON schema

    @Test func jsonKeysMatchTheIntakeSchemaWhenEverythingIsSet() throws {
        let payload = ReportBuilder.payload(text: sample, email: "reply@example.com", diagnostics: diagnostics())
        let keys = try jsonKeys(payload)
        #expect(keys == ["subject", "body", "email", "severity", "context"])
    }

    @Test func jsonLeavesOutOptionalKeysThatAreNotSet() throws {
        let payload = ReportBuilder.payload(text: sample, email: nil, diagnostics: nil)
        let keys = try jsonKeys(payload)
        #expect(keys == ["subject", "body", "severity"])
    }

    @Test func jsonHasNoWebsiteOrNameKey() throws {
        let payload = ReportBuilder.payload(text: sample, email: "reply@example.com", diagnostics: diagnostics())
        let keys = try jsonKeys(payload)
        #expect(!keys.contains("website"))
        #expect(!keys.contains("name"))
    }

    @Test func jsonValuesAreTheStoredValues() throws {
        let payload = ReportBuilder.payload(text: sample, email: "reply@example.com", diagnostics: nil)
        let data = try ReportBuilder.jsonData(payload)
        let parsed = try JSONSerialization.jsonObject(with: data)
        let object = try #require(parsed as? [String: Any])
        #expect(object["subject"] as? String == sample)
        #expect(object["body"] as? String == sample)
        #expect(object["email"] as? String == "reply@example.com")
        #expect(object["severity"] as? String == "low")
    }

    @Test func jsonIsTheSameBytesEveryTime() throws {
        let payload = ReportBuilder.payload(text: sample, email: "reply@example.com", diagnostics: diagnostics())
        let first = try ReportBuilder.jsonData(payload)
        let second = try ReportBuilder.jsonData(payload)
        #expect(first == second)
    }

    // MARK: Window titles

    @Test func noWindowTitleReachesAnyOutput() throws {
        let payload = ReportBuilder.payload(text: sample, email: "reply@example.com", diagnostics: diagnostics())
        let json = String(decoding: try ReportBuilder.jsonData(payload), as: UTF8.self)
        let copied = ReportBuilder.readableText(payload)
        let issue = ReportBuilder.githubIssueURL(payload)?.absoluteString ?? ""
        for title in titles {
            #expect(!json.contains(title))
            #expect(!copied.contains(title))
            #expect(!issue.contains(title))
        }
        #expect(!json.contains("/Users"))
    }

    // MARK: Copied text and GitHub issue

    @Test func readableTextHasSubjectBodyEmailAndContext() {
        let payload = ReportBuilder.payload(text: sample, email: "reply@example.com", diagnostics: diagnostics())
        let text = ReportBuilder.readableText(payload)
        #expect(text.hasPrefix("Subject: \(sample)\n\n\(sample)"))
        #expect(text.contains("Email: reply@example.com"))
        #expect(text.contains("Diagnostics: macwindowhopper 1.0.0 (3)"))
    }

    @Test func githubIssueLeavesOutTheEmailBecauseTheIssueIsPublic() throws {
        let payload = ReportBuilder.payload(text: sample, email: "private@example.com", diagnostics: nil)
        let url = try #require(ReportBuilder.githubIssueURL(payload))
        #expect(!url.absoluteString.contains("private"))
    }

    @Test func githubIssueIsPrefilledWithTitleAndBody() throws {
        let payload = ReportBuilder.payload(text: sample, email: nil, diagnostics: nil)
        let url = try #require(ReportBuilder.githubIssueURL(payload))
        #expect(url.scheme == "https")
        #expect(url.host == "github.com")
        #expect(url.path == "/jovylle/macwindowhopper/issues/new")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.first { $0.name == "title" }?.value == sample)
        #expect(items.first { $0.name == "body" }?.value == ReportBuilder.readableText(payload, includeEmail: false))
    }

    @Test func githubIssueEncodesPlusSoGitHubDoesNotReadItAsASpace() throws {
        // "Option+Tab" must reach GitHub as Option%2BTab. A bare "+" would be read back as a space.
        let payload = ReportBuilder.payload(text: "Option+Tab shows nothing", email: nil, diagnostics: nil)
        let url = try #require(ReportBuilder.githubIssueURL(payload))
        #expect(url.absoluteString.contains("Option%2BTab"))
        #expect(!url.absoluteString.contains("Option+Tab"))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.first { $0.name == "title" }?.value == "Option+Tab shows nothing")
    }

    @Test func githubIssueBodyIsCappedAt1500Characters() throws {
        let payload = ReportBuilder.payload(text: String(repeating: "a", count: 5000), email: nil, diagnostics: nil)
        let url = try #require(ReportBuilder.githubIssueURL(payload))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let body = try #require(items.first { $0.name == "body" }?.value)
        #expect(body.count == 1500)
    }
}
