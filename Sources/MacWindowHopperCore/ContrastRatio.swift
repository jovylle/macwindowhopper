// ContrastRatio.swift
// The WCAG 2.x contrast ratio between two 0xRRGGBB colors: (L1 + 0.05) / (L2 + 0.05), where L is the relative
// luminance of the sRGB color. Pure arithmetic. The look presets' tests use it to check their palettes.
//
// Gotchas:
// - Input is an opaque 0xRRGGBB value. A translucent color must be blended onto its background first.
// - The ratio runs from 1 (no contrast) to 21 (black on white). The order of the two colors does not matter.

import Foundation

public enum ContrastRatio {
    /// The WCAG relative luminance of a 0xRRGGBB color, from 0 (black) to 1 (white).
    public static func luminance(_ hex: UInt32) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let channel = Double((hex >> shift) & 0xFF) / 255
            return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }

    /// The WCAG contrast ratio of two 0xRRGGBB colors.
    public static func ratio(_ first: UInt32, _ second: UInt32) -> Double {
        let a = luminance(first)
        let b = luminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}
