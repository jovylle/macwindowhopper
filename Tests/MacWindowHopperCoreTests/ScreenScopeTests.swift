// ScreenScopeTests.swift
// Multi-display listing with synthetic Cocoa frames, because the development Mac has one display. Covers the
// current-screen scope (only the pointer's screen) and the all-screens scope (every screen), with a display left
// of the primary (negative x), a display below it (negative y) and one above it (positive y). Also a window that
// straddles two displays, off-screen windows, and the screen index each listed window carries.
//
// Gotchas:
// - Cocoa y grows upward from the bottom edge of the primary display. A display ABOVE the primary has a POSITIVE y
//   (900 for a 900 pt primary). A display BELOW the primary has a NEGATIVE y. Both are tested.
// - A screen index is the position in the screens array the filter was given, not the display's number. The
//   tests reverse the array to prove it.
// - Windows are 800 x 600 unless a test says otherwise, so they pass the size rules and only screen rules decide.

import CoreGraphics
import Testing
@testable import MacWindowHopperCore

@Suite("Screen scope")
struct ScreenScopeTests {
    /// The primary display: 1440 x 900 at the origin.
    static let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
    /// A display left of the primary: negative x.
    static let leftOfPrimary = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    /// A display below the primary: negative y in Cocoa coordinates.
    static let belowPrimary = CGRect(x: 0, y: -1080, width: 1920, height: 1080)
    /// A display above the primary: positive y in Cocoa coordinates (the primary's height and up).
    static let abovePrimary = CGRect(x: 0, y: 900, width: 1440, height: 900)
    static let ownPID: Int32 = 900

    /// An 800 x 600 window whose center is (x, y).
    static func centered(id: UInt32, x: CGFloat, y: CGFloat) -> WindowCandidate {
        WindowFilterTests.window(id: id, frame: CGRect(x: x - 400, y: y - 300, width: 800, height: 600))
    }

    /// One window on each of the four layouts: primary, left, below, above.
    static let fourWindows = [
        centered(id: 1, x: 720, y: 450),
        centered(id: 2, x: -960, y: 540),
        centered(id: 3, x: 960, y: -540),
        centered(id: 4, x: 720, y: 1350),
    ]
    static let fourScreens = [primary, leftOfPrimary, belowPrimary, abovePrimary]

    static func listed(
        _ windows: [WindowCandidate],
        screens: [CGRect],
        pointer: Int,
        scope: ScreenScope
    ) -> [ListedWindow] {
        var options = WindowFilterOptions.defaults
        options.screenScope = scope
        return WindowFilter.listed(
            windows,
            screens: screens,
            pointerScreenIndex: pointer,
            ownProcessID: ownPID,
            options: options
        )
    }

    static func ids(_ listed: [ListedWindow]) -> [UInt32] {
        listed.map(\.candidate.id)
    }

    static func reason(
        _ window: WindowCandidate,
        screens: [CGRect],
        pointer: Int,
        scope: ScreenScope
    ) -> RejectionReason? {
        var options = WindowFilterOptions.defaults
        options.screenScope = scope
        return WindowFilter.rejection(
            for: window,
            screens: screens,
            pointerScreenIndex: pointer,
            ownProcessID: ownPID,
            options: options
        )
    }

    // MARK: Defaults

    @Test func defaultScopeIsTheCurrentScreen() {
        #expect(WindowFilterOptions.defaults.screenScope == .currentScreen)
        #expect(AppSettings.defaults.screenScope == .currentScreen)
    }

    @Test func scopeRawValuesAreStable() {
        #expect(ScreenScope.currentScreen.rawValue == "currentScreen")
        #expect(ScreenScope.allScreens.rawValue == "allScreens")
    }

    // MARK: Current screen

    @Test func currentScopeListsOnlyTheScreenUnderThePointer() {
        for pointer in 0..<4 {
            let result = Self.listed(Self.fourWindows, screens: Self.fourScreens, pointer: pointer, scope: .currentScreen)
            #expect(Self.ids(result) == [UInt32(pointer + 1)])
            #expect(result.first?.screenIndex == pointer)
        }
    }

    @Test func currentScopeOnTwoScreensIgnoresTheOtherScreen() {
        let screens = [Self.primary, Self.leftOfPrimary]
        let result = Self.listed(Self.fourWindows, screens: screens, pointer: 1, scope: .currentScreen)
        #expect(Self.ids(result) == [2])
        #expect(result.first?.screenIndex == 1)
    }

    @Test func currentScopeRejectsWindowsOfOtherScreensAsWrongScreen() {
        let screens = [Self.primary, Self.belowPrimary]
        #expect(Self.reason(Self.fourWindows[2], screens: screens, pointer: 0, scope: .currentScreen) == .wrongScreen)
        #expect(Self.reason(Self.fourWindows[2], screens: screens, pointer: 1, scope: .currentScreen) == nil)
    }

