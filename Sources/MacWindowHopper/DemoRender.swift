// DemoRender.swift
// `MacWindowHopper --render-demo <output.png> [--dark|--light] [--screens all|current] [--short-titles]
// [--preset <name>] [--hide <parts>] [--selected <n>] [--rows <n>] [--view cards|list]` draws the Hop Hints panel with fixed fake windows
// into a PNG at 2x, so the design can be reviewed without a real desktop. It reads no windows, takes no screenshot and
// shows no UI. main.swift runs it before NSApplication starts. --screens all draws rows from two fake screens (the second
// one left of the primary, with negative x) with screen chips. --short-titles draws three short titles, so the panel sits
// at its minimum width (footer check). --preset draws the panel with that look (LookPreset: hop, compact, mono, ocean,
// paper, neon) and its density, glyph and app name. --hide switches parts off, as the Show settings do: a comma list of
// header, hints (hint letters), icon, appname, glyph, chip and footer (key hints). The title is always drawn.
// --selected <n> moves the selection to row n (0-based; the default is 1, as before). --rows <n> draws the first n fake
// rows (the default is every row). Both are for the demo video frames (scripts/export-demo-frames.sh).
// --view cards draws the card grid (HopCardView); without it the list is drawn, so the default render and its hash do not change.
//
// Gotchas:
// - The rows use fake titles and placeholder icon squares. Nothing here calls Accessibility or touches an app.
// - A --screens value that is not all or current, a --preset that is not a look, or a --hide with a name that is not
//   one of the parts, prints the usage and exits 2. --hide needs a value.
// - --selected and --rows need a whole number, or the usage is printed and the exit status is 2. Out of range values
//   are clamped, not refused: the selection to the rows drawn, and --rows to 1 ... 8. --rows is applied after
//   --short-titles, so it can only shorten that list. The default render does not change without the new flags.
// - The PNG is rendered with cacheDisplay into a bitmap that has twice the point size in pixels. If the system
//   gives a bitmap of another size, an explicit 2x bitmap is used instead.
// - Without a flag the dark palette is used.
// - The Settings form has its own render (DemoSettingsRender.swift). It reuses scaledBitmap from here.
// - --view with a value that is not cards or list prints the usage and exits 2. --view needs a value.
// - --preset with a name that is not a look prints the usage and exits 2. Without it the hop look is drawn, so the
//   default render does not change.

import AppKit
import MacWindowHopperCore

enum DemoRender {
    static let usage = """
        usage: MacWindowHopper --render-demo <output.png> [--dark|--light] \
        [--screens all|current] [--short-titles] [--preset <name>] \
        [--hide header,hints,icon,appname,glyph,chip,footer] [--selected <n>] [--rows <n>] [--view cards|list]
        """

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

        guard let scope = ListCommand.screenScope(in: arguments) else {
            print(usage)
            return 2
        }
        var layout = HopLayout()
        if let flag = arguments.firstIndex(of: "--preset") {
            guard arguments.indices.contains(flag + 1), let look = LookPreset(rawValue: arguments[flag + 1]) else {
                print(usage)
                return 2
            }
            layout = HopLayout(look: look)
        }
        if let flag = arguments.firstIndex(of: "--view") {
            guard arguments.indices.contains(flag + 1),
                  let style = AppSettings.ViewStyle(rawValue: arguments[flag + 1]) else {
                print(usage)
                return 2
            }
            layout.viewStyle = style
        }
        if let flag = arguments.firstIndex(of: "--hide") {
            guard arguments.indices.contains(flag + 1),
                  hide(arguments[flag + 1], in: &layout.parts) else {
                print(usage)
                return 2
            }
        }
        var selected = 1
        if let flag = arguments.firstIndex(of: "--selected") {
            guard arguments.indices.contains(flag + 1), let value = Int(arguments[flag + 1]) else {
                print(usage)
                return 2
            }
            selected = value
        }
        var rowCount: Int?
        if let flag = arguments.firstIndex(of: "--rows") {
            guard arguments.indices.contains(flag + 1), let value = Int(arguments[flag + 1]) else {
                print(usage)
                return 2
            }
            rowCount = value
        }
        let content = sampleContent(
            scope: scope,
            shortTitles: arguments.contains("--short-titles"),
            layout: layout,
            selected: selected,
            rowCount: rowCount
        )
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

    /// Switches off the parts named in `list` (a comma list of header, hints, icon, appname, glyph, chip, footer).
    /// Returns false when a name is not one of them, so the caller can print the usage.
    static func hide(_ list: String, in parts: inout PanelLayout) -> Bool {
        for name in list.split(separator: ",").map(String.init) {
            switch name {
            case "header": parts.showsHeader = false
            case "hints": parts.showsHintLetters = false
            case "icon": parts.showsAppIcon = false
            case "appname": parts.showsAppName = false
            case "glyph": parts.showsGlyph = false
            case "chip": parts.showsScreenChip = false
            case "footer": parts.showsKeyHints = false
            default: return false
            }
        }
        return true
    }

    /// The primary display: 1440x900 at the origin.
    static let primaryScreen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    /// A second display left of the primary (negative x), used by --screens all.
    static let secondScreen = CGRect(x: -1920, y: 0, width: 1920, height: 1080)

    /// One fake window: its title, app, placeholder icon, frame in Cocoa coordinates, and screen (1 or 2).
    struct DemoWindow {
        let title: String
        let app: String
        let initial: String
        let color: NSColor
        let frame: CGRect
        let screen: Int
        let screenFrame: CGRect
    }

