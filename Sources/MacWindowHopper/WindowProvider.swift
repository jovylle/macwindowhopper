// WindowProvider.swift
// Reads the windows the switcher can list, through the Accessibility API. Titles and positions come from AX,
// so the switcher needs no Screen Recording permission. CGWindowList (once per snapshot) gives each window's
// layer, alpha and whether it is on screen right now, matched by window number.
//
// Gotchas:
// - Only regular, running apps are read. Dock and WindowManager are not regular apps, and the core filter
//   drops their bundle IDs too, so they never decide anything.
// - AX positions are top-left global. They are converted to Cocoa frames with the primary display height
//   (NSScreen.screens.first) before any screen test.
// - The window number comes from the private _AXUIElementGetWindow symbol. A window without a number is
//   skipped, because it could not be ordered by recency or raised again later.
// - AX calls are synchronous IPC on the main thread. Every app and window element gets a 0.2 s messaging
//   timeout; a timeout is not inherited from the app element, so it is set on each element we read.
// - AX still reports windows on other Spaces and some ghost windows. Their CG entry says kCGWindowIsOnscreen
//   false, so they get isOnScreenNow = false and the core filter drops them. They stay in the snapshot, so
//   the MRU order keeps them.
// - The CG list is read WITHOUT the on-screen-only option. Minimized and hidden windows are missing from the
//   on-screen list, and their layer and alpha must still be real for the "include minimized/hidden" settings.
//   isOnScreenNow comes from kCGWindowIsOnscreen, not from being in the list.
// - A window with no CG entry gets layer Int.max and alpha 0, never layer 0. Both are rejected by the filter.
// - AXFullScreen gives isFullscreen. Full-screen windows are listed unless the setting drops them.

import AppKit
import ApplicationServices
import MacWindowHopperCore

/// A window the switcher can list and raise. `candidate` is what the filter reads; `element` is what the
/// raiser acts on.
struct SwitchableWindow {
    let candidate: WindowCandidate
    let element: AXUIElement
    let appName: String
    /// The index of the window's screen in the listing's screen array. Set by SwitcherController after the filter
    /// runs; the snapshot leaves it at 0.
    var screenIndex = 0
}

