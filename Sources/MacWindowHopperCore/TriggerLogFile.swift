// TriggerLogFile.swift
// Pure formatting and trimming for the local trigger log (README "Trigger log"): one UTC-timestamped line per
// event, with an optional detail after a colon, and a trim rule that keeps the newest maxLines lines.
//
// Gotchas:
// - Newlines in the event or detail become spaces, so one event is always one line.
// - The timestamp is UTC without fractional seconds (ISO 8601 internet date time), so logs are stable across
//   time zones.
// - trimmed returns the text unchanged when it already has at most maxLines lines; maxLines below 1 is treated as 1.
// - Core stays free of file I/O; the app writes the lines (TriggerLog.swift).

import Foundation

public enum TriggerLogFile {
    /// How many lines the log keeps when it is trimmed.
    public static let maxLines = 500

    /// One log line, ending in a newline: `2026-12-18T00:00:00Z event: detail`. A nil or empty detail is left off.
    public static func line(date: Date, event: String, detail: String? = nil) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let stamp = formatter.string(from: date)
        let name = flatten(event)
        if let detail {
            let clean = flatten(detail)
            if !clean.isEmpty {
                return "\(stamp) \(name): \(clean)\n"
            }
        }
        return "\(stamp) \(name)\n"
    }

    /// Keeps only the newest `maxLines` lines when `text` has more, ending with a newline. Unchanged otherwise.
    public static func trimmed(_ text: String, maxLines: Int = TriggerLogFile.maxLines) -> String {
        let limit = max(1, maxLines)
        let lines = text.split(whereSeparator: \.isNewline)
        guard lines.count > limit else { return text }
        return lines.suffix(limit).joined(separator: "\n") + "\n"
    }

    private static func flatten(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
