// DemoSettingsRender.swift
// `MacWindowHopper --render-demo-settings <output.png> [--dark|--light] [--section look]` draws the Settings tabs with
// the default values into a PNG at 2x, for design review. Without a flag it draws the first tab (Look), which is the
// tab the window opens on. With `--section look` only the Look section is drawn (the preset cards and the Customize
// disclosure). It reads no preferences, no running apps and no screen; it shows no window. main.swift runs it before
// NSApplication starts.
//
// Gotchas:
// - The store is made with no storage (SettingsStore(defaults: nil)), so the defaults are shown even when the
//   real app has other values saved.
// - The running-apps list is empty, so the "Add app..." menu shows nothing from this machine.
// - The full view draws one tab only (a TabView draws its selected tab). The other tabs are not in the PNG.
// - The view is hosted in a plain NSHostingView with no window. Its pixels come from cacheDisplay at 2x
//   (DemoRender.scaledBitmap), the same way the panel demo works.
// - Without a flag the dark appearance is used.
// - --section takes only "look". Any other value prints the usage and exits 2.
// - The Look section is drawn inside its own Form with the same grouped style and tint, so it matches the Look tab.

import AppKit
import SwiftUI

enum DemoSettingsRender {
    static let usage = "usage: MacWindowHopper --render-demo-settings <output.png> [--dark|--light] [--section look]"

    /// Renders the Settings form. `arguments` are the words after `--render-demo-settings`. Returns the exit status.
    static func run(arguments: [String]) -> Int32 {
        guard let outputPath = arguments.first, !outputPath.hasPrefix("--") else {
            print(usage)
            return 2
        }
        let dark = !arguments.contains("--light")
        let appearanceName: NSAppearance.Name = dark ? .darkAqua : .aqua
        guard let appearance = NSAppearance(named: appearanceName) else {
            print("The appearance could not be created.")
            return 1
        }

        var lookOnly = false
        if let flag = arguments.firstIndex(of: "--section") {
            guard arguments.indices.contains(flag + 1), arguments[flag + 1] == "look" else {
                print(usage)
                return 2
            }
            lookOnly = true
        }

        let store = SettingsStore(defaults: nil)
        let view = formView(store: store, lookOnly: lookOnly)
            .environment(\.colorScheme, dark ? .dark : .light)
        let hosting = NSHostingView(rootView: view)
        hosting.appearance = appearance
        hosting.frame = NSRect(x: 0, y: 0, width: SettingsView.width, height: 1000)
        hosting.layoutSubtreeIfNeeded()
        let height = ceil(hosting.fittingSize.height)
        let size = NSSize(width: SettingsView.width, height: height)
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
        print("wrote \(outputPath) (\(bitmap.pixelsWide)x\(bitmap.pixelsHigh) px, \(dark ? "dark" : "light"))")
        return 0
    }

    /// The whole Settings form, or only the Look section in a Form of the same style.
    @ViewBuilder
    private static func formView(store: SettingsStore, lookOnly: Bool) -> some View {
        if lookOnly {
            Form {
                LookSection(store: store)
            }
            .formStyle(.grouped)
            .tint(SettingsView.accent)
            .frame(width: SettingsView.width)
        } else {
            SettingsView(store: store, arrangement: ArrangementStore(defaults: nil), runningApps: { _ in [] })
        }
    }
}
