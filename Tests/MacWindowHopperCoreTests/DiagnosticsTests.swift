// DiagnosticsTests.swift
// The Diagnostics rules (which finding each snapshot gives, in what order, at what level), and the summary text:
// its content, its truncation at the limit, and that no window title can reach it.
//
// Gotchas:
// - Snapshots are built with the named initializer. The defaults are a healthy Mac, so each test changes one thing.

import Foundation
import Testing
@testable import MacWindowHopperCore

@Suite("Diagnostics verdict")
struct DiagnosticsVerdictTests {
    private let advice = "Windows cannot be listed. Add MacWindowHopper in System Settings > Privacy & Security > "
        + "Accessibility; after an app update remove and add it again."

    @Test func healthySnapshotGivesOneOkFinding() {
        let findings = DiagnosticsVerdict.findings(for: DiagnosticsSnapshot())
        #expect(findings.count == 1)
        #expect(findings.first?.severity == .ok)
        #expect(findings.first?.headline == "No problems found.")
        #expect(DiagnosticsVerdict.level(for: findings) == .ok)
    }

    @Test func accessibilityNotGrantedIsProblemWithTheOwnersAdvice() {
        let findings = DiagnosticsVerdict.findings(for: DiagnosticsSnapshot(accessibilityGranted: false))
        #expect(findings.count == 1)
        #expect(findings.first?.severity == .problem)
        #expect(findings.first?.advice == advice)
    }

    @Test func secureInputWithHotkeyRegisteredIsWarningAboutTheFallback() {
        let snapshot = DiagnosticsSnapshot(secureInputOn: true, secureInputHolder: "Terminal")
        let findings = DiagnosticsVerdict.findings(for: snapshot)
        #expect(findings.count == 1)
        #expect(findings.first?.severity == .warning)
        #expect(findings.first?.headline == "Another app (Terminal) has Secure Event Input on.")
        #expect(findings.first?.advice.contains("uses the hotkey fallback") == true)
        #expect(findings.first?.advice.contains("Quit that app or end its password prompt to clear it.") == true)
    }

    @Test func secureInputWithHotkeyNotRegisteredIsProblem() {
        let snapshot = DiagnosticsSnapshot(secureInputOn: true, secureInputHolder: "Terminal", optionTabHotkey: .failed(-1))
        let findings = DiagnosticsVerdict.findings(for: snapshot)
        #expect(findings.count == 1)
        #expect(findings.first?.severity == .problem)
        #expect(findings.first?.advice.contains("so Option+Tab does nothing") == true)
    }

    @Test func secureInputWithHotkeyNotAttemptedIsWarningNotProblem() {
        let snapshot = DiagnosticsSnapshot(secureInputOn: true, secureInputHolder: "Terminal", optionTabHotkey: .notAttempted)
        let findings = DiagnosticsVerdict.findings(for: snapshot)
        #expect(findings.count == 1)
        #expect(findings.first?.severity == .warning)
    }

    @Test func secureInputWithoutKnownHolderNamesAnUnknownApp() {
        let findings = DiagnosticsVerdict.findings(for: DiagnosticsSnapshot(secureInputOn: true))
        #expect(findings.first?.headline == "Another app (unknown app) has Secure Event Input on.")
    }

    @Test func optionTabTakenIsProblem() {
        let snapshot = DiagnosticsSnapshot(optionTabHotkey: .takenByAnotherApp)
        let findings = DiagnosticsVerdict.findings(for: snapshot)
        #expect(findings.count == 1)
        #expect(findings.first?.severity == .problem)
        #expect(findings.first?.advice == "Another app uses Option+Tab. Quit it or use Option+Shift+V.")
    }

    @Test func inactiveEventTapWithoutSecureInputIsWarningToRearm() {
        let findings = DiagnosticsVerdict.findings(for: DiagnosticsSnapshot(eventTapActive: false))
        #expect(findings.count == 1)
        #expect(findings.first?.severity == .warning)
        #expect(findings.first?.headline == "The key listener is not running.")
        #expect(findings.first?.advice.contains("Re-arm triggers") == true)
    }

