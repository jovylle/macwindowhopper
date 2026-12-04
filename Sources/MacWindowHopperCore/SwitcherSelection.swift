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
// - Backspace, Shift+Backspace, "/" and Up/Down have fixed meanings here, but the controller decides what they do
//   in the current state: Backspace closes a window, or deletes a character while searching. Up/Down are passed
//   through by the event tap during a hold session (SwitcherKey.isVerticalArrow), so arrows still reach the app.
// - Typed characters (.typed) only come from the panel while it is searching. Outside search they are ignored.

import Foundation

public enum SwitcherCommand: Equatable, Sendable {
    case next
    case previous
    case commit
    case cancel
    /// A Hop Hints letter: jump to that row and commit it at once (see HintAssigner).
    case hop(Character)
    /// Backspace: close the selected window (the controller turns it into a delete while searching).
    case closeWindow
    /// Shift+Backspace: quit the selected window's app.
    case quitApp
    /// "/": start type-to-filter search. In a hold session this makes the session sticky first.
    case startSearch
    /// A character typed into the search query (see WindowSearch.isTypeable).
    case typed(Character)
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
    public static let slash: UInt16 = 44

    /// The command a key press means while the switcher is open, or nil for keys it ignores.
    /// - Parameter shift: whether Shift is held (Shift+Tab goes back).
    public static func command(keyCode: UInt16, shift: Bool) -> SwitcherCommand? {
        switch keyCode {
        case tab: return shift ? .previous : .next
        case grave: return .previous
        case rightArrow: return .next
        case leftArrow: return .previous
        case returnKey, keypadEnter: return .commit
        case escape: return .cancel
        case upArrow: return .previous
        case downArrow: return .next
        case backspace: return shift ? .quitApp : .closeWindow
        case slash: return .startSearch
        default: return nil
        }
    }

    /// True for Up and Down. The event tap lets these through during a hold session; they only move the
    /// selection once search has the keyboard.
    public static func isVerticalArrow(_ keyCode: UInt16) -> Bool {
        keyCode == upArrow || keyCode == downArrow
    }
}
