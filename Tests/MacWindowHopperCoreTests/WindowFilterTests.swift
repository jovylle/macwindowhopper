// WindowFilterTests.swift
// The default window filter: on screen now, current screen only, not minimized, not hidden, normal windows
// only (layer 0, alpha, minimum size), own windows and system overlays never listed. Also covers the
// rejection reasons that `--list --all` prints.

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
        hidden: Bool = false,
        onScreenNow: Bool = true,
        alpha: Double = 1
    ) -> WindowCandidate {
        WindowCandidate(
            id: id,
            processID: pid,
            bundleID: bundle,
            title: "Window \(id)",
            frame: frame,
            layer: layer,
            isMinimized: minimized,
            isAppHidden: hidden,
            isOnScreenNow: onScreenNow,
            alpha: alpha
        )
    }

    static func listed(_ windows: [WindowCandidate], options: WindowFilterOptions = .defaults) -> [UInt32] {
        WindowFilter.listed(windows, onScreen: primary, ownProcessID: ownPID, options: options).map(\.id)
    }

    static func reason(_ window: WindowCandidate, options: WindowFilterOptions = .defaults) -> RejectionReason? {
        WindowFilter.rejection(for: window, onScreen: primary, ownProcessID: ownPID, options: options)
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

    // MARK: On screen now (Mission Control rule)

    @Test func windowNotOnScreenNowIsExcluded() {
        // The other-Space case: AX reports the window, but CGWindowList's on-screen list does not contain it.
        let otherSpace = Self.window(id: 1, onScreenNow: false)
        #expect(Self.listed([otherSpace]) == [])
    }

    @Test func offScreenWindowIsListedWhenTheOptionIsRelaxed() {
        let options = WindowFilterOptions(requireOnScreenNow: false)
        #expect(Self.listed([Self.window(id: 1, onScreenNow: false)], options: options) == [1])
    }

    // MARK: Alpha

    @Test func zeroAlphaWindowsAreExcluded() {
        #expect(Self.listed([Self.window(id: 1, alpha: 0)]) == [])
    }

    @Test func alphaAtTheThresholdIsExcluded() {
        // The rule is alpha > 0.01, so exactly 0.01 is not enough.
        #expect(Self.listed([Self.window(id: 1, alpha: 0.01)]) == [])
        #expect(Self.listed([Self.window(id: 2, alpha: 0.005)]) == [])
    }

    @Test func alphaAboveTheThresholdIsKept() {
        #expect(Self.listed([Self.window(id: 1, alpha: 0.02)]) == [1])
    }

    // MARK: Minimum size (40 pt on each side)

    @Test func thirtyByThirtyWindowsAreExcluded() {
        let tiny = Self.window(id: 1, frame: CGRect(x: 100, y: 100, width: 30, height: 30))
        #expect(Self.listed([tiny]) == [])
    }

    @Test func fortyByFortyWindowsAreKept() {
        let small = Self.window(id: 1, frame: CGRect(x: 100, y: 100, width: 40, height: 40))
        #expect(Self.listed([small]) == [1])
    }

    @Test func oneShortSideIsEnoughToExclude() {
        let thin = Self.window(id: 1, frame: CGRect(x: 100, y: 100, width: 800, height: 39))
        #expect(Self.listed([thin]) == [])
    }

    // MARK: Rejection reasons

    @Test func plainWindowHasNoRejectionReason() {
        #expect(Self.reason(Self.window(id: 1)) == nil)
    }

    @Test func rejectionReasonsNameTheFirstRuleThatDropsTheWindow() {
        #expect(Self.reason(Self.window(id: 1, pid: Self.ownPID)) == .ownWindow)
        #expect(Self.reason(Self.window(id: 1, bundle: "com.apple.dock")) == .systemApp)
        #expect(Self.reason(Self.window(id: 1), options: WindowFilterOptions(excludedBundleIDs: ["com.example.editor"])) == .excludedApp)
        #expect(Self.reason(Self.window(id: 1, minimized: true)) == .minimized)
        #expect(Self.reason(Self.window(id: 1, hidden: true)) == .appHidden)
        #expect(Self.reason(Self.window(id: 1, onScreenNow: false)) == .notOnScreenNow)
        #expect(Self.reason(Self.window(id: 1, frame: CGRect(x: 2000, y: 100, width: 800, height: 600))) == .wrongScreen)
        #expect(Self.reason(Self.window(id: 1, layer: 25)) == .layer)
        #expect(Self.reason(Self.window(id: 1, alpha: 0)) == .alpha)
        #expect(Self.reason(Self.window(id: 1, frame: CGRect(x: 100, y: 100, width: 30, height: 30))) == .tooSmall)
    }

    @Test func missingLayerEntryIsRejectedAsLayer() {
        // The app uses Int.max when CGWindowList has no entry. It must never be read as layer 0.
        #expect(Self.reason(Self.window(id: 1, layer: Int.max)) == .layer)
    }

    @Test func stateRulesComeBeforeGeometryRules() {
        // Minimized and off screen: the reason is the state the user can see, not the geometry.
        #expect(Self.reason(Self.window(id: 1, minimized: true, onScreenNow: false)) == .minimized)
    }

    @Test func listedAgreesWithRejectionForEveryWindow() {
        let windows = [
            Self.window(id: 1),
            Self.window(id: 2, minimized: true),
            Self.window(id: 3, onScreenNow: false),
            Self.window(id: 4, alpha: 0),
            Self.window(id: 5, frame: CGRect(x: 100, y: 100, width: 30, height: 30)),
        ]
        let expected = windows.filter { Self.reason($0) == nil }.map(\.id)
        #expect(Self.listed(windows) == expected)
        #expect(expected == [1])
    }

    @Test func rejectionRawValuesAreStable() {
        // `--list --all` prints these strings; scripts may match on them.
        #expect(RejectionReason.notOnScreenNow.rawValue == "not-on-screen-now")
        #expect(RejectionReason.systemApp.rawValue == "system-app")
        #expect(RejectionReason.tooSmall.rawValue == "too-small")
        #expect(RejectionReason.allCases.count == 10)
    }
}
