// SwitcherSelectionTests.swift
// Selection wraps at both ends, opens on the previous window, quick press picks index 1, and keys map to
// the right commands, including the action keys (Backspace, Shift+Backspace), "/" and Up/Down.
//
// Gotchas:
// - Key codes are the HIToolbox numbers (kVK_*), so these tests fail if a key constant is typed wrong.

import Testing
@testable import MacWindowHopperCore

@Suite("Switcher selection")
struct SwitcherSelectionTests {
    @Test func nextWrapsToTheFirstWindow() {
        var selection = SwitcherSelection(count: 3, index: 2)
        selection.next()
        #expect(selection.index == 0)
    }

    @Test func previousWrapsToTheLastWindow() {
        var selection = SwitcherSelection(count: 3, index: 0)
        selection.previous()
        #expect(selection.index == 2)
    }

    @Test func openingIndexIsThePreviousWindow() {
        #expect(SwitcherSelection.openingIndex(count: 4) == 1)
        #expect(SwitcherSelection.openingIndex(count: 2) == 1)
    }

    @Test func singleOrNoWindowStaysAtZero() {
        #expect(SwitcherSelection.openingIndex(count: 1) == 0)
        var one = SwitcherSelection(count: 1)
        one.next()
        one.previous()
        #expect(one.index == 0)
        var none = SwitcherSelection(count: 0)
        none.next()
        none.previous()
        #expect(none.index == 0)
    }

    @Test func quickPressPicksIndexOne() {
        #expect(SwitcherSelection.openingIndex(count: 5) == 1)
    }

    @Test func quickPressThresholdIsOneHundredMilliseconds() {
        #expect(SwitcherSelection.isQuickPress(elapsed: 0.05))
        #expect(SwitcherSelection.isQuickPress(elapsed: 0.099))
        #expect(!SwitcherSelection.isQuickPress(elapsed: 0.1))
        #expect(!SwitcherSelection.isQuickPress(elapsed: 0.5))
    }

    @Test func outOfRangeInitialIndexIsClamped() {
        #expect(SwitcherSelection(count: 3, index: 9).index == 2)
        #expect(SwitcherSelection(count: 3, index: -4).index == 0)
    }

    @Test func tabAndGraveAndArrowsMapToCommands() {
        #expect(SwitcherKey.command(keyCode: 48, shift: false) == .next)
        #expect(SwitcherKey.command(keyCode: 48, shift: true) == .previous)
        #expect(SwitcherKey.command(keyCode: 50, shift: false) == .previous)
        #expect(SwitcherKey.command(keyCode: 124, shift: false) == .right)
        #expect(SwitcherKey.command(keyCode: 123, shift: false) == .left)
        #expect(SwitcherKey.command(keyCode: 36, shift: false) == .commit)
        #expect(SwitcherKey.command(keyCode: 76, shift: false) == .commit)
        #expect(SwitcherKey.command(keyCode: 53, shift: false) == .cancel)
        #expect(SwitcherKey.command(keyCode: 0, shift: false) == nil)
    }

    @Test func backspaceClosesAndShiftBackspaceQuits() {
        #expect(SwitcherKey.command(keyCode: 51, shift: false) == .closeWindow)
        #expect(SwitcherKey.command(keyCode: 51, shift: true) == .quitApp)
    }

    @Test func upAndDownMoveTheSelection() {
        #expect(SwitcherKey.command(keyCode: 126, shift: false) == .up)
        #expect(SwitcherKey.command(keyCode: 125, shift: false) == .down)
        #expect(SwitcherKey.isVerticalArrow(126))
        #expect(SwitcherKey.isVerticalArrow(125))
        #expect(!SwitcherKey.isVerticalArrow(123))
        #expect(!SwitcherKey.isVerticalArrow(51))
    }

    @Test func shiftUpAndShiftDownMoveTheSelectedWindow() {
        #expect(SwitcherKey.command(keyCode: 126, shift: true) == .moveUp)
        #expect(SwitcherKey.command(keyCode: 125, shift: true) == .moveDown)
    }

    @Test func plainArrowsAreDirectionsNotTabSteps() {
        #expect(SwitcherKey.command(keyCode: 126, shift: false) == .up)
        #expect(SwitcherKey.command(keyCode: 125, shift: false) == .down)
        #expect(SwitcherKey.command(keyCode: 123, shift: false) == .left)
        #expect(SwitcherKey.command(keyCode: 124, shift: false) == .right)
        #expect(SwitcherCommand.left != .previous)
        #expect(SwitcherCommand.right != .next)
    }

    @Test func shiftLeftAndShiftRightMoveTheSelectedWindow() {
        #expect(SwitcherKey.command(keyCode: 123, shift: true) == .moveLeft)
        #expect(SwitcherKey.command(keyCode: 124, shift: true) == .moveRight)
    }

    @Test func shiftOnOtherKeysDoesNotChangeTheirCommand() {
        #expect(SwitcherKey.command(keyCode: 36, shift: true) == .commit)
        #expect(SwitcherKey.command(keyCode: 53, shift: true) == .cancel)
        #expect(SwitcherKey.command(keyCode: 50, shift: true) == .previous)
        #expect(SwitcherKey.command(keyCode: 48, shift: true) == .previous)
    }

    @Test func moveCommandsAreDistinctFromTheSelectionCommands() {
        #expect(SwitcherCommand.moveUp != .previous)
        #expect(SwitcherCommand.moveDown != .next)
    }
}
