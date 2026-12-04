// WindowGlyph.swift
// Geometry for the position glyph on each switcher row: a small outline of the screen, with a filled
// rectangle where the window sits on it. Pure math on Cocoa frames (bottom-left origin), so the drawing code
// only has to fill and stroke the rects it gets back.
//
// Gotchas:
// - The outline keeps the real screen's aspect ratio and is centered in the box. A 16:10 screen in a 30x19
//   box fills it; a portrait screen is narrower and centered.
// - A window is clipped to the screen first, so a window partly off screen shows only its visible part. A
//   window with no visible part has no rect (nil): nothing is drawn.
// - The filled rect gets a minimum side, so a tiny window still shows as a dot. It is kept inside the outline.
// - Both frames must be in the same coordinate space (Cocoa). Neither function converts them.

import CoreGraphics

public enum WindowGlyph {
    /// The screen outline: the screen's aspect ratio, fitted inside `box` and centered in it.
    /// Returns `box` unchanged when the screen has no size.
    public static func outline(screenSize: CGSize, in box: CGRect) -> CGRect {
        guard screenSize.width > 0, screenSize.height > 0, box.width > 0, box.height > 0 else {
            return box
        }
        let scale = min(box.width / screenSize.width, box.height / screenSize.height)
        let width = screenSize.width * scale
        let height = screenSize.height * scale
        return CGRect(
            x: box.midX - width / 2,
            y: box.midY - height / 2,
            width: width,
            height: height
        )
    }

    /// The window's filled rect inside `outline`, or nil when the window does not touch the screen.
    /// - Parameters:
    ///   - windowFrame: the window frame in Cocoa coordinates.
    ///   - screenFrame: the screen frame in Cocoa coordinates (the full frame, menu bar included).
    ///   - outline: where the screen outline is drawn (see `outline(screenSize:in:)`).
    ///   - minimumSide: the smallest width and height the rect gets, in points.
    public static func windowRect(
        windowFrame: CGRect,
        screenFrame: CGRect,
        in outline: CGRect,
        minimumSide: CGFloat = 3
    ) -> CGRect? {
        guard screenFrame.width > 0, screenFrame.height > 0 else { return nil }
        let visible = windowFrame.intersection(screenFrame)
        guard !visible.isNull, visible.width > 0, visible.height > 0 else { return nil }

        // Fractions of the screen first, then scaled to the outline: fewer rounding steps than scaling each value.
        let originX = (visible.minX - screenFrame.minX) / screenFrame.width
        let originY = (visible.minY - screenFrame.minY) / screenFrame.height
        let mapped = CGRect(
            x: outline.minX + originX * outline.width,
            y: outline.minY + originY * outline.height,
            width: visible.width / screenFrame.width * outline.width,
            height: visible.height / screenFrame.height * outline.height
        )

        let width = min(max(mapped.width, minimumSide), outline.width)
        let height = min(max(mapped.height, minimumSide), outline.height)
        let x = min(max(mapped.midX - width / 2, outline.minX), outline.maxX - width)
        let y = min(max(mapped.midY - height / 2, outline.minY), outline.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
