// DemoRender.swift
// `MacWindowHopper --render-demo <output.png> [--dark|--light] [--search <query>]` draws the Hop Hints panel with
// fixed fake windows into a PNG at 2x, so the design can be reviewed without a real desktop. It reads no windows,
// takes no screenshot and shows no UI. main.swift runs it before NSApplication starts. --search draws the search
// state: the rows are filtered with the same WindowSearch.rank the app uses.
//
// Gotchas:
// - The rows use fake titles and placeholder icon squares. Nothing here calls Accessibility or touches an app.
// - --search needs a value. Without one the command prints the usage and exits 2.
// - The PNG is rendered with cacheDisplay into a bitmap that has twice the point size in pixels. If the system
//   gives a bitmap of another size, an explicit 2x bitmap is used instead.
// - Without a flag the dark palette is used.
// - The Settings form has its own render (DemoSettingsRender.swift). It reuses scaledBitmap from here.

import AppKit
import MacWindowHopperCore

enum DemoRender {
    static let usage = "usage: MacWindowHopper --render-demo <output.png> [--dark|--light] [--search <query>]"

    /// Renders the demo. `arguments` are the words after `--render-demo`. Returns the exit status.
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

        var content = sampleContent()
        if let flag = arguments.firstIndex(of: "--search") {
            guard arguments.indices.contains(flag + 1) else {
                print(usage)
                return 2
            }
            content = searchContent(content, query: arguments[flag + 1])
        }
        let size = HopPanelView.windowSize(for: content)
        let view = HopPanelView(frame: NSRect(origin: .zero, size: size))
        view.appearance = appearance
        view.configure(content, appearance: appearance)

        guard let bitmap = scaledBitmap(for: view, size: size) else {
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

    /// A bitmap of the view at 2x, drawn with cacheDisplay. Uses the view's own caching bitmap when it is 2x.
    static func scaledBitmap(for view: NSView, size: NSSize) -> NSBitmapImageRep? {
        let pixelsWide = Int((size.width * 2).rounded())
        let pixelsHigh = Int((size.height * 2).rounded())
        let bitmap: NSBitmapImageRep
        if let cached = view.bitmapImageRepForCachingDisplay(in: view.bounds), cached.pixelsWide == pixelsWide {
            bitmap = cached
        } else {
            guard let explicit = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: pixelsWide,
                pixelsHigh: pixelsHigh,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ) else {
                return nil
            }
            explicit.size = size
            bitmap = explicit
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }

    /// The sample content filtered by `query`, as the app shows it while searching: rows that match, the best match
    /// selected, and the query in the header.
    static func searchContent(_ content: HopPanelContent, query: String) -> HopPanelContent {
        let items = content.rows.map { SearchItem(title: $0.title, appName: $0.appName) }
        var filtered = content
        filtered.rows = WindowSearch.rank(query: query, items: items).map { content.rows[$0] }
        filtered.searchQuery = query
        filtered.selectedIndex = 0
        filtered.message = filtered.rows.isEmpty ? "No matching windows" : nil
        return filtered
    }

    /// Eight fake windows on a 1440x900 screen, with a mix of positions for the glyph (halves, quarters, full
    /// screen, and one window partly off the right edge). Every icon is a colored placeholder square.
    static func sampleContent() -> HopPanelContent {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let samples: [(title: String, app: String, initial: String, color: NSColor, frame: CGRect)] = [
            ("Weekly planning notes", "Notes", "N", NSColor(srgbRed: 0.96, green: 0.80, blue: 0.22, alpha: 1),
             CGRect(x: 0, y: 0, width: 720, height: 900)),
            ("Hop Hints design review", "Safari", "S", NSColor(srgbRed: 0.20, green: 0.55, blue: 0.95, alpha: 1),
             CGRect(x: 720, y: 0, width: 720, height: 900)),
            ("Inbox (3): Project review", "Mail", "M", NSColor(srgbRed: 0.30, green: 0.60, blue: 0.98, alpha: 1),
             CGRect(x: 720, y: 450, width: 720, height: 450)),
            ("~/src/macwindowhopper: zsh", "Terminal", "T", NSColor(srgbRed: 0.25, green: 0.25, blue: 0.27, alpha: 1),
             CGRect(x: 0, y: 0, width: 480, height: 450)),
            ("Landing page v2", "Figma", "F", NSColor(srgbRed: 0.62, green: 0.36, blue: 0.94, alpha: 1),
             CGRect(x: 0, y: 0, width: 1440, height: 900)),
            ("MacWindowHopper.xcodeproj", "Xcode", "X", NSColor(srgbRed: 0.12, green: 0.52, blue: 0.96, alpha: 1),
             CGRect(x: 0, y: 0, width: 960, height: 900)),
            ("# design | Slack", "Slack", "S", NSColor(srgbRed: 0.45, green: 0.22, blue: 0.55, alpha: 1),
             CGRect(x: 1040, y: 0, width: 400, height: 900)),
            ("Calendar: Week 42", "Calendar", "C", NSColor(srgbRed: 0.93, green: 0.27, blue: 0.27, alpha: 1),
             CGRect(x: 1200, y: 300, width: 600, height: 500)),
        ]
        let rows = samples.map { sample in
            HopRow(
                title: sample.title,
                appName: sample.app,
                icon: placeholderIcon(color: sample.color, initial: sample.initial),
                windowFrame: sample.frame
            )
        }
        return HopPanelContent(
            rows: rows,
            selectedIndex: 1,
            message: nil,
            screenName: "Built-in Display",
            screenFrame: screen,
            showsAccessibilityHint: false
        )
    }

    /// A 28 pt rounded square in `color` with the app's initial, used in place of real app icons.
    private static func placeholderIcon(color: NSColor, initial: String) -> NSImage {
        NSImage(size: NSSize(width: 28, height: 28), flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
            let text = NSAttributedString(
                string: initial,
                attributes: [.font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: NSColor.white]
            )
            let size = text.size()
            text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
            return true
        }
    }
}
