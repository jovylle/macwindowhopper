// WindowProvider.swift
// Reads the windows the switcher can list, through the Accessibility API. Titles and positions come from AX,
// so the switcher needs no Screen Recording permission. CGWindowList is used only to read each window's
// layer, matched by window number.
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
// - Windows on other Spaces may be missing from AX; that is a known limit, not a bug to chase here.

import AppKit
import ApplicationServices
import MacWindowHopperCore

/// A window the switcher can list and raise. `candidate` is what the filter reads; `element` is what the
/// raiser acts on.
struct SwitchableWindow {
    let candidate: WindowCandidate
    let element: AXUIElement
    let appName: String
}

@_silgen_name("_AXUIElementGetWindow")
private func axWindowNumber(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

enum WindowProvider {
    static let messagingTimeout: Float = 0.2

    static var ownProcessID: pid_t {
        ProcessInfo.processInfo.processIdentifier
    }

    /// Every window of every regular running app except this one, unfiltered. Call WindowFilter.listed to
    /// decide what the switcher shows. Empty when Accessibility is not granted.
    static func snapshot() -> [SwitchableWindow] {
        guard AXIsProcessTrusted() else { return [] }
        let layers = windowLayers()
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var result: [SwitchableWindow] = []

        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.processIdentifier != ownProcessID {
            let pid = app.processIdentifier
            let appElement = AXUIElementCreateApplication(pid)
            _ = AXUIElementSetMessagingTimeout(appElement, messagingTimeout)
            let appName = app.localizedName ?? "App"

            for element in AXRead.elements(appElement, "AXWindows") {
                guard AXRead.string(element, "AXRole") == "AXWindow",
                      let number = windowNumber(element) else {
                    continue
                }
                let topLeft = CGRect(
                    origin: AXRead.point(element, "AXPosition") ?? .zero,
                    size: AXRead.size(element, "AXSize") ?? .zero
                )
                let candidate = WindowCandidate(
                    id: number,
                    processID: pid,
                    bundleID: app.bundleIdentifier,
                    title: AXRead.string(element, "AXTitle") ?? "",
                    frame: CoordinateConversion.cocoaFrame(fromTopLeftFrame: topLeft, primaryScreenHeight: primaryHeight),
                    layer: layers[number] ?? 0,
                    isMinimized: AXRead.bool(element, "AXMinimized") ?? false,
                    isAppHidden: app.isHidden
                )
                result.append(SwitchableWindow(candidate: candidate, element: element, appName: appName))
            }
        }
        return result
    }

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

    private static func windowLayers() -> [UInt32: Int] {
        guard let raw = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else {
            return [:]
        }
        var layers: [UInt32: Int] = [:]
        for entry in raw {
            guard let number = entry[kCGWindowNumber as String] as? Int,
                  let layer = entry[kCGWindowLayer as String] as? Int else {
                continue
            }
            layers[UInt32(truncatingIfNeeded: number)] = layer
        }
        return layers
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
