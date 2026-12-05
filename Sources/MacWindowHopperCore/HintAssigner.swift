// HintAssigner.swift
// Hop Hints: the letter on each switcher row, and the key that jumps straight to that row. Letters are
// assigned in list order from ASDFGHJKL, then QWERTYUIOP, then ZXCVBNM: 26 at most. This file also maps
// virtual key codes to those letters, so the event tap and the panel read keys the same way.
//
// Gotchas:
// - Key codes are physical keys (kVK_ANSI_* on the US layout). On another layout the keycap shows the letter
//   of the same physical key, which may not be the character that layout prints.
// - Letters are stored in upper case. Lookups accept either case.
// - Beyond 26 windows there is no hint: that row shows no letter and its key does nothing.

public enum HintAssigner {
    /// The hint letters in assignment order. Index 0 is the first row.
    public static let letters: [Character] = Array("ASDFGHJKLQWERTYUIOPZXCVBNM")

    /// The virtual key code (kVK_ANSI_*) of each hint letter. Plain numbers keep this file free of Carbon.
    private static let keyCodes: [Character: UInt16] = [
        "A": 0, "S": 1, "D": 2, "F": 3, "H": 4, "G": 5, "Z": 6, "X": 7, "C": 8, "V": 9, "B": 11,
        "Q": 12, "W": 13, "E": 14, "R": 15, "Y": 16, "T": 17, "O": 31, "U": 32, "I": 34, "P": 35,
        "L": 37, "J": 38, "K": 40, "N": 45, "M": 46,
    ]

    private static let letterByKeyCode: [UInt16: Character] = {
        var table: [UInt16: Character] = [:]
        for (letter, keyCode) in keyCodes {
            table[keyCode] = letter
        }
        return table
    }()

    /// The hint letter for the row at `index`, or nil when the index is negative or past the 26 letters.
    public static func letter(forIndex index: Int) -> Character? {
        guard index >= 0, index < letters.count else { return nil }
        return letters[index]
    }

    /// The row index a hint letter points at (case-insensitive), or nil when the character is not a hint letter.
    public static func index(forLetter letter: Character) -> Int? {
        guard let upper = normalized(letter) else { return nil }
        return letters.firstIndex(of: upper)
    }

    /// The hint letters in use for a list of `count` rows, in row order.
    public static func letters(count: Int) -> [Character] {
        Array(letters.prefix(max(count, 0)))
    }

    /// The hint letter for a key press, or nil when the key is not a letter key. Uses physical key codes.
    public static func letter(forKeyCode keyCode: UInt16) -> Character? {
        letterByKeyCode[keyCode]
    }

    /// The virtual key code for a hint letter (case-insensitive), or nil when it is not a hint letter.
    public static func keyCode(forLetter letter: Character) -> UInt16? {
        guard let upper = normalized(letter) else { return nil }
        return keyCodes[upper]
    }

    /// The upper-case form of a single character, or nil when upper-casing gives more than one character (such
    /// as "ß" becoming "SS"). Never traps.
    private static func normalized(_ letter: Character) -> Character? {
        let upper = letter.uppercased()
        guard upper.count == 1 else { return nil }
        return upper.first
    }
}
