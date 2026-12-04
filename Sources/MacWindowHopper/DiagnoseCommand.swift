// DiagnoseCommand.swift
// `MacWindowHopper --diagnose` prints the findings and the context line from a snapshot of this command's process:
// Accessibility, Secure Event Input and its holder, the window listing, and the version facts. It is a console check:
// it runs before NSApplication starts, shows no UI and changes nothing. It prints no window titles.
//
// Gotchas:
// - The event tap and the hotkeys run only inside the app. This command does not start them, so it reports the tap as
//   inactive and the hotkeys as not attempted. The note printed first says so. Read those from the menu or the
//   Diagnostics window of the running app.
// - Accessibility is checked with AXIsProcessTrusted, not the prompting call, so the command never shows a dialog. The
//   grant belongs to the process that starts the command (the terminal or tool). Without it the command prints the same
//   line as --list and exits 1.
// - The findings and the text come from Core (DiagnosticsVerdict, DiagnosticsSummary). This file only collects.

import AppKit
import MacWindowHopperCore

enum DiagnoseCommand {
    static let note = """
        This command checks Accessibility, Secure Event Input, the windows and the versions of this process. The event tap \
        and the hotkeys run only inside the running app, so they show as not running here.
        """

    /// Prints the report and returns the exit status: 0 on success, 1 when Accessibility is not granted for this process.
    static func run() -> Int32 {
        guard AXIsProcessTrusted() else {
            print(ListCommand.notTrustedMessage)
            return 1
        }
        let snapshot = DiagnosticsCollector.snapshot(
            eventTapActive: false,
            optionTabStatus: nil,
            stickyStatus: nil,
            checks: TriggerStats(),
            filterOptions: WindowFilterOptions.defaults
        )
        print(note)
        print(DiagnosticsSummary.report(snapshot))
        return 0
    }
}