@_silgen_name("_AXUIElementGetWindow")
private func axWindowNumber(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

enum WindowProvider {
    static let messagingTimeout: Float = 0.2

    static var ownProcessID: pid_t {
        ProcessInfo.processInfo.processIdentifier
    }

    /// The screen under the mouse pointer, or the first screen when no frame contains the pointer.
    static func screenUnderPointer() -> NSScreen? {
        let screens = NSScreen.screens
        let frames = screens.enumerated().map { ScreenFrame(id: UInt32($0.offset), frame: $0.element.frame) }
        guard let found = CoordinateConversion.screen(containing: NSEvent.mouseLocation, in: frames),
              screens.indices.contains(Int(found.id)) else {
            return screens.first
        }
        return screens[Int(found.id)]
    }

    /// Every window of every regular running app except this one, unfiltered. Call WindowFilter.listed to
    /// decide what the switcher shows. Empty when Accessibility is not granted.
    static func snapshot() -> [SwitchableWindow] {
        guard AXIsProcessTrusted() else { return [] }
        let entries = cgWindowEntries()
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var result: [SwitchableWindow] = []
        var appReads: [String] = []

        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.processIdentifier != ownProcessID {
            let pid = app.processIdentifier
            let appElement = AXUIElementCreateApplication(pid)
            _ = AXUIElementSetMessagingTimeout(appElement, messagingTimeout)
            let appName = app.localizedName ?? "App"

            let readStart = ProcessInfo.processInfo.systemUptime
            var windowsValue: CFTypeRef?
            let readStatus = AXUIElementCopyAttributeValue(appElement, "AXWindows" as CFString, &windowsValue)
            let axWindows = (windowsValue as? [AXUIElement]) ?? []
            for window in axWindows {
                _ = AXUIElementSetMessagingTimeout(window, messagingTimeout)
            }
            let readMilliseconds = Int((ProcessInfo.processInfo.systemUptime - readStart) * 1000)
            appReads.append("\(appName) (pid \(pid)): AXWindows status \(readStatus.rawValue), \(axWindows.count) windows, \(readMilliseconds) ms")

            for element in axWindows {
                guard AXRead.string(element, "AXRole") == "AXWindow",
                      let number = windowNumber(element) else {
                    continue
                }
                let topLeft = CGRect(
                    origin: AXRead.point(element, "AXPosition") ?? .zero,
                    size: AXRead.size(element, "AXSize") ?? .zero
                )
                let entry = entries[number]
                let candidate = WindowCandidate(
                    id: number,
                    processID: pid,
                    bundleID: app.bundleIdentifier,
                    title: AXRead.string(element, "AXTitle") ?? "",
                    frame: CoordinateConversion.cocoaFrame(fromTopLeftFrame: topLeft, primaryScreenHeight: primaryHeight),
                    layer: entry?.layer ?? Int.max,
                    isMinimized: AXRead.bool(element, "AXMinimized") ?? false,
                    isAppHidden: app.isHidden,
                    isOnScreenNow: entry?.isOnScreen ?? false,
                    alpha: entry?.alpha ?? 0,
                    isFullscreen: AXRead.bool(element, "AXFullScreen") ?? false
                )
                result.append(SwitchableWindow(candidate: candidate, element: element, appName: appName))
            }
        }
        lastAppReads = appReads
        return result
    }

    /// One line per regular app from the last snapshot: the Accessibility status code of its AXWindows read, how many
    /// windows came back and how long the read took. Written to the debug log so a missing window can be explained.
    private(set) static var lastAppReads: [String] = []

    /// The window number of the app's focused window, for recording recency on activation.
    static func focusedWindowID(processID: pid_t) -> UInt32? {
        let appElement = AXUIElementCreateApplication(processID)
        _ = AXUIElementSetMessagingTimeout(appElement, messagingTimeout)
        guard let window = AXRead.element(appElement, "AXFocusedWindow") else { return nil }
        return windowNumber(window)
    }

    private static func windowNumber(_ element: AXUIElement) -> UInt32? {
        var number = CGWindowID(0)
        guard axWindowNumber(element, &number) == .success, number != 0 else { return nil }
        return number
    }

    /// What CGWindowList says about one window: its layer, alpha, and whether it is on screen right now.
    struct CGWindowEntry {
        let layer: Int
        let alpha: Double
        let isOnScreen: Bool
    }

    /// Every window CGWindowList knows, keyed by window number, read once per snapshot. A window missing from
    /// this map has no CG entry: it is not on screen now and gets no layer.
    private static func cgWindowEntries() -> [UInt32: CGWindowEntry] {
        let options: CGWindowListOption = [.excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return [:]
        }
        var entries: [UInt32: CGWindowEntry] = [:]
        for entry in raw {
            guard let number = entry[kCGWindowNumber as String] as? Int,
                  let layer = entry[kCGWindowLayer as String] as? Int else {
                continue
            }
            let alpha = entry[kCGWindowAlpha as String] as? Double ?? 0
            let isOnScreen = entry[kCGWindowIsOnscreen as String] as? Bool ?? false
            entries[UInt32(truncatingIfNeeded: number)] = CGWindowEntry(layer: layer, alpha: alpha, isOnScreen: isOnScreen)
        }
        return entries
    }
}

/// Typed reads from the C Accessibility API. Each element returned here gets the messaging timeout, because
/// the timeout belongs to one element and is not inherited from its parent.
enum AXRead {
    static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value
    }

    /// The attribute value, only when it is a CoreFoundation object of the given type. The check makes the
    /// unsafeDowncast calls below safe.
    private static func value(_ element: AXUIElement, _ attribute: String, typeID: CFTypeID) -> CFTypeRef? {
        guard let raw = value(element, attribute), CFGetTypeID(raw) == typeID else { return nil }
        return raw
    }

    static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        value(element, attribute) as? String
    }

    static func bool(_ element: AXUIElement, _ attribute: String) -> Bool? {
        value(element, attribute) as? Bool
    }

    static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let raw = value(element, attribute, typeID: AXUIElementGetTypeID()) else { return nil }
        let child = unsafeDowncast(raw, to: AXUIElement.self)
        _ = AXUIElementSetMessagingTimeout(child, WindowProvider.messagingTimeout)
        return child
    }

    static func elements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        let list = (value(element, attribute) as? [AXUIElement]) ?? []
        for child in list {
            _ = AXUIElementSetMessagingTimeout(child, WindowProvider.messagingTimeout)
        }
        return list
    }

    static func point(_ element: AXUIElement, _ attribute: String) -> CGPoint? {
        guard let raw = value(element, attribute, typeID: AXValueGetTypeID()) else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(unsafeDowncast(raw, to: AXValue.self), .cgPoint, &point) ? point : nil
    }

    static func size(_ element: AXUIElement, _ attribute: String) -> CGSize? {
        guard let raw = value(element, attribute, typeID: AXValueGetTypeID()) else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(unsafeDowncast(raw, to: AXValue.self), .cgSize, &size) ? size : nil
    }
}
