// main.swift
// Entry point. Runs as an accessory app: no Dock icon, only the menu bar item. `--list` is a console
// diagnostic (see ListCommand.swift) and exits before NSApplication starts.
//
// Gotchas:
// - The delegate is a top-level constant on purpose: NSApplication holds its delegate weakly.
// - LSUIElement in Info.plist does the same for the .app; setting the policy here also covers `swift run`.
// - The --list check must stay above NSApplication.shared: starting the app would create the UI and triggers.

import AppKit

let arguments = CommandLine.arguments
if arguments.contains("--list") {
    exit(ListCommand.run(all: arguments.contains("--all")))
}

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.accessory)
application.run()
