// SwitcherPanel.swift
// The switcher window: a borderless, non-activating floating panel centered on one screen. It hosts
// HopPanelView (the Hop Hints chrome and rows). It fades in over 90 ms when it was hidden; with Reduce Motion
// on it appears at once. Selection changes never animate.
//
// Gotchas:
// - constrainFrameRect returns the rect unchanged. Without it AppKit pushes a panel at the menu bar level
//   below the bar.
// - Level is .popUpMenu. The panel is non-activating; it becomes key only for sticky sessions, so hold
//   sessions never take keyboard focus from the app underneath.
// - The window has no system shadow and a clear background. The view draws the solid panel and its shadow
//   inside a margin, so only that shape is visible.
// - Plain letter keys reach the panel only while it is key (sticky sessions). A letter becomes .hop, and the
//   controller decides whether a row has that hint.
// - While searching (isSearching, set by the controller), letters, digits and space become .typed with the
//   key's character, so the query follows the layout the user types in. Option is allowed then: a held Option
//   (a hold session that became sticky with "/") must not block typing. Command and Control still do not type.
//   The hint letters use the physical key (HintAssigner), as before, and only outside search.
// - Colors follow the window's effective appearance (light and dark), resolved each time the panel shows.

import AppKit
import MacWindowHopperCore

final class SwitcherPanel: NSPanel {
    var onCommand: ((SwitcherCommand) -> Void)?
    /// Called with the window index when a row is clicked; the controller commits that window.
    var onRowClick: ((Int) -> Void)?
    /// Called when a sticky panel loses key focus (the user clicked elsewhere); it cancels the session.
    var onResignKey: (() -> Void)?
    /// True while the controller is searching. Set on every present, so keys match what is on screen.
    var isSearching = false

    private static let fadeDuration: TimeInterval = 0.09

    private let hopView = HopPanelView()

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 200),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isFloatingPanel = true
        level = .popUpMenu
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        contentView = hopView
        hopView.onRowClick = { [weak self] index in self?.onRowClick?(index) }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    override func keyDown(with event: NSEvent) {
        let shift = event.modifierFlags.contains(.shift)
        if let command = SwitcherKey.command(keyCode: event.keyCode, shift: shift) {
            onCommand?(command)
            return
        }
        if isSearching {
            guard event.modifierFlags.intersection([.command, .control]).isEmpty,
                  let character = event.charactersIgnoringModifiers?.first,
                  WindowSearch.isTypeable(character) else {
                return
            }
            onCommand?(.typed(character))
            return
        }
        // A plain letter (no Command, Option or Control) is a Hop Hints letter.
        let modifiers = event.modifierFlags.intersection([.command, .option, .control])
        if modifiers.isEmpty, let letter = HintAssigner.letter(forKeyCode: event.keyCode) {
            onCommand?(.hop(letter))
        }
    }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }

    /// Shows `content` centered on `screen`. Fades in only when the panel was hidden.
    func present(_ content: HopPanelContent, on screen: NSScreen, takeKeyboard: Bool) {
        let wasHidden = !isVisible
        hopView.configure(content, appearance: effectiveAppearance)
        let size = HopPanelView.windowSize(for: content)
        let visible = screen.visibleFrame
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        setFrame(NSRect(origin: origin, size: size), display: true)

        let fades = wasHidden && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        alphaValue = fades ? 0 : 1
        if takeKeyboard {
            makeKeyAndOrderFront(nil)
        } else {
            orderFrontRegardless()
        }
        if fades {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Self.fadeDuration
                self.animator().alphaValue = 1
            }
        }
    }

    /// Moves the highlight to `index`. Instant: no animation.
    func select(_ index: Int) {
        hopView.select(index)
    }

    func dismiss() {
        orderOut(nil)
        alphaValue = 1
    }
}
