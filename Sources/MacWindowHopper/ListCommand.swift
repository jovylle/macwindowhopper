// ListCommand.swift
// `MacWindowHopper --list` prints the windows the switcher would list for the screen under the pointer.
// `--list --all` prints every window Accessibility returned, with the first rule that rejected each one.
// It is a console diagnostic: it runs before NSApplication starts, shows no UI and changes nothing.
//
// Gotchas:
// - Uses the same WindowProvider.snapshot and WindowFilter.rejection as the switcher, so the output is what
//   the switcher does. Do not add a second copy of the rules here.
// - Accessibility is checked with AXIsProcessTrusted, not the prompting call, so the command never shows a
//   dialog. The grant belongs to the process that starts the command (the terminal or tool), not to the app.
// - Window titles are printed as they are. They are personal, so redact them before pasting output anywhere.
// - Windows that are not Accessibility windows of a regular app are not in the snapshot, so they never
//   appear with --all either. Own windows are skipped by the snapshot itself.

import AppKit
import MacWindowHopperCore

enum ListCommand {
    static let notTrustedMessage = "Accessibility is not granted for this process; grant it to the app that runs this command."

    /// Prints the listing and returns the exit status: 0 on success, 1 when windows cannot be read.
    static func run(all: Bool) -> Int32 {
        guard AXIsProcessTrusted() else {
            print(notTrustedMessage)
            return 1
        }
        guard let screen = WindowProvider.screenUnderPointer() else {
            print("No screen found.")
            return 1
        }
        print(report(windows: WindowProvider.snapshot(), screen: screen, all: all))
        return 0
    }

    /// The text `--list` prints: a header line, then one line per window (every window when `all` is true).
    static func report(windows: [SwitchableWindow], screen: NSScreen, all: Bool) -> String {
        let ownProcessID = WindowProvider.ownProcessID
        var listedCount = 0
        var lines: [String] = []

        for window in windows {
            let candidate = window.candidate
            let reason = WindowFilter.rejection(
                for: candidate,
                onScreen: screen.frame,
                ownProcessID: ownProcessID,
                options: .defaults
            )
            if reason == nil { listedCount += 1 }
            guard all || reason == nil else { continue }
            let status = reason.map { "REJECTED \($0.rawValue)" } ?? "LISTED"
            lines.append("\(status) | \(window.appName) | \(oneLine(candidate.title)) | window \(candidate.id) | \(describe(candidate.frame))")
        }

        let header = "screen \(describe(screen.frame)) (under the pointer); listed \(listedCount) of \(windows.count) windows"
        return ([header] + lines).joined(separator: "\n")
    }

    private static func describe(_ frame: CGRect) -> String {
        "frame \(Int(frame.minX.rounded())),\(Int(frame.minY.rounded())) \(Int(frame.width.rounded()))x\(Int(frame.height.rounded()))"
    }

    private static func oneLine(_ title: String) -> String {
        let flat = title.components(separatedBy: .newlines).joined(separator: " ")
        return flat.isEmpty ? "(no title)" : flat
    }
}
