// main.swift
// Entry point. Runs as an accessory app: no Dock icon, only the menu bar item.
//
// Gotchas:
// - The delegate is a top-level constant on purpose: NSApplication holds its delegate weakly.
// - LSUIElement in Info.plist does the same for the .app; setting the policy here also covers `swift run`.

import AppKit

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.accessory)
application.run()
