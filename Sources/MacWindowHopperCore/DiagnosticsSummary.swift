// DiagnosticsSummary.swift
// Text built from a DiagnosticsSnapshot: the one-line context that "Copy diagnostics" puts on the clipboard, and the
// console report that `--diagnose` prints. Both are pure string building.
//
// Gotchas:
// - The context line holds no window titles, no window app names, no file paths and no user name. The one app name
//   it may show is the Secure Event Input holder. A test checks that fake titles never reach the line.
// - Truncation never cuts a word: it drops whole words from the end. Only a single word longer than the limit is cut
//   inside, because there is no word boundary to use.
// - The line is built in a fixed order so reports can be compared between Macs and between versions.

public enum DiagnosticsSummary {
    /// The context line: version, build, macOS, architecture, then the state of each check, the window counts and
    /// the rejection reasons. Longer than `maxLength` characters, it is cut at a word boundary.
    public static func contextLine(_ snapshot: DiagnosticsSnapshot, maxLength: Int = 1000) -> String {
        let head = "macwindowhopper \(snapshot.appVersion) (\(snapshot.buildNumber)), "
            + "macOS \(snapshot.osVersion), \(snapshot.architecture)"
        let segments = [
            "Accessibility " + (snapshot.accessibilityGranted ? "granted" : "not granted"),
            "event tap " + (snapshot.eventTapActive ? "active" : "inactive"),
            secureInputText(snapshot),
            "Option+Tab hotkey " + hotkeyText(snapshot.optionTabHotkey),
            "listed \(snapshot.listedWindows) of \(snapshot.totalWindows) windows",
            "rejections: " + rejectionText(snapshot.rejectionCounts),
        ]
        let line = ([head] + segments).joined(separator: "; ")
        return truncated(line, to: maxLength)
    }

    /// The console report for `--diagnose`: an overall line, one line per finding, then the context line.
    public static func report(_ snapshot: DiagnosticsSnapshot) -> String {
        let findings = DiagnosticsVerdict.findings(for: snapshot)
        let level = DiagnosticsVerdict.level(for: findings)
        var lines = ["Overall: " + DiagnosticsVerdict.headline(for: level)]
        for finding in findings {
            lines.append("\(label(finding.severity)): \(finding.headline) \(finding.advice)")
        }
        lines.append("Context: " + contextLine(snapshot))
        return lines.joined(separator: "\n")
    }

    private static func label(_ severity: DiagnosticsSeverity) -> String {
        switch severity {
        case .ok: return "OK"
        case .warning: return "WARNING"
        case .problem: return "PROBLEM"
        }
    }

    private static func secureInputText(_ snapshot: DiagnosticsSnapshot) -> String {
        guard snapshot.secureInputOn else { return "Secure input off" }
        return "Secure input ON (held by \(snapshot.secureInputHolder ?? "unknown"))"
    }

    private static func hotkeyText(_ state: HotkeyState) -> String {
        switch state {
        case .registered: return "ok"
        case .takenByAnotherApp: return "taken"
        case .failed(let code): return "error \(code)"
        case .notAttempted: return "not attempted"
        }
    }

    /// "reason=count" pairs in reason order, or "none" when no window was rejected.
    private static func rejectionText(_ counts: [String: Int]) -> String {
        let pairs = counts
            .filter { $0.value > 0 }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
        return pairs.isEmpty ? "none" : pairs.joined(separator: ", ")
    }

    /// `line` when it fits. Otherwise the longest prefix that ends at a word boundary and fits `maxLength`, without
    /// a trailing separator.
    static func truncated(_ line: String, to maxLength: Int) -> String {
        guard maxLength > 0 else { return "" }
        guard line.count > maxLength else { return line }
        let limit = line.index(line.startIndex, offsetBy: maxLength)
        let next = line[limit]
        var kept = String(line[..<limit])
        if next != " " {
            // Cut inside a word: drop that word, unless it is the only one and there is no boundary left.
            if let boundary = kept.lastIndex(of: " ") {
                kept = String(kept[..<boundary])
            } else {
                return kept
            }
        }
        while let last = kept.last, last == " " || last == ";" || last == "," {
            kept.removeLast()
        }
        return kept
    }
}
