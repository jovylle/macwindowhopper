// DemoDiagnosticsRender.swift
// `MacWindowHopper --render-demo-diagnostics <output.png> [--secure-input]` draws the Diagnostics window with a fixed,
// made-up snapshot into a PNG at 2x, for design review. The default is a healthy Mac. --secure-input shows Secure Event
// Input held by "Terminal", the event tap silent, and three Option+Tab presses seen by the hotkey fallback. It reads no
// Accessibility state, no windows, no preferences and no running apps. main.swift runs it before NSApplication starts.
//
// Gotchas:
// - The view is hosted in a plain NSHostingView with no window and no live model, so nothing refreshes and no action runs.
//   The buttons are inert (DiagnosticsView.Actions.inert).
// - The pixels come from DemoRender.scaledBitmap, the same 2x capture the other demos use.
// - The render uses the dark appearance, like the other demos. The real window follows the system appearance.

import AppKit
import MacWindowHopperCore
import SwiftUI

enum DemoDiagnosticsRender {
    static let usage = "usage: MacWindowHopper --render-demo-diagnostics <output.png> [--secure-input]"

    /// Renders the window. `arguments` are the words after `--render-demo-diagnostics`. Returns the exit status.
    static func run(arguments: [String]) -> Int32 {
        guard let outputPath = arguments.first, !outputPath.hasPrefix("--") else {
            print(usage)
            return 2
        }
        let secure = arguments.contains("--secure-input")
        guard let appearance = NSAppearance(named: .darkAqua) else {
            print("The appearance could not be created.")
            return 1
        }

        let snapshot = secure ? secureInputSnapshot : healthySnapshot
        let checks = secure
            ? TriggerStats(keyListenerCount: 0, hotkeyCount: 3, isChecking: true)
            : TriggerStats()
        let view = DiagnosticsView(
            model: DiagnosticsModel(snapshot: snapshot),
            checks: checks,
            actions: .inert
        )
        .environment(\.colorScheme, .dark)
        let hosting = NSHostingView(rootView: view)
        hosting.appearance = appearance
        hosting.frame = NSRect(x: 0, y: 0, width: DiagnosticsView.width, height: 1000)
        hosting.layoutSubtreeIfNeeded()
        let height = ceil(hosting.fittingSize.height)
        let size = NSSize(width: DiagnosticsView.width, height: height)
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.layoutSubtreeIfNeeded()

        guard let bitmap = DemoRender.scaledBitmap(for: hosting, size: size) else {
            print("The bitmap could not be created.")
            return 1
        }
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            print("The PNG could not be encoded.")
            return 1
        }
        do {
            try png.write(to: URL(fileURLWithPath: outputPath))
        } catch {
            print("The PNG could not be written to \(outputPath): \(error.localizedDescription)")
            return 1
        }
        print("wrote \(outputPath) (\(bitmap.pixelsWide)x\(bitmap.pixelsHigh) px, \(secure ? "secure input" : "healthy"))")
        return 0
    }

    /// Everything fine, with a few windows dropped for reasons the listing shows.
    private static let healthySnapshot = DiagnosticsSnapshot(
        accessibilityGranted: true,
        eventTapActive: true,
        secureInputOn: false,
        optionTabHotkey: .registered,
        stickyHotkey: .registered,
        tapKeyCount: 0,
        hotkeyKeyCount: 0,
        listedWindows: 5,
        totalWindows: 8,
        rejectionCounts: ["minimized": 1, "system-app": 2],
        appVersion: "1.0.0",
        buildNumber: "1",
        osVersion: "15.6.0",
        architecture: "arm64"
    )

    /// Secure Event Input held by Terminal: the tap sees no keys, and the hotkey fallback has seen three presses.
    private static let secureInputSnapshot = DiagnosticsSnapshot(
        accessibilityGranted: true,
        eventTapActive: true,
        secureInputOn: true,
        secureInputHolder: "Terminal",
        optionTabHotkey: .registered,
        stickyHotkey: .registered,
        tapKeyCount: 0,
        hotkeyKeyCount: 3,
        listedWindows: 5,
        totalWindows: 8,
        rejectionCounts: ["minimized": 1, "system-app": 2],
        appVersion: "1.0.0",
        buildNumber: "1",
        osVersion: "15.6.0",
        architecture: "arm64"
    )
}
