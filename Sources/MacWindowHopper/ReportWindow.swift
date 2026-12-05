// ReportWindow.swift
// The "Report a problem" window: "What is not working?" (required), an optional email, Include diagnostics with a
// "Show what is sent" disclosure, and Send. With no endpoint configured, Send is replaced by Copy report and
// Open a GitHub issue. A sent report shows its id and a Close button. It is SwiftUI in an NSWindow, 480 pt wide.
//
// Gotchas:
// - The form has no window titles, app names or file paths. The disclosure prints ReportBuilder.jsonData, the exact body
//   Send posts, without the key header. The key is never shown anywhere.
// - Copy report writes the text to the pasteboard only when the button is pressed. Open a GitHub issue calls
//   NSWorkspace.open only when the button is pressed. Neither runs on its own.
// - The window activates the app before it orders front, as Settings and Diagnostics do, or it would open behind the
//   app the user is in.
// - Closing the window after a sent report clears the form (ReportModel.finishAfterSuccess). Closing after a failure
//   keeps the text. The window can be used for another report only after Close.
// - The view has no network code. Send calls ReportModel.send, which calls ReportSender.

import AppKit
import MacWindowHopperCore
import SwiftUI

struct ReportView: View {
    static let width: CGFloat = 480

    /// What the buttons do. The render demo passes `inert`, which does nothing.
    struct Actions {
        let send: () -> Void
        let copy: () -> Void
        let openIssue: () -> Void
        let close: () -> Void

        static let inert = Actions(send: {}, copy: {}, openIssue: {}, close: {})
    }

    @ObservedObject var model: ReportModel
    let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Report a problem")
                .font(.headline)
            if case .sent(let ticketID) = model.phase {
                sentContent(ticketID: ticketID)
            } else {
                form
                statusArea
                buttons
            }
        }
        .padding(20)
        .frame(width: ReportView.width, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("What is not working?")
                    .font(.body.weight(.semibold))
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $model.text)
                        .font(.body)
                        .frame(height: 96)
                    if model.text.isEmpty {
                        Text("A few words is enough")
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Email (optional, to get a reply)")
                    .font(.body.weight(.semibold))
                TextField("you@example.com", text: $model.email)
            }
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Include diagnostics", isOn: $model.includeDiagnostics)
                Text("Versions, the state of Accessibility and the shortcut, and window counts. "
                    + "No window titles, file paths or user name.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                DisclosureGroup("Show what is sent", isExpanded: $model.showsDisclosure) {
                    ScrollView {
                        Text(model.disclosureText)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 220)
                }
            }
        }
        .disabled(model.phase == .sending)
    }

    @ViewBuilder
    private var statusArea: some View {
        switch model.phase {
        case .editing, .sent:
            EmptyView()
        case .sending:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Sending...")
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                Text(message)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    fallbackButtons
                    Spacer()
                }
            }
        }
    }

    private var buttons: some View {
        HStack {
            if model.config == nil {
                fallbackButtons
                Spacer()
                Button("Cancel", action: actions.close)
                    .keyboardShortcut(.cancelAction)
            } else {
                Spacer()
                Button("Cancel", action: actions.close)
                    .keyboardShortcut(.cancelAction)
                Button("Send", action: actions.send)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!model.canSend)
            }
        }
    }

    /// Copy report and Open a GitHub issue. They keep the text and never send anything.
    private var fallbackButtons: some View {
        HStack {
            Button("Copy report", action: actions.copy)
                .disabled(!model.canCopyOrOpen)
            Button("Open a GitHub issue", action: actions.openIssue)
                .disabled(!model.canCopyOrOpen)
        }
    }

    private func sentContent(ticketID: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Thanks. Your report id is \(ticketID).")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Close", action: actions.close)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// Owns the Report window. Created once and shown again; it is not released on close.
final class ReportWindowController: NSObject, NSWindowDelegate {
    private let model: ReportModel
    private var window: NSWindow?

    /// `config` is nil when no endpoint is configured. `snapshot` reads the live diagnostics when they are on.
    init(config: ReportConfig?, defaults: UserDefaults?, snapshot: @escaping () -> DiagnosticsSnapshot) {
        self.model = ReportModel(config: config, defaults: defaults, snapshot: snapshot)
        super.init()
    }

    /// Shows the window, creating it the first time, reads a fresh diagnostics snapshot when they are on, and brings it
    /// to the front.
    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        model.refreshDiagnostics()
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        model.finishAfterSuccess()
    }

    private func makeWindow() -> NSWindow {
        let view = ReportView(
            model: model,
            actions: ReportView.Actions(
                send: { [weak self] in self?.model.send() },
                copy: { [weak self] in self?.copyReport() },
                openIssue: { [weak self] in self?.openIssue() },
                close: { [weak self] in self?.window?.performClose(nil) }
            )
        )
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable]
        window.title = "Report a problem"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    /// Copies the readable report (the email is included, because it stays on this Mac).
    private func copyReport() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(model.readableText, forType: .string)
    }

    /// Opens a prefilled GitHub issue in the browser. The email is not in it, because the issue is public.
    private func openIssue() {
        guard let url = model.issueURL else { return }
        NSWorkspace.shared.open(url)
    }
}
