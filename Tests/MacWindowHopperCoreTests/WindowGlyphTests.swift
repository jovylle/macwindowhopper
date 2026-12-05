// WindowGlyphTests.swift
// The position glyph: a full-screen window fills the outline, a left-half window fills the left half,
// a window partly off screen is clipped to the screen, and a tiny window keeps a minimum size.

import CoreGraphics
import Testing
@testable import MacWindowHopperCore

@Suite("Window position glyph")
struct WindowGlyphTests {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 500)
    private let box = CGRect(x: 0, y: 0, width: 30, height: 19)

    /// The outline of a 2:1 screen in a 30x19 box: 30 wide, 15 high, centered vertically.
    private var outline: CGRect {
        WindowGlyph.outline(screenSize: screen.size, in: box)
    }

    /// Compares rects to 0.0001 points, so floating-point rounding in the scaling does not fail a test.
    private func near(_ actual: CGRect?, _ expected: CGRect) -> Bool {
        guard let actual else { return false }
        return abs(actual.minX - expected.minX) < 0.0001 && abs(actual.minY - expected.minY) < 0.0001
            && abs(actual.width - expected.width) < 0.0001 && abs(actual.height - expected.height) < 0.0001
    }

    @Test func outlineKeepsTheScreenAspectAndIsCentered() {
        #expect(near(outline, CGRect(x: 0, y: 2, width: 30, height: 15)))
    }

    @Test func portraitScreenIsNarrowAndCenteredHorizontally() {
        let portrait = WindowGlyph.outline(screenSize: CGSize(width: 500, height: 1000), in: box)
        #expect(near(portrait, CGRect(x: 10.25, y: 0, width: 9.5, height: 19)))
    }

    @Test func outlineFallsBackToTheBoxForAnEmptyScreen() {
        #expect(WindowGlyph.outline(screenSize: .zero, in: box) == box)
    }

    @Test func fullScreenWindowFillsTheOutline() {
        let rect = WindowGlyph.windowRect(windowFrame: screen, screenFrame: screen, in: outline)
        #expect(near(rect, outline))
    }

    @Test func leftHalfWindowFillsTheLeftHalfOfTheOutline() {
        let left = CGRect(x: 0, y: 0, width: 500, height: 500)
        let rect = WindowGlyph.windowRect(windowFrame: left, screenFrame: screen, in: outline)
        #expect(near(rect, CGRect(x: 0, y: 2, width: 15, height: 15)))
    }

    @Test func topRightQuarterSitsInTheTopRightCorner() {
        // Cocoa coordinates: the top of the screen is maxY, so the top-right quarter has the larger y.
        let topRight = CGRect(x: 500, y: 250, width: 500, height: 250)
        let rect = WindowGlyph.windowRect(windowFrame: topRight, screenFrame: screen, in: outline)
        #expect(near(rect, CGRect(x: 15, y: 9.5, width: 15, height: 7.5)))
    }

    @Test func windowPartlyOffTheRightEdgeIsClippedToTheScreen() {
        // The window runs from x=800 to x=1400; only 800..1000 is on the screen, which is the right fifth.
        let partly = CGRect(x: 800, y: 0, width: 600, height: 500)
        let rect = WindowGlyph.windowRect(windowFrame: partly, screenFrame: screen, in: outline)
        #expect(near(rect, CGRect(x: 24, y: 2, width: 6, height: 15)))
    }

    @Test func windowWithNoVisiblePartHasNoRect() {
        let offScreen = CGRect(x: 1200, y: 0, width: 300, height: 300)
        #expect(WindowGlyph.windowRect(windowFrame: offScreen, screenFrame: screen, in: outline) == nil)
        // Touching the edge only: zero width of overlap.
        let touching = CGRect(x: 1000, y: 0, width: 300, height: 300)
        #expect(WindowGlyph.windowRect(windowFrame: touching, screenFrame: screen, in: outline) == nil)
    }

    @Test func tinyWindowGetsTheMinimumSideAndStaysInsideTheOutline() {
        let tiny = CGRect(x: 0, y: 0, width: 4, height: 4)
        let rect = WindowGlyph.windowRect(windowFrame: tiny, screenFrame: screen, in: outline, minimumSide: 3)
        // The window is in the bottom-left corner, so the 3x3 rect is pushed up and right to stay inside.
        #expect(near(rect, CGRect(x: 0, y: 2, width: 3, height: 3)))
    }

    @Test func minimumSideNeverExceedsTheOutline() {
        let tiny = CGRect(x: 100, y: 100, width: 1, height: 1)
        let rect = WindowGlyph.windowRect(windowFrame: tiny, screenFrame: screen, in: outline, minimumSide: 50)
        #expect(near(rect, outline))
    }

    @Test func emptyScreenHasNoGlyphRect() {
        let rect = WindowGlyph.windowRect(windowFrame: screen, screenFrame: .zero, in: outline)
        #expect(rect == nil)
    }
}
