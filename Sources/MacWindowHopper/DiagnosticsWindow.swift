// DiagnosticsWindow.swift
// The Diagnostics window: a verdict row, the findings from DiagnosticsVerdict (plain words and what to do), and the
// "Check your shortcut" box. It is SwiftUI in an NSWindow, 480 pt wide. The snapshot is read again once a second
// while the window is open.
//
// Gotchas:
// - The shortcut check runs only while the window is open and its box is on. Option+Tab then counts and does not open
//   the switcher. The box starts off, and closing the window turns it off (windowWillClose), so Option+Tab is never
//   left swallowed.
// - The check box names Option+Tab. A user whose hold key is Control sees the same counts for Control+Tab.
// - The window height follows its content (NSHostingController with preferredContentSize), because the findings list
//   and the check box change size.
// - The window activates the app before it orders front, as the Settings window does, or it would open behind the app
//   the user is in.
// - Re-arm triggers and Open Accessibility settings call the same actions as the menu. Open Accessibility settings only
//   opens the pane.
// - Copy diagnostics puts only DiagnosticsSummary.contextLine on the clipboard: versions, states and counts. It never
//   contains window titles.
// - The model keeps the last snapshot and publishes only when it changes, so the view is not redrawn every second for
//   nothing.

import AppKit
import Combine
import MacWindowHopperCore
import SwiftUI

/// The snapshot the window shows. `source` reads a fresh one; the render demo passes none and keeps its fixed values.
final class DiagnosticsModel: ObservableObject {
    @Published private(set) var snapshot: DiagnosticsSnapshot
    private let source: (() -> DiagnosticsSnapshot)?

    init(snapshot: DiagnosticsSnapshot, source: (() -> DiagnosticsSnapshot)? = nil) {
        self.snapshot = snapshot
        self.source = source
    }

    /// Reads a fresh snapshot and publishes it only when something changed.
    func refresh() {
        guard let source else { return }
        let next = source()
        if next != snapshot {
            snapshot = next
        }
    }
}

struct DiagnosticsView: View {
    static let width: CGFloat = 480

    /// What the buttons do. The render demo passes `inert`, which does nothing.
    struct Actions {
        let rearm: () -> Void
        let openAccessibility: () -> Void
        let copy: () -> Void
        let close: () -> Void

        static let inert = Actions(rearm: {}, openAccessibility: {}, copy: {}, close: {})
    }

    @ObservedObject var model: DiagnosticsModel
    @ObservedObject var checks: TriggerStats
    let actions: Actions

    var body: some View {
        let findings = DiagnosticsVerdict.findings(for: model.snapshot)
        let level = DiagnosticsVerdict.level(for: findings)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Circle()
                    .fill(color(for: level))
                    .frame(width: 10, height: 10)
                Text(DiagnosticsVerdict.headline(for: level))
                    .font(.headline)
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(findings.enumerated()), id: \.offset) { _, finding in
                    FindingRow(finding: finding)
                }
            }
            checkBox
            buttons
        }
        .padding(20)
        .frame(width: DiagnosticsView.width, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var checkBox: some View {
        GroupBox("Check your shortcut") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Test Option+Tab", isOn: checkBinding)
                Text("While this is on, Option+Tab is counted here and does not open the switcher. Option+Shift+V still opens it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if checks.isChecking {
                    Text("Press Option+Tab now.")
                        .font(.body.weight(.semibold))
                    CountLine(text: "Seen by key listener: \(checks.keyListenerCount)", seen: checks.keyListenerCount > 0)
                    CountLine(text: "Seen by hotkey fallback: \(checks.hotkeyCount)", seen: checks.hotkeyCount > 0)
                }
                HStack {
                    Spacer()
                    Button("Reset counts") {
                        checks.reset()
                    }
                    .disabled(checks.keyListenerCount == 0 && checks.hotkeyCount == 0)
                }
            }
            .padding(6)
        }
    }

    private var buttons: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Re-arm triggers", action: actions.rearm)
                Button("Open Accessibility settings", action: actions.openAccessibility)
            }
            HStack {
                Button("Copy diagnostics", action: actions.copy)
                Spacer()
                Button("Close", action: actions.close)
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    private var checkBinding: Binding<Bool> {
        Binding(
            get: { checks.isChecking },
            set: { checks.setChecking($0) }
        )
    }

    private func color(for level: DiagnosticsSeverity) -> Color {
        switch level {
        case .ok: return .green
        case .warning: return .orange
        case .problem: return .red
        }
    }
}

/// One finding: a coloured dot, the headline in bold, and the advice below it.
private struct FindingRow: View {
    let finding: DiagnosticsFinding

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.headline)
                    .font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(finding.advice)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var color: Color {
        switch finding.severity {
        case .ok: return .green
        case .warning: return .orange
        case .problem: return .red
        }
    }
}

/// A live counter line with a check mark once the count is above zero.
private struct CountLine: View {
    let text: String
    let seen: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: seen ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(seen ? Color.green : Color.secondary)
            Text(text)
                .monospacedDigit()
        }
    }
}

/// Owns the Diagnostics window. Created once and shown again; it is not released on close.
final class DiagnosticsWindowController: NSObject, NSWindowDelegate {
    private let stats: TriggerStats
    private let model: DiagnosticsModel
    private let rearm: () -> Void
    private let openAccessibility: () -> Void
    private var window: NSWindow?
    private var timer: Timer?

    /// `snapshot` reads the live state; `rearm` and `openAccessibility` are the menu's actions.
    init(
        stats: TriggerStats,
        snapshot: @escaping () -> DiagnosticsSnapshot,
        rearm: @escaping () -> Void,
        openAccessibility: @escaping () -> Void
    ) {
        self.stats = stats
        self.model = DiagnosticsModel(snapshot: DiagnosticsSnapshot(), source: snapshot)
        self.rearm = rearm
        self.openAccessibility = openAccessibility
        super.init()
    }

    /// Shows the window, creating it the first time, reads a fresh snapshot, and starts the 1 s refresh.
    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        model.refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.model.refresh()
        }
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        stats.setChecking(false)
        timer?.invalidate()
        timer = nil
    }

    private func makeWindow() -> NSWindow {
        let view = DiagnosticsView(
            model: model,
            checks: stats,
            actions: DiagnosticsView.Actions(
                rearm: rearm,
                openAccessibility: openAccessibility,
                copy: { [weak self] in self?.copyContext() },
                close: { [weak self] in self?.window?.performClose(nil) }
            )
        )
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable]
        window.title = "\(AppInfo.displayName) Diagnostics"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    /// Copies the one-line context (no window titles) for a bug report.
    private func copyContext() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(DiagnosticsSummary.contextLine(model.snapshot), forType: .string)
    }
}
