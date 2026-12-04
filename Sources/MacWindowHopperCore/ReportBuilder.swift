// ReportBuilder.swift
// Turns the "Report a problem" form values into the payload that is sent or copied: the subject, the body (padded
// when short), the optional email and the diagnostics context. It also makes the exact JSON bytes that are posted, the
// readable text for "Copy report", and the prefilled GitHub issue link. Pure string and value building; no I/O.
//
// Gotchas:
// - The subject is built from the text with every run of whitespace (newlines included) turned into one space, so
//   a multi-line report gives a one-line subject. It is cut at 80 characters at a word boundary. A single word longer
//   than the limit is cut inside, because there is no boundary to use. Cutting never leaves fewer than 3 characters.
// - The body is the text trimmed at both ends, with its line breaks kept. Below 10 characters the padding text is
//   added after a space, because the intake rejects a body shorter than 10.
// - canSend counts non-space characters. Send stays disabled below 3, which is the intake's subject minimum.
// - The JSON from jsonData is the exact body posted. The "Show what is sent" disclosure prints the same bytes, so
//   the two cannot drift apart. Do not add a second encoder anywhere.
// - The GitHub issue is public. Its body leaves out the email, even when one was typed. Keep it that way.
// - The context is DiagnosticsSummary.contextLine, which is already limited to 1000 characters and holds no window
//   titles. Pass nil for the snapshot when "Include diagnostics" is off, so no context key is sent.

import Foundation

public enum ReportBuilder {
    /// Added to a body shorter than `minimumBodyLength`, so the intake accepts it.
    public static let padding = "(sent from the macwindowhopper report form)"
    public static let minimumBodyLength = 10
    public static let subjectLimit = 80
    public static let minimumSubjectLength = 3
    /// The Send button needs at least this many non-space characters in the text.
    public static let minimumTextLength = 3
    /// Longest body put into a GitHub issue link. The link itself has to stay a sensible length.
    public static let issueBodyLimit = 1500
    public static let issuesURL = "https://github.com/jovylle/macwindowhopper/issues/new"

    /// True when the text has at least `minimumTextLength` non-space characters. Send is enabled only then.
    public static func canSend(_ text: String) -> Bool {
        text.filter { !$0.isWhitespace }.count >= minimumTextLength
    }

    /// The subject: the text on one line, cut to `subjectLimit` characters at a word boundary.
    public static func subject(for text: String) -> String {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard line.count > subjectLimit else { return line }
        let limit = line.index(line.startIndex, offsetBy: subjectLimit)
        // The next character is a space: the first `subjectLimit` characters end on a whole word.
        if line[limit] == " " {
            return String(line[..<limit])
        }
        let head = line[..<limit]
        if let space = head.lastIndex(of: " ") {
            let whole = String(head[..<space])
            if whole.count >= minimumSubjectLength {
                return whole
            }
        }
        // No usable boundary (one long word, or a very short first word): cut inside the word.
        return String(head)
    }

    /// The body: the text trimmed at both ends, padded when it is shorter than `minimumBodyLength`.
    public static func body(for text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count < minimumBodyLength else { return trimmed }
        return trimmed.isEmpty ? padding : trimmed + " " + padding
    }

    /// The payload for one report. `diagnostics` is nil when "Include diagnostics" is off. An empty or blank email is nil.
    public static func payload(text: String, email: String?, diagnostics: DiagnosticsSnapshot?) -> ReportPayload {
        let trimmedEmail = email?.trimmingCharacters(in: .whitespacesAndNewlines)
        let usableEmail: String? = (trimmedEmail?.isEmpty == false) ? trimmedEmail : nil
        return ReportPayload(
            subject: subject(for: text),
            body: body(for: text),
            email: usableEmail,
            context: diagnostics.map { DiagnosticsSummary.contextLine($0) }
        )
    }

    /// The exact bytes that are posted. Sorted keys and fixed formatting make the disclosure and the request match.
    public static func jsonData(_ payload: ReportPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(payload)
    }

    /// The text for "Copy report": the subject, the body, then the email and the context when they are present.
    public static func readableText(_ payload: ReportPayload, includeEmail: Bool = true) -> String {
        var lines = ["Subject: \(payload.subject)", "", payload.body]
        if includeEmail, let email = payload.email {
            lines += ["", "Email: \(email)"]
        }
        if let context = payload.context {
            lines += ["", "Diagnostics: \(context)"]
        }
        return lines.joined(separator: "\n")
    }

    /// The prefilled GitHub issue link. The title is the subject, the body is the readable text without the email,
    /// capped at `issueBodyLimit` characters.
    public static func githubIssueURL(_ payload: ReportPayload) -> URL? {
        var components = URLComponents(string: issuesURL)
        let body = String(readableText(payload, includeEmail: false).prefix(issueBodyLimit))
        components?.percentEncodedQueryItems = [
            URLQueryItem(name: "title", value: percentEncoded(payload.subject)),
            URLQueryItem(name: "body", value: percentEncoded(body)),
        ]
        return components?.url
    }

    /// Only unreserved characters are left as they are. "+" must be encoded: URLComponents would leave it, and GitHub
    /// reads a bare "+" in a query as a space.
    private static let unreservedCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"
    )

    private static func percentEncoded(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: unreservedCharacters) ?? ""
    }
}
