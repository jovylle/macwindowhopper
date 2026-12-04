// DemoReportRender.swift
// `MacWindowHopper --render-demo-report <output.png> [--sent|--error] [--no-endpoint]` draws the Report window into a PNG
// at 2x, for design review. The default is the form with a sample report, the diagnostics disclosure open, and Send.
// --no-endpoint shows the state with no endpoint (Copy report and Open a GitHub issue in place of Send). --sent shows
// the success state with a made-up id. --error shows a failed send with the two fallback buttons.
// It reads no Accessibility state, no windows, no preferences, no Info.plist and no running apps, and sends nothing.
// main.swift runs it before NSApplication starts.
//
// Gotchas:
// - The endpoint and key are placeholders. Neither appears in the picture: the disclosure shows the body only, and the
//   key is a header. The model is built with no storage, so the remembered email is never read.
// - The view is hosted in a plain NSHostingView with no window and no live model. The buttons are inert
//   (ReportView.Actions.inert), and no send can start.
// - The disclosure is opened before the first layout, because the render has no clicks.
// - The pixels come from DemoRender.scaledBitmap, the same 2x capture the other demos use. The dark appearance is used.

import AppKit
import MacWindowHopperCore
import SwiftUI

enum DemoReportRender {
    static let usage = "usage: MacWindowHopper --render-demo-report <output.png> [--sent|--error] [--no-endpoint]"
    static let sampleText = "Option+Tab shows nothing when I am in Terminal"

    /// Renders the window. `arguments` are the words after `--render-demo-report`. Returns the exit status.
    static func run(arguments: [String]) -> Int32 {
        guard let outputPath = arguments.first, !outputPath.hasPrefix("--") else {
            print(usage)
            return 2
        }
        guard let appearance = NSAppearance(named: .darkAqua) else {
            print("The appearance could not be created.")
            return 1
        }

        let phase: ReportModel.Phase
        if arguments.contains("--sent") {
            phase = .sent(ticketID: "t-1042")
        } else if arguments.contains("--error") {
            phase = .failed(message: ReportResponse.unreachableMessage)
        } else {
            phase = .editing
        }
        let noEndpoint = arguments.contains("--no-endpoint")
        let config: ReportConfig? = noEndpoint ? nil : demoConfig()
        if !noEndpoint && config == nil {
            print("The demo endpoint could not be created.")
            return 1
        }

        let model = ReportModel(
            config: config,
            defaults: nil,
            snapshot: { healthySnapshot },
            text: sampleText,
            phase: phase
        )
        model.refreshDiagnostics()
        model.showsDisclosure = true

        let view = ReportView(model: model, actions: .inert)
            .environment(\.colorScheme, .dark)
        let hosting = NSHostingView(rootView: view)
        hosting.appearance = appearance
        hosting.frame = NSRect(x: 0, y: 0, width: ReportView.width, height: 1000)
        hosting.layoutSubtreeIfNeeded()
        let height = ceil(hosting.fittingSize.height)
        let size = NSSize(width: ReportView.width, height: height)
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
        let endpointText = noEndpoint ? "no endpoint" : "endpoint set"
        print("wrote \(outputPath) (\(bitmap.pixelsWide)x\(bitmap.pixelsHigh) px, \(describe(phase)), \(endpointText))")
        return 0
    }

    /// A placeholder endpoint and key. The demo never sends, so these only make the Send button show.
    private static func demoConfig() -> ReportConfig? {
        guard let endpoint = URL(string: "https://support.example.com/api/intake") else { return nil }
        return ReportConfig(endpoint: endpoint, key: "demo-placeholder")
    }

    private static func describe(_ phase: ReportModel.Phase) -> String {
        switch phase {
        case .editing: return "form"
        case .sending: return "sending"
        case .sent: return "sent"
        case .failed: return "error"
        }
    }

    /// Fixed made-up facts for the disclosure. No window titles, no app names.
    private static let healthySnapshot = DiagnosticsSnapshot(
        accessibilityGranted: true,
        eventTapActive: true,
        secureInputOn: false,
        optionTabHotkey: .registered,
        stickyHotkey: .registered,
        listedWindows: 5,
        totalWindows: 8,
        rejectionCounts: ["minimized": 1, "system-app": 2],
        appVersion: "1.0.0",
        buildNumber: "1",
        osVersion: "15.6.0",
        architecture: "arm64"
    )
}
