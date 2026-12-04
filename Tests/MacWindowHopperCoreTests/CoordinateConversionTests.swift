// CoordinateConversionTests.swift
// Top-left (AX, CGWindowList) to bottom-left (Cocoa) conversion, including a second display with a negative
// origin, and screen lookup for the pointer.

import CoreGraphics
import Testing
@testable import MacWindowHopperCore

@Suite("Coordinate conversion")
struct CoordinateConversionTests {
    @Test func windowOnPrimaryDisplayFlipsAroundItsHeight() {
        // Primary 1440x900. A window whose top edge is 100 pt below the top of the screen.
        let topLeft = CGRect(x: 100, y: 100, width: 800, height: 600)
        let cocoa = CoordinateConversion.cocoaFrame(fromTopLeftFrame: topLeft, primaryScreenHeight: 900)
        #expect(cocoa == CGRect(x: 100, y: 200, width: 800, height: 600))
    }

    @Test func secondDisplayWithNegativeOriginConvertsCorrectly() {
        // A 1920x1080 display placed to the left of the primary (Cocoa origin x = -1920, y = 0). In the
        // top-left space it sits 180 pt above the primary's top edge, so its top is at y = -180.
        // A window at AX (-1500, -100) of size 800x600 must land at Cocoa (-1500, 400, 800, 600).
        let topLeft = CGRect(x: -1500, y: -100, width: 800, height: 600)
        let cocoa = CoordinateConversion.cocoaFrame(fromTopLeftFrame: topLeft, primaryScreenHeight: 900)
        #expect(cocoa == CGRect(x: -1500, y: 400, width: 800, height: 600))
    }

    @Test func conversionIsItsOwnInverse() {
        let original = CGRect(x: -300, y: -40, width: 512, height: 384)
        let there = CoordinateConversion.cocoaFrame(fromTopLeftFrame: original, primaryScreenHeight: 1117)
        let back = CoordinateConversion.topLeftFrame(fromCocoaFrame: there, primaryScreenHeight: 1117)
        #expect(back == original)
    }

    @Test func pointerOnNegativeOriginDisplayFindsThatScreen() {
        let primary = ScreenFrame(id: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900))
        let left = ScreenFrame(id: 2, frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080))
        let found = CoordinateConversion.screen(containing: CGPoint(x: -500, y: 700), in: [primary, left])
        #expect(found?.id == 2)
        #expect(CoordinateConversion.screen(containing: CGPoint(x: 5000, y: 5000), in: [primary, left]) == nil)
    }
}
