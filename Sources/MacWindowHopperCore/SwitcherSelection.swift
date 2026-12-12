// SwitcherSelection.swift
// Which tile is selected in the switcher, and the rules for opening it. Index 0 is the window you are in;
// the switcher opens on index 1 (the previous window), so one Tab or one quick press reaches it.
// Also maps key presses to switcher commands.
//
// Gotchas:
// - A quick press (Option released within 100 ms of the first Tab) switches to index 1 without showing UI.
// - next/previous wrap around the ends.
// - With 0 or 1 windows there is nothing to move to; selection stays at index 0 and never goes negative.
// - Hop Hints letters are not in SwitcherKey.command. They become .hop(letter) through HintAssigner, and only
//   when the key is a letter key with the right modifiers (the callers check that).
// - Backspace and Shift+Backspace close the selected window and quit its app. Up and Down move the selection in a
//   sticky session. During a hold session the event tap passes them through (SwitcherKey.isVerticalArrow), so
//   arrows still reach the app underneath until the panel has the keyboard. The card view is the exception: its
//   hold session captures Up and Down too (HoldInput.capturesVerticalArrows).
// - The four arrows are .left, .right, .up and .down (Shift makes them .moveLeft, .moveRight, .moveUp, .moveDown).
//   The app decides what they do for the list and for the cards. Tab and grave stay .next and .previous.
// - Shift+Up and Shift+Down are .moveUp and .moveDown. In the custom order they move the selected window one slot
//   (ADR 0005). In the other orders the app treats them as previous and next, as before. In the card view
//   they also move by a card or a grid row (.moveLeft and .moveRight too). This file only maps keys; the app decides
//   what each command does.

import Foundation

public enum SwitcherCommand: Equatable, Sendable {
    case next
    case previous
    /// An arrow key. In the list, Left and Up act as previous and Right and Down as next. In the card view they move
    /// to the neighbouring card (CardGrid.neighbor).
    case left
    case right
    case up
    case down
    case commit
    case cancel
    /// A Hop Hints letter: jump to that row and commit it at once (see HintAssigner).
    case hop(Character)
    /// Backspace: close the selected window.
    case closeWindow
    /// Shift+Backspace: quit the selected window's app.
    case quitApp
    /// Shift+Up: move the selected window one slot up in the custom order (ADR 0005).
    case moveUp
    /// Shift+Down: move the selected window one slot down in the custom order (ADR 0005).
    case moveDown
    /// Shift+Left and Shift+Right: in the card view with the custom order, move the selected window one card.
    /// Elsewhere they act as previous and next, as Left and Right did before.
    case moveLeft
    case moveRight
}

public struct SwitcherSelection: Equatable, Sendable {
    /// Hold Option, press Tab, and release within this many seconds to switch without showing the switcher.
    public static let quickPressThreshold: TimeInterval = 0.1

    public let count: Int
    public private(set) var index: Int

    /// Creates a selection over `count` windows. An out-of-range index is clamped into 0..<count.
    public init(count: Int, index: Int = 0) {
        self.count = max(count, 0)
        self.index = self.count == 0 ? 0 : min(max(index, 0), self.count - 1)
    }

    /// The index the switcher opens on: the previous window when there is one, otherwise the only one.
    public static func openingIndex(count: Int) -> Int {
        count > 1 ? 1 : 0
    }

    /// True when the key was released fast enough to count as a quick press.
    public static func isQuickPress(elapsed: TimeInterval) -> Bool {
        elapsed < quickPressThreshold
    }

    public mutating func next() {
        guard count > 0 else { return }
        index = (index + 1) % count
    }

    public mutating func previous() {
        guard count > 0 else { return }
        index = (index - 1 + count) % count
    }
}

public enum SwitcherKey {
    // Virtual key codes from HIToolbox (kVK_*). Plain numbers keep this file free of Carbon.
    public static let returnKey: UInt16 = 36
    public static let tab: UInt16 = 48
    public static let grave: UInt16 = 50
    public static let escape: UInt16 = 53
    public static let keypadEnter: UInt16 = 76
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    public static let downArrow: UInt16 = 125
    public static let upArrow: UInt16 = 126
    public static let backspace: UInt16 = 51

    /// The command a key press means while the switcher is open, or nil for keys it ignores.
    /// - Parameter shift: whether Shift is held (Shift+Tab goes back).
    public static func command(keyCode: UInt16, shift: Bool) -> SwitcherCommand? {
        switch keyCode {
        case tab: return shift ? .previous : .next
        case grave: return .previous
        case rightArrow: return shift ? .moveRight : .right
        case leftArrow: return shift ? .moveLeft : .left
        case returnKey, keypadEnter: return .commit
        case escape: return .cancel
        case upArrow: return shift ? .moveUp : .up
        case downArrow: return shift ? .moveDown : .down
        case backspace: return shift ? .quitApp : .closeWindow
        default: return nil
        }
    }

    /// True for Up and Down. The event tap lets these through during a hold session; they only move the
    /// selection once the panel has the keyboard (a sticky session).
    public static func isVerticalArrow(_ keyCode: UInt16) -> Bool {
        keyCode == upArrow || keyCode == downArrow
    }
}