    @Test func pointerIndexOutOfRangeListsNothingOnTheCurrentScope() {
        #expect(Self.listed(Self.fourWindows, screens: Self.fourScreens, pointer: 9, scope: .currentScreen).isEmpty)
        #expect(Self.listed(Self.fourWindows, screens: Self.fourScreens, pointer: -1, scope: .currentScreen).isEmpty)
    }

    // MARK: All screens

    @Test func allScopeListsEveryScreenWithItsIndex() {
        let result = Self.listed(Self.fourWindows, screens: Self.fourScreens, pointer: 0, scope: .allScreens)
        #expect(Self.ids(result) == [1, 2, 3, 4])
        #expect(result.map(\.screenIndex) == [0, 1, 2, 3])
    }

    @Test func allScopeOnTwoScreensListsBothAndDropsTheThird() {
        let screens = [Self.primary, Self.leftOfPrimary]
        let result = Self.listed(Self.fourWindows, screens: screens, pointer: 0, scope: .allScreens)
        #expect(Self.ids(result) == [1, 2])
        #expect(result.map(\.screenIndex) == [0, 1])
        #expect(Self.reason(Self.fourWindows[2], screens: screens, pointer: 0, scope: .allScreens) == .wrongScreen)
    }

    @Test func allScopeDoesNotDependOnThePointer() {
        let first = Self.listed(Self.fourWindows, screens: Self.fourScreens, pointer: 0, scope: .allScreens)
        let last = Self.listed(Self.fourWindows, screens: Self.fourScreens, pointer: 3, scope: .allScreens)
        #expect(first == last)
    }

    @Test func oneScreenGivesTheSameListInBothScopes() {
        let windows = [Self.fourWindows[0]]
        let current = Self.listed(windows, screens: [Self.primary], pointer: 0, scope: .currentScreen)
        let all = Self.listed(windows, screens: [Self.primary], pointer: 0, scope: .allScreens)
        #expect(current == all)
        #expect(Self.ids(all) == [1])
    }

    @Test func allScopeKeepsEveryOtherRule() {
        let screens = [Self.primary, Self.leftOfPrimary]
        // Each is on a screen the scope considers, so only its own rule can drop it.
        let minimizedOnLeft = WindowFilterTests.window(id: 1, frame: CGRect(x: -1360, y: 240, width: 800, height: 600), minimized: true)
        let own = WindowFilterTests.window(id: 2, pid: Self.ownPID, frame: CGRect(x: 100, y: 100, width: 800, height: 600))
        let floating = WindowFilterTests.window(id: 3, frame: CGRect(x: -900, y: 200, width: 800, height: 600), layer: 25)

        #expect(Self.reason(minimizedOnLeft, screens: screens, pointer: 0, scope: .allScreens) == .minimized)
        #expect(Self.reason(own, screens: screens, pointer: 0, scope: .allScreens) == .ownWindow)
        #expect(Self.reason(floating, screens: screens, pointer: 0, scope: .allScreens) == .layer)
    }

    // MARK: Negative origins

    @Test func displayLeftOfThePrimaryHasItsWindowsListedUnderAllScreens() {
        let screens = [Self.primary, Self.leftOfPrimary]
        let result = Self.listed([Self.fourWindows[1]], screens: screens, pointer: 0, scope: .allScreens)
        #expect(Self.ids(result) == [2])
        #expect(result.first?.screenIndex == 1)
    }

    @Test func displayBelowThePrimaryHasNegativeYAndItsWindowsAreListed() {
        let screens = [Self.primary, Self.belowPrimary]
        #expect(Self.belowPrimary.minY < 0)
        let all = Self.listed([Self.fourWindows[2]], screens: screens, pointer: 0, scope: .allScreens)
        #expect(Self.ids(all) == [3])
        #expect(all.first?.screenIndex == 1)
        let pointerOnBelow = Self.listed([Self.fourWindows[2]], screens: screens, pointer: 1, scope: .currentScreen)
        #expect(Self.ids(pointerOnBelow) == [3])
    }

    @Test func displayAbovePrimaryHasPositiveYAndItsWindowsAreListed() {
        let screens = [Self.primary, Self.abovePrimary]
        let result = Self.listed([Self.fourWindows[3]], screens: screens, pointer: 0, scope: .allScreens)
        #expect(Self.ids(result) == [4])
        #expect(result.first?.screenIndex == 1)
    }

    // MARK: Straddling and off-screen windows

