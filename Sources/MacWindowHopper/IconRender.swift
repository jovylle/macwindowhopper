// IconRender.swift
// `MacWindowHopper --render-icon <output.png>` draws the 1024 x 1024 app icon into a PNG. scripts/make-icon.sh runs it,
// then sips and iconutil turn the PNG into Resources/AppIcon.icns. It reads no windows, takes no screenshot, shows no UI
// and sends nothing. main.swift runs it before NSApplication starts.
//
// The drawing follows the Hop Hints panel: a rounded square with three rows, a keycap at the left of each, and the middle
// row selected in amber.
//
// Gotchas:
// - The artwork is drawn at 824 x 824 px with a 100 px margin, like other macOS icons, so it does not look oversized in the Dock.
// - The bitmap is created by hand with exactly 1024 x 1024 pixels, so the PNG size does not depend on the screen scale.
// - Coordinates are pixels with the origin at the bottom left (no flipping), so the top row has the largest y.
// - The keycap letter uses the system monospaced font, bold. On macOS 13 and later that is SF Mono.
// - Nothing is read from disk except the output path. The icon can be rebuilt offline with scripts/make-icon.sh.

import AppKit

enum IconRender {
    static let usage = "usage: MacWindowHopper --render-icon <output.png>"
    static let canvas: CGFloat = 1024

    /// Renders the icon. `arguments` are the words after `--render-icon`. Returns the exit status.
    static func run(arguments: [String]) -> Int32 {
        guard let outputPath = arguments.first, !outputPath.hasPrefix("--") else {
            print(usage)
            return 2
        }
        let pixels = Int(canvas)
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels,
            pixelsHigh: pixels,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 32
        ) else {
            print("The bitmap could not be created.")
            return 1
        }
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
            print("The graphics context could not be created.")
            return 1
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        // macOS app icons leave a margin: the artwork is 824 x 824 px, centered in the 1024 px canvas.
        let inset = NSAffineTransform()
        inset.translateX(by: 100, yBy: 100)
        inset.scale(by: 824 / canvas)
        inset.concat()
        draw()
        NSGraphicsContext.restoreGraphicsState()

        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            print("The PNG could not be encoded.")
            return 1
        }
        do {
            try png.write(to: URL(fileURLWithPath: outputPath))
        } catch {
            print("The PNG could not be written: \(error.localizedDescription)")
            return 1
        }
        print("rendered \(outputPath) (\(pixels) x \(pixels) px)")
        return 0
    }

    // MARK: - Drawing

    private static func draw() {
        let full = NSRect(x: 0, y: 0, width: canvas, height: canvas)
        let radius = canvas * 0.224
        color(0x15130F).setFill()
        NSBezierPath(roundedRect: full, xRadius: radius, yRadius: radius).fill()

        // Inner highlight: a stroke 1% of the canvas wide, just inside the edge.
        let strokeWidth = canvas * 0.01
        let highlight = NSBezierPath(
            roundedRect: full.insetBy(dx: strokeWidth / 2, dy: strokeWidth / 2),
            xRadius: radius - strokeWidth / 2,
            yRadius: radius - strokeWidth / 2
        )
        highlight.lineWidth = strokeWidth
        color(0x2B2822).setStroke()
        highlight.stroke()

        // Three rows, centered vertically. The middle row is the selected one.
        let rowHeight: CGFloat = 150
        let gap: CGFloat = 60
        let barLeft: CGFloat = 170
        let barRight = canvas - 170
        let stackTop = (canvas + rowHeight * 3 + gap * 2) / 2
        for index in 0..<3 {
            let top = stackTop - CGFloat(index) * (rowHeight + gap)
            let row = NSRect(x: barLeft, y: top - rowHeight, width: barRight - barLeft, height: rowHeight)
            drawRow(row, selected: index == 1)
        }
    }

    private static func drawRow(_ rect: NSRect, selected: Bool) {
        let bar = NSBezierPath(roundedRect: rect, xRadius: 36, yRadius: 36)
        color(0x2B2822).setFill()
        bar.fill()

        if selected {
            color(0xF2A33A, alpha: 0.18).setFill()
            bar.fill()
            // The amber edge is clipped to the rounded bar so its corners stay round.
            NSGraphicsContext.saveGraphicsState()
            bar.addClip()
            color(0xF2A33A).setFill()
            NSRect(x: rect.minX, y: rect.minY, width: 12, height: rect.height).fill()
            NSGraphicsContext.restoreGraphicsState()
        }

        let keySide: CGFloat = 96
        let keyRect = NSRect(x: rect.minX + 36, y: rect.midY - keySide / 2, width: keySide, height: keySide)
        let key = NSBezierPath(roundedRect: keyRect, xRadius: 18, yRadius: 18)
        if selected {
            color(0xF2A33A).setFill()
            key.fill()
            drawLetter("S", in: keyRect)
        } else {
            color(0x15130F).setFill()
            key.fill()
        }
    }

    private static func drawLetter(_ letter: String, in rect: NSRect) {
        let font = NSFont.monospacedSystemFont(ofSize: 64, weight: .bold)
        let text = NSAttributedString(
            string: letter,
            attributes: [.font: font, .foregroundColor: color(0x15130F)]
        )
        let size = text.size()
        text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
    }

    /// A color from a 0xRRGGBB value.
    private static func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}