    /// Eight fake windows on the primary screen, with a mix of positions for the glyph (halves, quarters, full
    /// screen, and one window partly off the right edge). Every icon is a colored placeholder square.
    static let primaryWindows: [DemoWindow] = [
        demo("Weekly planning notes", "Notes", "N", (0.96, 0.80, 0.22), CGRect(x: 0, y: 0, width: 720, height: 900), 1, primaryScreen),
        demo("Hop Hints design review", "Safari", "S", (0.20, 0.55, 0.95), CGRect(x: 720, y: 0, width: 720, height: 900), 1, primaryScreen),
        demo("Inbox (3): Project review", "Mail", "M", (0.30, 0.60, 0.98), CGRect(x: 720, y: 450, width: 720, height: 450), 1, primaryScreen),
        demo("~/src/macwindowhopper: zsh", "Terminal", "T", (0.25, 0.25, 0.27), CGRect(x: 0, y: 0, width: 480, height: 450), 1, primaryScreen),
        demo("Landing page v2", "Figma", "F", (0.62, 0.36, 0.94), CGRect(x: 0, y: 0, width: 1440, height: 900), 1, primaryScreen),
        demo("MacWindowHopper.xcodeproj", "Xcode", "X", (0.12, 0.52, 0.96), CGRect(x: 0, y: 0, width: 960, height: 900), 1, primaryScreen),
        demo("# design | Slack", "Slack", "S", (0.45, 0.22, 0.55), CGRect(x: 1040, y: 0, width: 400, height: 900), 1, primaryScreen),
        demo("Calendar: Week 42", "Calendar", "C", (0.93, 0.27, 0.27), CGRect(x: 1200, y: 300, width: 600, height: 500), 1, primaryScreen),
    ]

    /// Seven fake windows on two screens, interleaved as a recency list would be. Screen 2 is the one left of the
    /// primary, so its frames have negative x.
    static let allScreenWindows: [DemoWindow] = [
        primaryWindows[0],
        demo("Playlist: Focus", "Music", "M", (0.98, 0.30, 0.45), CGRect(x: -1920, y: 0, width: 960, height: 1080), 2, secondScreen),
        primaryWindows[1],
        demo("Q3 report.pdf", "Preview", "P", (0.40, 0.70, 0.45), CGRect(x: -960, y: 540, width: 960, height: 540), 2, secondScreen),
        primaryWindows[2],
        demo("Messages", "Messages", "M", (0.25, 0.80, 0.40), CGRect(x: -1400, y: 100, width: 800, height: 600), 2, secondScreen),
        primaryWindows[3],
    ]

    /// The fake panel content. `scope` .allScreens shows the rows of both screens with chips. `shortTitles` shows
    /// three windows titled by app name, so the panel is at its minimum width. `selected` is the selected row and
    /// `rowCount` the number of rows to draw; both are clamped (see clampedRowCount and clampedSelection).
    static func sampleContent(
        scope: ScreenScope = .currentScreen,
        shortTitles: Bool = false,
        layout: HopLayout = HopLayout(),
        selected: Int = 1,
        rowCount: Int? = nil
    ) -> HopPanelContent {
        let showsNumbers = scope == .allScreens
        var windows = showsNumbers ? allScreenWindows : primaryWindows
        if shortTitles {
            windows = Array(windows.prefix(3))
        }
        if let rowCount = rowCount {
            windows = Array(windows.prefix(clampedRowCount(rowCount)))
        }
        let rows = windows.map { window in
            row(window, title: shortTitles ? window.app : window.title, screenNumber: showsNumbers ? window.screen : nil)
        }
        return HopPanelContent(
            rows: rows,
            selectedIndex: clampedSelection(selected, rows: rows.count),
            message: nil,
            screenName: "Built-in Display",
            showsAccessibilityHint: false,
            layout: layout,
            showsScreenNumbers: showsNumbers
        )
    }

    /// The number of rows --rows may ask for: 1 to 8, the eight fake windows on the primary screen.
    static func clampedRowCount(_ value: Int) -> Int {
        min(max(value, 1), 8)
    }

    /// The selected row for `rows` drawn rows: 0 ... rows - 1. The default 1 stays 1 with two or more rows.
    static func clampedSelection(_ value: Int, rows: Int) -> Int {
        min(max(value, 0), max(rows - 1, 0))
    }

    /// Three fake windows with the header left at "This screen": the miniature each look card shows in Settings.
    static func miniatureContent(layout: HopLayout) -> HopPanelContent {
        HopPanelContent(
            rows: primaryWindows.prefix(3).map { row($0, title: $0.title, screenNumber: nil) },
            selectedIndex: 1,
            message: nil,
            screenName: nil,
            showsAccessibilityHint: false,
            layout: layout
        )
    }

    /// The row for one fake window, with its placeholder icon.
    private static func row(_ window: DemoWindow, title: String, screenNumber: Int?) -> HopRow {
        HopRow(
            title: title,
            appName: window.app,
            icon: placeholderIcon(color: window.color, initial: window.initial),
            windowFrame: window.frame,
            screenFrame: window.screenFrame,
            screenNumber: screenNumber
        )
    }

    /// A DemoWindow with the color given as sRGB components.
    private static func demo(
        _ title: String,
        _ app: String,
        _ initial: String,
        _ rgb: (Double, Double, Double),
        _ frame: CGRect,
        _ screen: Int,
        _ screenFrame: CGRect
    ) -> DemoWindow {
        DemoWindow(
            title: title,
            app: app,
            initial: initial,
            color: NSColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1),
            frame: frame,
            screen: screen,
            screenFrame: screenFrame
        )
    }

    /// A 28 pt rounded square in `color` with the app's initial, used in place of real app icons.
    static func placeholderIcon(color: NSColor, initial: String) -> NSImage {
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