    @Test func windowStraddlingTwoDisplaysBelongsToTheDisplayHoldingItsCenter() {
        let screens = [Self.primary, Self.leftOfPrimary]
        // Frame x from -700 to 100: it crosses the primary's left edge, but its center (x -300) is on the left display.
        let onLeft = WindowFilterTests.window(id: 10, frame: CGRect(x: -700, y: 150, width: 800, height: 600))
        #expect(onLeft.frame.intersects(Self.primary))
        let all = Self.listed([onLeft], screens: screens, pointer: 0, scope: .allScreens)
        #expect(all.first?.screenIndex == 1)
        #expect(Self.reason(onLeft, screens: screens, pointer: 0, scope: .currentScreen) == .wrongScreen)
        #expect(Self.reason(onLeft, screens: screens, pointer: 1, scope: .currentScreen) == nil)

        // Frame x from -300 to 500: the center (x 100) is on the primary.
        let onPrimary = WindowFilterTests.window(id: 11, frame: CGRect(x: -300, y: 150, width: 800, height: 600))
        #expect(onPrimary.frame.intersects(Self.leftOfPrimary))
        let allPrimary = Self.listed([onPrimary], screens: screens, pointer: 0, scope: .allScreens)
        #expect(allPrimary.first?.screenIndex == 0)
    }

    @Test func verticalStraddleFollowsTheCenterToTheDisplayBelow() {
        let screens = [Self.primary, Self.belowPrimary]
        // Frame y from -350 to 250: it crosses the primary's bottom edge, but its center (y -50) is below it.
        let window = WindowFilterTests.window(id: 12, frame: CGRect(x: 300, y: -350, width: 800, height: 600))
        #expect(window.frame.intersects(Self.primary))
        let all = Self.listed([window], screens: screens, pointer: 0, scope: .allScreens)
        #expect(all.first?.screenIndex == 1)
    }

    @Test func offScreenWindowIsRejectedInBothScopes() {
        let screens = [Self.primary, Self.leftOfPrimary]
        let offScreen = Self.centered(id: 20, x: 3000, y: 450)
        #expect(Self.reason(offScreen, screens: screens, pointer: 0, scope: .currentScreen) == .wrongScreen)
        #expect(Self.reason(offScreen, screens: screens, pointer: 0, scope: .allScreens) == .wrongScreen)
        #expect(Self.listed([offScreen], screens: screens, pointer: 0, scope: .currentScreen).isEmpty)
        #expect(Self.listed([offScreen], screens: screens, pointer: 0, scope: .allScreens).isEmpty)
    }

    @Test func windowWhoseCenterIsInAGapBetweenScreensIsRejectedInBothScopes() {
        // The primary ends at x 1440 and the other display starts at x 1600: a center at 1520 is on neither.
        let far = CGRect(x: 1600, y: 0, width: 1600, height: 900)
        let screens = [Self.primary, far]
        let inGap = Self.centered(id: 21, x: 1520, y: 450)
        #expect(Self.reason(inGap, screens: screens, pointer: 0, scope: .currentScreen) == .wrongScreen)
        #expect(Self.reason(inGap, screens: screens, pointer: 0, scope: .allScreens) == .wrongScreen)
    }

    // MARK: Indexes

    @Test func screenIndexIsThePositionInTheArrayGiven() {
        let reversed = [Self.leftOfPrimary, Self.primary]
        let all = Self.listed([Self.fourWindows[0], Self.fourWindows[1]], screens: reversed, pointer: 1, scope: .allScreens)
        #expect(Self.ids(all) == [1, 2])
        #expect(all.map(\.screenIndex) == [1, 0])
        let current = Self.listed([Self.fourWindows[0]], screens: reversed, pointer: 1, scope: .currentScreen)
        #expect(current.first?.screenIndex == 1)
    }

    @Test func screenIndexOfEveryWindowIsReportedForDiagnostics() {
        let off = Self.centered(id: 5, x: 5000, y: 5000)
        let windows = Self.fourWindows + [off]
        let indexes = windows.map { WindowFilter.screenIndex(containing: $0, screens: Self.fourScreens) }
        #expect(indexes == [0, 1, 2, 3, nil])
    }

    @Test func allScopeListedWindowsMatchTheRejectionAndTheDiagnosticIndex() {
        let windows = Self.fourWindows + [Self.centered(id: 6, x: 5000, y: 5000)]
        let listed = Self.listed(windows, screens: Self.fourScreens, pointer: 0, scope: .allScreens)
        let expected = windows.filter { Self.reason($0, screens: Self.fourScreens, pointer: 0, scope: .allScreens) == nil }
        #expect(Self.ids(listed) == expected.map(\.id))
        for item in listed {
            #expect(WindowFilter.screenIndex(containing: item.candidate, screens: Self.fourScreens) == item.screenIndex)
        }
    }

    @Test func listedKeepsTheOrderItWasGiven() {
        let reversed = Array(Self.fourWindows.reversed())
        let result = Self.listed(reversed, screens: Self.fourScreens, pointer: 0, scope: .allScreens)
        #expect(Self.ids(result) == [4, 3, 2, 1])
    }
}
