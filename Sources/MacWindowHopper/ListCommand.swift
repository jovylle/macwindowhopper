// ListCommand.swift
// `MacWindowHopper --list` prints the windows the switcher would list for the screen under the pointer.
// `--list --screens all` lists every screen instead. `--list --all` prints every window Accessibility returned,
// with the first rule that rejected each one. Each line names the window's screen ("screen <n>", counted from the
// order of NSScreen.screens). It is a console diagnostic: it runs before NSApplication starts, shows no UI and
// changes nothing.
//
// Gotchas:
// - Uses the same WindowProvider.snapshot and WindowFilter.rejection as the switcher, so the output is what
//   the switcher does. Do not add a second copy of the rules here.
// - Accessibility is checked with AXIsProcessTrusted, not the prompting call, so the command never shows a
//   dialog. The grant belongs to the process that starts the command (the terminal or tool), not to the app.
// - Window titles are printed as they are. They are personal, so redact them before pasting output anywhere.
// - Windows that are not Accessibility windows of a regular app are not in the snapshot, so they never
//   appear with --all either. Own windows are skipped by the snapshot itself.
// - --screens takes "all" or "current" and defaults to current. A missing or unknown value makes the caller
//   print the usage and exit 2 (main.swift, DemoRender). The same flag is read by --render-demo.

import AppKit
import MacWindowHopperCore

enum ListCommand {
    static let notTrustedMessage = "Accessibility is not granted for this process; grant it to the app that runs this command."
    static let usage = "usage: MacWindowHopper --list [--all] [--screens all|current]"

    /// Prints the listing and returns the exit status: 0 on success, 1 when windows cannot be read.
    static func run(all: Bool, scope: ScreenScope) -> Int32 {
        guard AXIsProcessTrusted() else {
            print(notTrustedMessage)
            return 1
        }
        let screens = NSScreen.screens
        guard let pointer = WindowProvider.screenUnderPointer() else {
            print("No screen found.")
            return 1
        }
        let pointerIndex = screens.firstIndex(where: { $0 === pointer }) ?? -1
        print(report(windows: WindowProvider.snapshot(), screens: screens, pointerIndex: pointerIndex, scope: scope, all: all))
        return 0
    }

    /// The scope named by `--screens all|current` in `arguments`. Absent means current. A missing value or an
    /// unknown word returns nil.
    static func screenScope(in arguments: [String]) -> ScreenScope? {
        guard let flag = arguments.firstIndex(of: "--screens") else { return .currentScreen }
        guard arguments.indices.contains(flag + 1) else { return nil }
        switch arguments[flag + 1] {
        case "all": return .allScreens
        case "current": return .currentScreen
        default: return nil
        }
    }

    /// The text `--list` prints: a header, the screens when every screen is listed, then one line per window (every
    /// window when `all` is true). `pointerIndex` is the screen under the pointer, or out of range when none is.
    static func report(
        windows: [SwitchableWindow],
        screens: [NSScreen],
        pointerIndex: Int,
        scope: ScreenScope,
        all: Bool
    ) -> String {
        let ownProcessID = WindowProvider.ownProcessID
        let frames = screens.map(\.frame)
        var options = WindowFilterOptions.defaults
        options.screenScope = scope
        var listedCount = 0
        var lines: [String] = []

        for window in windows {
            let candidate = window.candidate
            let reason = WindowFilter.rejection(
                for: candidate,
                screens: frames,
                pointerScreenIndex: pointerIndex,
                ownProcessID: ownProcessID,
                options: options
            )
            if reason == nil { listedCount += 1 }
            guard all || reason == nil else { continue }
            let status = reason.map { "REJECTED \($0.rawValue)" } ?? "LISTED"
            let screen = WindowFilter.screenIndex(containing: candidate, screens: frames)
                .map { "screen \($0 + 1)" } ?? "screen none"
            lines.append("\(status) | \(window.appName) | \(oneLine(candidate.title)) | window \(candidate.id) | \(screen) | \(describe(candidate.frame))")
        }

        let header: String
        var screenLines: [String] = []
        if scope == .allScreens {
            header = "all \(screens.count) screens; listed \(listedCount) of \(windows.count) windows"
            screenLines = frames.enumerated().map { index, frame in
                let marker = index == pointerIndex ? " (under the pointer)" : ""
                return "screen \(index + 1) \(describe(frame))\(marker)"
            }
        } else {
            let pointerText = frames.indices.contains(pointerIndex) ? describe(frames[pointerIndex]) : "none"
            header = "screen \(pointerText) (under the pointer); listed \(listedCount) of \(windows.count) windows"
        }
        return ([header] + screenLines + lines).joined(separator: "\n")
    }

    private static func describe(_ frame: CGRect) -> String {
        "frame \(Int(frame.minX.rounded())),\(Int(frame.minY.rounded())) \(Int(frame.width.rounded()))x\(Int(frame.height.rounded()))"
    }

    private static func oneLine(_ title: String) -> String {
        let flat = title.components(separatedBy: .newlines).joined(separator: " ")
        return flat.isEmpty ? "(no title)" : flat
    }
}
