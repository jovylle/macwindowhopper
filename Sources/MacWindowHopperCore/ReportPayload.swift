// ReportPayload.swift
// The JSON body of a "Report a problem" request. Its keys are the supportdesk intake schema (POST /api/intake),
// which rejects unknown keys, so the stored properties here are the complete list. ReportBuilder fills it in.
//
// Gotchas:
// - Optional values that are nil are left out of the JSON (not sent as null). The synthesized Encodable does this.
// - There is no `website` field. It is the intake's honeypot, and a reporter must never fill it in.
// - `severity` is always "low". Reporters cannot choose a higher one.
// - `name` is part of the schema but the form has no name field, so it is always nil today.

public struct ReportPayload: Encodable, Equatable, Sendable {
    public let subject: String
    public let body: String
    public let email: String?
    public let name: String?
    public let severity: String = "low"
    /// The Diagnostics summary line, only when the user left "Include diagnostics" on.
    public let context: String?

    public init(subject: String, body: String, email: String? = nil, name: String? = nil, context: String? = nil) {
        self.subject = subject
        self.body = body
        self.email = email
        self.name = name
        self.context = context
    }
}
