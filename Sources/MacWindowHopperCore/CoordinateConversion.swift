// CoordinateConversion.swift
// Converts window and screen frames between the two coordinate systems macOS uses.
//   - Accessibility (AX) and CGWindowList: global, TOP-LEFT origin. y grows downward from the top edge of
//     the primary display.
//   - Cocoa (NSScreen, NSWindow, NSEvent.mouseLocation): global, BOTTOM-LEFT origin of the primary display.
//
// Gotchas:
// - Both systems anchor on the PRIMARY display (the one with the menu bar, NSScreen.screens.first). The
//   conversion needs only that display's height; x is unchanged.
// - Displays left of or above the primary have negative coordinates. The formula still holds, so no
//   special case is needed, but tests cover a negative-origin display.
// - Cocoa frames are compared with contains(_:), so a point must be inside the screen to belong to it.

import CoreGraphics

/// A display and its frame in Cocoa coordinates.
public struct ScreenFrame: Equatable, Sendable {
    public let id: UInt32
    public let frame: CGRect

    public init(id: UInt32, frame: CGRect) {
        self.id = id
        self.frame = frame
    }
}

public enum CoordinateConversion {
    /// Converts a top-left global frame (AX or CGWindowList) to a Cocoa frame.
    /// - Parameter primaryScreenHeight: height of the primary display in points.
    public static func cocoaFrame(fromTopLeftFrame rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryScreenHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// The reverse of `cocoaFrame(fromTopLeftFrame:primaryScreenHeight:)`. The flip is its own inverse.
    public static func topLeftFrame(fromCocoaFrame rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        cocoaFrame(fromTopLeftFrame: rect, primaryScreenHeight: primaryScreenHeight)
    }

    /// The screen whose frame contains the point (Cocoa coordinates), or nil when none does.
    public static func screen(containing point: CGPoint, in screens: [ScreenFrame]) -> ScreenFrame? {
        screens.first { $0.frame.contains(point) }
    }
}