    @Test func inactiveEventTapUnderSecureInputIsOnlyTheSecureInputFinding() {
        let snapshot = DiagnosticsSnapshot(eventTapActive: false, secureInputOn: true, secureInputHolder: "Terminal")
        let findings = DiagnosticsVerdict.findings(for: snapshot)
        #expect(findings.count == 1)
        #expect(findings.first?.headline == "Another app (Terminal) has Secure Event Input on.")
    }

    @Test func findingsComeInPriorityOrder() {
        // Secure input on: the tap rule does not apply, so the list is Accessibility, secure input, taken.
        let withSecureInput = DiagnosticsVerdict.findings(for: DiagnosticsSnapshot(
            accessibilityGranted: false,
            eventTapActive: false,
            secureInputOn: true,
            secureInputHolder: "Terminal",
            optionTabHotkey: .takenByAnotherApp
        ))
        #expect(withSecureInput.count == 3)
        #expect(withSecureInput.map(\.severity) == [.problem, .problem, .problem])
        #expect(withSecureInput[0].headline.hasPrefix("Accessibility is not granted"))
        #expect(withSecureInput[1].headline.hasPrefix("Another app (Terminal)"))
        #expect(withSecureInput[2].headline.hasPrefix("Option+Tab is taken"))

        // Secure input off: Accessibility, taken, then the inactive tap as the last warning.
        let withoutSecureInput = DiagnosticsVerdict.findings(for: DiagnosticsSnapshot(
            accessibilityGranted: false,
            eventTapActive: false,
            optionTabHotkey: .takenByAnotherApp
        ))
        #expect(withoutSecureInput.count == 3)
        #expect(withoutSecureInput.map(\.severity) == [.problem, .problem, .warning])
        #expect(withoutSecureInput[0].headline.hasPrefix("Accessibility is not granted"))
        #expect(withoutSecureInput[1].headline.hasPrefix("Option+Tab is taken"))
        #expect(withoutSecureInput[2].headline.hasPrefix("The key listener is not running"))
    }

    @Test func levelIsTheWorstSeverity() {
        let warningOnly = DiagnosticsVerdict.findings(for: DiagnosticsSnapshot(eventTapActive: false))
        #expect(DiagnosticsVerdict.level(for: warningOnly) == .warning)
        let withProblem = DiagnosticsVerdict.findings(for: DiagnosticsSnapshot(
            eventTapActive: false,
            optionTabHotkey: .takenByAnotherApp
        ))
        #expect(DiagnosticsVerdict.level(for: withProblem) == .problem)
        #expect(DiagnosticsVerdict.level(for: []) == .ok)
    }

    @Test func headlineFollowsTheLevel() {
        #expect(DiagnosticsVerdict.headline(for: .ok) == "Everything needed is working.")
        #expect(DiagnosticsVerdict.headline(for: .warning) == "It works, with a warning.")
        #expect(DiagnosticsVerdict.headline(for: .problem) == "Part of the switcher will not work.")
    }
}

@Suite("Diagnostics summary")
struct DiagnosticsSummaryTests {
    private func fullSnapshot() -> DiagnosticsSnapshot {
        DiagnosticsSnapshot(
            accessibilityGranted: true,
            eventTapActive: false,
            secureInputOn: true,
            secureInputHolder: "Terminal",
            optionTabHotkey: .takenByAnotherApp,
            tapKeyCount: 0,
            hotkeyKeyCount: 3,
            listedWindows: 4,
            totalWindows: 9,
            rejectionCounts: ["minimized": 2, "layer": 3, "alpha": 0],
            appVersion: "1.2.0",
            buildNumber: "7",
            osVersion: "15.6.0",
            architecture: "arm64"
        )
    }

