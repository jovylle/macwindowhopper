// DiagnosticsVerdict.swift
// Turns a DiagnosticsSnapshot into plain-English findings, in priority order, and an overall level. The rules are
// the ones the owner asked for: each one says why a shortcut does not work and what to do about it.
//
// Gotchas:
// - Findings come in priority order: Accessibility, Secure Event Input, Option+Tab taken, event tap. The first
//   problem a user should fix is first.
// - When nothing is wrong there is exactly one .ok finding, so the list is never empty.
// - Secure input is one finding. It is a warning, and it becomes a problem when the Option+Tab hotkey fallback was
//   tried and failed (.failed or .takenByAnotherApp), because then Option+Tab does nothing at all. .notAttempted is a
//   warning: the diagnosing process never tried the key, so the fallback is unknown rather than broken.
// - Only the rules here are checked. A failed Option+Tab registration with another error code, or a failed
//   Option+Shift+V registration, adds no finding. Their state is still shown in the summary line.
// - The text is English only and is shown as it is. Keep sentences short; the owner reads them without a manual.

public enum DiagnosticsSeverity: Int, Equatable, Sendable, Comparable {
    case ok = 0
    case warning = 1
    case problem = 2

    public static func < (lhs: DiagnosticsSeverity, rhs: DiagnosticsSeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct DiagnosticsFinding: Equatable, Sendable {
    public let severity: DiagnosticsSeverity
    public let headline: String
    public let advice: String

    public init(severity: DiagnosticsSeverity, headline: String, advice: String) {
        self.severity = severity
        self.headline = headline
        self.advice = advice
    }
}

public enum DiagnosticsVerdict {
    /// Every finding that applies to the snapshot, most urgent first. A healthy snapshot gives one .ok finding.
    public static func findings(for snapshot: DiagnosticsSnapshot) -> [DiagnosticsFinding] {
        var findings: [DiagnosticsFinding] = []

        if !snapshot.accessibilityGranted {
            findings.append(DiagnosticsFinding(
                severity: .problem,
                headline: "Accessibility is not granted.",
                advice: "Windows cannot be listed. Add MacWindowHopper in System Settings > Privacy & Security > "
                    + "Accessibility; after an app update remove and add it again."
            ))
        }

        if snapshot.secureInputOn {
            let holder = snapshot.secureInputHolder ?? "unknown app"
            let headline = "Another app (\(holder)) has Secure Event Input on."
            let clearing = "Quit that app or end its password prompt to clear it."
            switch snapshot.optionTabHotkey {
            case .failed, .takenByAnotherApp:
                // The fallback was tried and failed, so Option+Tab has no working path.
                findings.append(DiagnosticsFinding(
                    severity: .problem,
                    headline: headline,
                    advice: "The key listener cannot see keys, and the Option+Tab hotkey fallback is not registered, "
                        + "so Option+Tab does nothing. \(clearing)"
                ))
            case .registered, .notAttempted:
                // .notAttempted means nobody tried (the --diagnose command), not that the registration failed.
                findings.append(DiagnosticsFinding(
                    severity: .warning,
                    headline: headline,
                    advice: "The key listener cannot see keys, so Option+Tab uses the hotkey fallback. \(clearing)"
                ))
            }
        }

        if snapshot.optionTabHotkey == .takenByAnotherApp {
            findings.append(DiagnosticsFinding(
                severity: .problem,
                headline: "Option+Tab is taken by another app.",
                advice: "Another app uses Option+Tab. Quit it or use Option+Shift+V."
            ))
        }

        if !snapshot.eventTapActive, !snapshot.secureInputOn {
            findings.append(DiagnosticsFinding(
                severity: .warning,
                headline: "The key listener is not running.",
                advice: "Press Re-arm triggers (here or in the menu bar item). Holding Option+Tab does nothing until it runs."
            ))
        }

        if findings.isEmpty {
            findings.append(DiagnosticsFinding(
                severity: .ok,
                headline: "No problems found.",
                advice: "Accessibility is granted, the key listener is running, and Option+Tab is not taken by another app."
            ))
        }
        return findings
    }

    /// The worst severity among the findings. An empty list is .ok.
    public static func level(for findings: [DiagnosticsFinding]) -> DiagnosticsSeverity {
        findings.map(\.severity).max() ?? .ok
    }

    /// The one-line overall verdict shown above the findings.
    public static func headline(for level: DiagnosticsSeverity) -> String {
        switch level {
        case .ok: return "Everything needed is working."
        case .warning: return "It works, with a warning."
        case .problem: return "Part of the switcher will not work."
        }
    }
}
