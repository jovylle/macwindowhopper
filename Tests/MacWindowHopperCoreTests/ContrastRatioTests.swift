// ContrastRatioTests.swift
// The WCAG contrast ratio: known values (black on white, identical colors, a 4.54:1 gray), symmetry and the luminance
// endpoints.
//
// Gotchas:
// - The expected values are the WCAG 2 formula's results, not rounded from a tool. Tolerances are 0.001 to 0.01.

import Testing
@testable import MacWindowHopperCore

@Suite("Contrast ratio")
struct ContrastRatioTests {
    @Test func blackOnWhiteIs21() {
        #expect(abs(ContrastRatio.ratio(0x000000, 0xFFFFFF) - 21) < 0.001)
    }

    @Test func identicalColorsHaveNoContrast() {
        #expect(abs(ContrastRatio.ratio(0x777777, 0x777777) - 1) < 0.001)
    }

    @Test func grayOf767676OnWhiteIsAbout454() {
        #expect(abs(ContrastRatio.ratio(0x767676, 0xFFFFFF) - 4.54) < 0.01)
    }

    @Test func orderOfTheColorsDoesNotMatter() {
        #expect(ContrastRatio.ratio(0x15130F, 0xF2A33A) == ContrastRatio.ratio(0xF2A33A, 0x15130F))
    }

    @Test func luminanceRunsFromBlackToWhite() {
        #expect(ContrastRatio.luminance(0x000000) == 0)
        #expect(abs(ContrastRatio.luminance(0xFFFFFF) - 1) < 0.001)
    }
}
