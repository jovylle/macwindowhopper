// ReportModel.swift
// The state of the "Report a problem" form: the text, the optional email, the Include diagnostics choice, the
// disclosure, and the phase of a send (editing, sending, sent, failed). It builds the payload from those values, and
// Send posts exactly the bytes that the disclosure shows.
//
// Gotchas:
// - The diagnostics snapshot is read when the window opens and when "Include diagnostics" is turned on. Send uses that
//   same snapshot, so the disclosure and the request show the same facts. Reading it walks the windows, so it is not
//   read again on each keystroke.
// - The email is remembered under SettingsKey.reportEmail when Send is pressed, and removed when the field is blank.
//   It is prefilled the next time the window opens. It is sent only as part of a report, while it is in the field.
// - Send does nothing unless there is a config, the text passes ReportBuilder.canSend, and no send is in flight.
// - A sent report keeps its id until the window closes (finishAfterSuccess). A failed one keeps the text.
// - The Task that sends hops back to the main actor before it changes the phase.

import Combine
import Foundation
import MacWindowHopperCore

final class ReportModel: ObservableObject {
    enum Phase: Equatable {
        case editing
        case sending
        case sent(ticketID: String)
        case failed(message: String)
    }

    @Published var text: String
    @Published var email: String
    @Published var showsDisclosure = false
    @Published var includeDiagnostics = true {
        didSet {
            guard includeDiagnostics != oldValue else { return }
            refreshDiagnostics()
        }
    }
    @Published private(set) var phase: Phase
    /// The snapshot the report uses. Nil while "Include diagnostics" is off.
    @Published private(set) var diagnostics: DiagnosticsSnapshot?

    /// nil when no endpoint is configured: the window then offers Copy report and Open a GitHub issue only.
    let config: ReportConfig?
    /// nil means no storage: the email is neither read nor remembered (the render demo uses this).
    private let defaults: UserDefaults?
    private let readSnapshot: () -> DiagnosticsSnapshot

    init(
        config: ReportConfig?,
        defaults: UserDefaults?,
        snapshot: @escaping () -> DiagnosticsSnapshot,
        text: String = "",
        phase: Phase = .editing
    ) {
        self.config = config
        self.defaults = defaults
        self.readSnapshot = snapshot
        self.text = text
        self.phase = phase
        self.email = defaults?.string(forKey: SettingsKey.reportEmail) ?? ""
    }

    // MARK: What the form shows and sends

    var canSend: Bool {
        guard config != nil, phase == .editing || isFailed else { return false }
        return ReportBuilder.canSend(text)
    }

    /// Copy report and Open a GitHub issue need the same minimum text as Send.
    var canCopyOrOpen: Bool {
        ReportBuilder.canSend(text)
    }

    var payload: ReportPayload {
        ReportBuilder.payload(text: text, email: email, diagnostics: diagnostics)
    }

    /// The exact JSON that Send posts, without the key header.
    var disclosureText: String {
        guard let data = try? ReportBuilder.jsonData(payload) else {
            return "The report could not be encoded."
        }
        return String(decoding: data, as: UTF8.self)
    }

    var readableText: String {
        ReportBuilder.readableText(payload)
    }

    var issueURL: URL? {
        ReportBuilder.githubIssueURL(payload)
    }

    // MARK: Actions

    /// Reads a fresh snapshot when diagnostics are on, and clears it when they are off.
    func refreshDiagnostics() {
        diagnostics = includeDiagnostics ? readSnapshot() : nil
    }

    /// Posts the report. The request is built from the same payload the disclosure shows.
    func send() {
        guard canSend, let config else { return }
        rememberEmail()
        guard let body = try? ReportBuilder.jsonData(payload),
              let request = ReportRequest.make(endpoint: config.endpoint, key: config.key, body: body)
        else {
            phase = .failed(message: ReportResponse.genericMessage)
            return
        }
        phase = .sending
        Task { @MainActor in
            let result = await ReportSender.send(request)
            self.apply(result)
        }
    }

    /// Clears the form after a sent report, so the next report starts empty. Called when the window closes.
    func finishAfterSuccess() {
        guard case .sent = phase else { return }
        text = ""
        phase = .editing
    }

    private var isFailed: Bool {
        if case .failed = phase { return true }
        return false
    }

    private func apply(_ result: ReportSendResult) {
        switch result {
        case .sent(let ticketID):
            phase = .sent(ticketID: ticketID)
        case .failed(let message):
            phase = .failed(message: message)
        }
    }

    private func rememberEmail() {
        guard let defaults else { return }
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            defaults.removeObject(forKey: SettingsKey.reportEmail)
        } else {
            defaults.set(trimmed, forKey: SettingsKey.reportEmail)
        }
    }
}