    @Test func contextLineHasEveryPartInOrder() {
        let line = DiagnosticsSummary.contextLine(fullSnapshot())
        #expect(line == "macwindowhopper 1.2.0 (7), macOS 15.6.0, arm64; Accessibility granted; event tap inactive; "
            + "Secure input ON (held by Terminal); Option+Tab hotkey taken; listed 4 of 9 windows; "
            + "rejections: layer=3, minimized=2")
    }

    @Test func contextLineShowsOffAndErrorStates() {
        let snapshot = DiagnosticsSnapshot(
            accessibilityGranted: false,
            optionTabHotkey: .failed(-9869),
            appVersion: "1.0",
            buildNumber: "1"
        )
        let line = DiagnosticsSummary.contextLine(snapshot)
        #expect(line.contains("Accessibility not granted"))
        #expect(line.contains("Secure input off"))
        #expect(line.contains("Option+Tab hotkey error -9869"))
        #expect(line.contains("rejections: none"))
    }

    @Test func contextLineNamesUnknownHolderAndNotAttemptedHotkey() {
        let snapshot = DiagnosticsSnapshot(secureInputOn: true, optionTabHotkey: .notAttempted)
        let line = DiagnosticsSummary.contextLine(snapshot)
        #expect(line.contains("Secure input ON (held by unknown)"))
        #expect(line.contains("Option+Tab hotkey not attempted"))
    }

    @Test func contextLineOmitsRejectedCountsOfZero() {
        let snapshot = DiagnosticsSnapshot(rejectionCounts: ["alpha": 0, "layer": 1])
        #expect(DiagnosticsSummary.contextLine(snapshot).hasSuffix("rejections: layer=1"))
    }

    @Test func shortLineIsNotChanged() {
        let line = DiagnosticsSummary.contextLine(fullSnapshot())
        #expect(DiagnosticsSummary.contextLine(fullSnapshot(), maxLength: 1000) == line)
    }

    @Test func longLineIsTruncatedAtAWordBoundary() {
        let holder = Array(repeating: "longname", count: 200).joined(separator: " ")
        let snapshot = DiagnosticsSnapshot(secureInputOn: true, secureInputHolder: holder)
        let full = DiagnosticsSummary.contextLine(snapshot, maxLength: 100_000)
        let cut = DiagnosticsSummary.contextLine(snapshot)
        #expect(full.count > 1000)
        #expect(cut.count <= 1000)
        #expect(full.hasPrefix(cut))
        // The character after the cut is a space, so the last word is whole.
        let next = full.dropFirst(cut.count).first
        #expect(next == " ")
        #expect(cut.hasSuffix("longname"))
    }

    @Test func maxLengthOfZeroGivesEmptyText() {
        #expect(DiagnosticsSummary.contextLine(fullSnapshot(), maxLength: 0).isEmpty)
    }

    @Test func contextLineNeverContainsWindowTitlesOrPaths() {
        let titles = [
            "Quarterly Salary Review.xlsx",
            "Secret Project Notes",
            "Bank Login - Private",
            "/Users/someone/Documents/passwords.txt",
        ]
        let line = DiagnosticsSummary.contextLine(fullSnapshot())
        for title in titles {
            #expect(!line.contains(title))
        }
        #expect(!line.contains("/Users"))
    }

    @Test func reportHasOverallLineFindingsAndContext() {
        let healthy = DiagnosticsSummary.report(DiagnosticsSnapshot()).split(separator: "\n").map(String.init)
        #expect(healthy.first == "Overall: Everything needed is working.")
        #expect(healthy.count == 3)
        #expect(healthy[1].hasPrefix("OK: No problems found."))
        #expect(healthy.last?.hasPrefix("Context: macwindowhopper") == true)

        let broken = DiagnosticsSummary.report(DiagnosticsSnapshot(accessibilityGranted: false))
        let lines = broken.split(separator: "\n").map(String.init)
        #expect(lines.first == "Overall: Part of the switcher will not work.")
        #expect(lines[1].hasPrefix("PROBLEM: Accessibility is not granted. Windows cannot be listed."))
        #expect(lines.last?.hasPrefix("Context: macwindowhopper") == true)
    }
}
