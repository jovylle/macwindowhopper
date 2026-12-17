// main.swift
// Entry point. Runs as an accessory app: no Dock icon, only the menu bar item. `switch` and `--list` are console
// commands (see SwitchCommand.swift and ListCommand.swift) and exit before NSApplication starts.
//
// Gotchas:
// - The delegate is a top-level constant on purpose: NSApplication holds its delegate weakly.
// - LSUIElement in Info.plist does the same for the .app; setting the policy here also covers `swift run`.
// - The console checks must stay above NSApplication.shared: starting the app would create the UI and triggers.
// - `switch` (`MacWindowHopper switch`, SwitchCommand.swift) opens the switcher in the running app, or launches it
//   through macwindowhopper://switch. It is only the second word, so `--list switch` stays a listing.
// - `--list [--all] [--screens all|current]` prints the listing (ListCommand.swift). `--screens` defaults to current.
// - `--render-demo <png> [--dark|--light] [--screens all|current] [--short-titles] [--preset <name>] [--hide <parts>]`
//   (DemoRender.swift) is checked here too, for the same reason. It draws fake windows to a PNG, reads no windows and
//   never starts the app.
// - `--render-demo-settings <png> [--dark|--light] [--section look]` (DemoSettingsRender.swift) renders the Settings
//   form with the default values, the same way, or only the Look section. It reads no preferences and no running apps.
// - `--diagnose` (DiagnoseCommand.swift) prints the Diagnostics findings and context line for this process, and
//   `--render-demo-diagnostics <png> [--secure-input]` (DemoDiagnosticsRender.swift) renders the Diagnostics window with
//   fixed values. Both are checked above NSApplication, like the others.
// - `--render-demo-report <png> [--sent|--error] [--no-endpoint]` (DemoReportRender.swift) renders the Report a problem
//   window with made-up text. It sends nothing and reads no endpoint from Info.plist.
// - `--render-icon <png>` (IconRender.swift) draws the 1024 x 1024 app icon into a PNG for scripts/make-icon.sh.

import AppKit

let arguments = CommandLine.arguments
if arguments.count > 1, arguments[1] == "switch" {
    exit(SwitchCommand.run())
}
if arguments.contains("--list") {
    guard let scope = ListCommand.screenScope(in: arguments) else {
        print(ListCommand.usage)
        exit(2)
    }
    exit(ListCommand.run(all: arguments.contains("--all"), scope: scope))
}
if arguments.contains("--diagnose") {
    exit(DiagnoseCommand.run())
}
if let flag = arguments.firstIndex(of: "--render-demo") {
    exit(DemoRender.run(arguments: Array(arguments[(flag + 1)...])))
}
if let flag = arguments.firstIndex(of: "--render-demo-settings") {
    exit(DemoSettingsRender.run(arguments: Array(arguments[(flag + 1)...])))
}
if let flag = arguments.firstIndex(of: "--render-demo-diagnostics") {
    exit(DemoDiagnosticsRender.run(arguments: Array(arguments[(flag + 1)...])))
}
if let flag = arguments.firstIndex(of: "--render-demo-report") {
    exit(DemoReportRender.run(arguments: Array(arguments[(flag + 1)...])))
}
if let flag = arguments.firstIndex(of: "--render-icon") {
    exit(IconRender.run(arguments: Array(arguments[(flag + 1)...])))
}

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.accessory)
application.run()
