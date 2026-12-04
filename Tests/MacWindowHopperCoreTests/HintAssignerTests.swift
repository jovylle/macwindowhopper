// HintAssignerTests.swift
// Hint letters follow the home row, then the top row, then the bottom row. Letters map to and from row
// indexes and key codes, ignoring case, and rows past 26 get no hint.

import Testing
@testable import MacWindowHopperCore

@Suite("Hop hint letters")
struct HintAssignerTests {
    @Test func lettersFollowHomeRowThenTopRowThenBottomRow() {
        #expect(HintAssigner.letter(forIndex: 0) == "A")
        #expect(HintAssigner.letter(forIndex: 8) == "L")
        #expect(HintAssigner.letter(forIndex: 9) == "Q")
        #expect(HintAssigner.letter(forIndex: 18) == "P")
        #expect(HintAssigner.letter(forIndex: 19) == "Z")
        #expect(HintAssigner.letter(forIndex: 25) == "M")
    }

    @Test func noHintBeyondTwentySixRowsOrBelowZero() {
        #expect(HintAssigner.letter(forIndex: 26) == nil)
        #expect(HintAssigner.letter(forIndex: -1) == nil)
    }

    @Test func allTwentySixLettersAreDistinct() {
        #expect(Set(HintAssigner.letters).count == 26)
        #expect(HintAssigner.letters.count == 26)
    }

    @Test func indexIsFoundForUpperAndLowerCase() {
        #expect(HintAssigner.index(forLetter: "A") == 0)
        #expect(HintAssigner.index(forLetter: "a") == 0)
        #expect(HintAssigner.index(forLetter: "m") == 25)
    }

    @Test func nonHintCharactersHaveNoIndex() {
        #expect(HintAssigner.index(forLetter: "1") == nil)
        #expect(HintAssigner.index(forLetter: " ") == nil)
        // Upper-casing "ß" gives two characters. It must not trap.
        #expect(HintAssigner.index(forLetter: "ß") == nil)
    }

    @Test func roundTripsForEveryIndex() {
        for index in 0..<26 {
            guard let letter = HintAssigner.letter(forIndex: index) else {
                Issue.record("no letter for index \(index)")
                continue
            }
            #expect(HintAssigner.index(forLetter: letter) == index)
        }
    }

    @Test func lettersInUseArePrefixOfTheOrder() {
        #expect(HintAssigner.letters(count: 3) == ["A", "S", "D"])
        #expect(HintAssigner.letters(count: 0).isEmpty)
        #expect(HintAssigner.letters(count: -2).isEmpty)
        #expect(HintAssigner.letters(count: 30).count == 26)
    }

    @Test func keyCodesMapToLettersAndBack() {
        #expect(HintAssigner.letter(forKeyCode: 0) == "A")
        #expect(HintAssigner.letter(forKeyCode: 46) == "M")
        #expect(HintAssigner.keyCode(forLetter: "Q") == 12)
        #expect(HintAssigner.keyCode(forLetter: "q") == 12)
        for letter in HintAssigner.letters {
            guard let keyCode = HintAssigner.keyCode(forLetter: letter) else {
                Issue.record("no key code for \(letter)")
                continue
            }
            #expect(HintAssigner.letter(forKeyCode: keyCode) == letter)
        }
    }

    @Test func commandKeysAreNotHintLetters() {
        // Tab (48), Return (36), grave (50), Escape (53) and the arrows are commands, not letters.
        for keyCode: UInt16 in [48, 36, 50, 53, 123, 124] {
            #expect(HintAssigner.letter(forKeyCode: keyCode) == nil)
        }
    }
}
