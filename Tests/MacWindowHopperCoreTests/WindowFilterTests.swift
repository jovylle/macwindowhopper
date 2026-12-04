// WindowFilterTests.swift
// The default window filter: current screen only, not minimized, not hidden, normal windows only,
// own windows and system overlays never listed.

import CoreGraphics
import Testing
@testable import MacWindowHopperCore

@Suite("Window filter defaults")
struct WindowFilterTests {
    /// Primary display 1440x900 at the origin.
    static let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
    static let ownPID: Int32 = 900

    static func window(
        id: UInt32 = 1,
        pid: Int32 = 100,
        bundle: String? = "com.example.editor",
        frame: CGRect = CGRect(x: 100, y: 100, width: 800, height: 600),
        layer: Int = 0,
        minimized: Bool = false,
        hidden: Bool = false
    ) -> WindowCandidate {
        WindowCandidate(
            id: id,
            processID: pid,
            bundleID: bundle,
            title: "Window \(id)",
            frame: frame,
            layer: layer,
            isMinimized: minimized,
            isAppHidden: hidden
        )
    }

    static func listed(_ windows: [WindowCandidate], options: WindowFilterOptions = .defaults) -> [UInt32] {
        WindowFilter.listed(windows, onScreen: primary, ownProcessID: ownPID, options: options).map(\.id)
    }

    @Test func plainWindowOnCurrentScreenIsListed() {
        #expect(Self.listed([Self.window(id: 1)]) == [1])
    }

    @Test func minimizedWindowsAreExcluded() {
        #expect(Self.listed([Self.window(id: 1, minimized: true)]) == [])
    }

    @Test func windowsOfHiddenAppsAreExcluded() {
        #expect(Self.listed([Self.window(id: 1, hidden: true)]) == [])
    }

    @Test func windowOnAnotherScreenIsExcluded() {
        let elsewhere = Self.window(id: 1, frame: CGRect(x: 2000, y: 100, width: 800, height: 600))
        #expect(Self.listed([elsewhere]) == [])
    }

    @Test func windowIsJudgedByItsCenter() {
        // Mostly on the primary display, but its center is past the right edge: belongs to the other screen.
        let straddling = Self.window(id: 1, frame: CGRect(x: 1300, y: 100, width: 400, height: 400))
        #expect(Self.listed([straddling]) == [])
    }

    @Test func ownWindowsAreExcluded() {
        #expect(Self.listed([Self.window(id: 1, pid: Self.ownPID)]) == [])
    }

    @Test func nonZeroLayerWindowsAreExcluded() {
        #expect(Self.listed([Self.window(id: 1, layer: 25)]) == [])
    }

    @Test func zeroSizeWindowsAreExcluded() {
        #expect(Self.listed([Self.window(id: 1, frame: CGRect(x: 10, y: 10, width: 0, height: 300))]) == [])
    }

    @Test func systemOverlayOwnersAreDroppedSilently() {
        let windowManager = Self.window(id: 1, bundle: "com.apple.WindowManager", layer: 19)
        let dock = Self.window(id: 2, bundle: "com.apple.dock")
        let normal = Self.window(id: 3)
        #expect(Self.listed([windowManager, dock, normal]) == [3])
    }

    @Test func excludedAppsAreSkippedWhenOptionsNameThem() {
        let options = WindowFilterOptions(excludedBundleIDs: ["com.example.editor"])
        #expect(Self.listed([Self.window(id: 1)], options: options) == [])
    }

    @Test func orderIsPreserved() {
        let windows = [Self.window(id: 7), Self.window(id: 3), Self.window(id: 5)]
        #expect(Self.listed(windows) == [7, 3, 5])
    }

    @Test func minimizedAndHiddenCanBeTurnedOnThroughOptions() {
        let options = WindowFilterOptions(includeMinimized: true, includeHidden: true)
        #expect(Self.listed([Self.window(id: 1, minimized: true, hidden: true)], options: options) == [1])
    }
}
