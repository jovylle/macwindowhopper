// HopCardView.swift
// One window as a card in the card view: a large app icon in the middle, the title and the app name under it, the hint
// keycap in the top-left corner and the position glyph (and the screen chip, in All screens) in the top-right corner.
// The cards sit in a grid (CardGrid, Core) that HopPanelView lays out. The Show settings (PanelLayout) switch each
// piece off; the title is always drawn.
//
// Gotchas:
// - The card shares HopTileView with the list row: palette, selected state, click, and press-and-drag in the custom
//   order (including the drop-target highlight). This file only draws.
// - The selected card has the accent fill and an accent outline. The look's row style picks the look of it: bar keeps
//   a 12 pt corner, pill rounds the card more. Unselected cards have a faint fill and the hairline outline.
// - The icon is 52 pt (regular density) or 38 pt (compact). The icon, title and app name are stacked and centered
//   vertically; hiding the icon or the app name shrinks the stack, it does not leave a gap.
// - Titles are one line and truncate at the tail. The title is centered, and so is the app name.
// - The view is flipped (y grows downward). The position glyph is its own non-flipped view (WindowGlyphView).
// - Accessibility reads like a row: "<hint>, <title>, <app name>", plus the screen number when it is shown.

import AppKit
import MacWindowHopperCore

final class HopCardView: HopTileView {
    private static let cornerRadius: CGFloat = 12
    private static let pillCornerRadius: CGFloat = 20
    private static let inset: CGFloat = 8
    private static let regularIconSize: CGFloat = 52
    private static let compactIconSize: CGFloat = 38
    private static let iconGap: CGFloat = 8

    private let hint: Character?
    private let data: HopRow
    private let parts: PanelLayout
    private let hintStyle: LookPreset.HintStyle
    private let rowStyle: LookPreset.RowStyle
    private let glyph: WindowGlyphView?

    init(index: Int, hint: Character?, data: HopRow, layout: HopLayout) {
        self.hint = hint
        self.data = data
        self.parts = layout.parts
        self.hintStyle = layout.look.definition.hintStyle
        self.rowStyle = layout.look.definition.rowStyle
        self.glyph = layout.parts.showsGlyph
            ? WindowGlyphView(windowFrame: data.windowFrame, screenFrame: data.screenFrame)
            : nil
        super.init(index: index)
        if let glyph {
            addSubview(glyph)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.row)
        let spoken = hint.map { "\($0), " } ?? ""
        let screenText = data.screenNumber.map { ", screen \($0)" } ?? ""
        setAccessibilityLabel("\(spoken)\(data.title), \(data.appName)\(screenText)")
        setAccessibilitySelected(isSelected)
    }

    /// Cards are built in code only; storyboards and nib archives are not used.
    required init?(coder: NSCoder) {
        return nil
    }

    override func paletteChanged() {
        glyph?.palette = palette
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        glyph?.frame = NSRect(
            x: newSize.width - Self.inset - HopMetrics.glyphSize.width,
            y: Self.inset + 2,
            width: HopMetrics.glyphSize.width,
            height: HopMetrics.glyphSize.height
        )
    }

    private var iconSize: CGFloat {
        parts.density == .compact ? Self.compactIconSize : Self.regularIconSize
    }

    override func draw(_ dirtyRect: NSRect) {
        drawBackground()
        if parts.showsHintLetters {
            drawKeycap()
        }
        if let screenNumber = data.screenNumber {
            drawScreenChip(screenNumber)
        }
        drawStack()
        drawDropHighlight(radius: rowStyle == .pill ? Self.pillCornerRadius : Self.cornerRadius)
    }

    private func drawBackground() {
        let radius = rowStyle == .pill ? Self.pillCornerRadius : Self.cornerRadius
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        if isSelected {
            let alpha = rowStyle == .pill ? HopMetrics.pillFillAlpha : HopMetrics.selectionFillAlpha
            palette.accent.withAlphaComponent(alpha).setFill()
            shape.fill()
            palette.accent.setStroke()
            shape.lineWidth = 2
            shape.stroke()
        } else {
            palette.text.withAlphaComponent(0.04).setFill()
            shape.fill()
            palette.border.setStroke()
            shape.lineWidth = 1
            shape.stroke()
        }
    }

    /// The icon, the title and the app name, stacked and centered in the card.
    private func drawStack() {
        let titleHeight = HopFonts.lineHeight(HopFonts.title)
        let appHeight = parts.showsAppName ? HopFonts.lineHeight(HopFonts.appName) : 0
        let textHeight = titleHeight + (parts.showsAppName ? 1 + appHeight : 0)
        let iconBlock = parts.showsAppIcon ? iconSize + Self.iconGap : 0
        var y = (bounds.height - (iconBlock + textHeight)) / 2

        if parts.showsAppIcon {
            data.icon.draw(
                in: NSRect(x: (bounds.width - iconSize) / 2, y: y, width: iconSize, height: iconSize),
                from: .zero,
                operation: .sourceOver,
                fraction: 1,
                respectFlipped: true,
                hints: nil
            )
            y += iconBlock
        }

        let textWidth = bounds.width - Self.inset * 2
        drawCenteredTruncated(
            data.title,
            font: HopFonts.title,
            color: palette.text,
            in: NSRect(x: Self.inset, y: y, width: textWidth, height: titleHeight)
        )
        if parts.showsAppName {
            drawCenteredTruncated(
                data.appName,
                font: HopFonts.appName,
                color: palette.secondary,
                in: NSRect(x: Self.inset, y: y + titleHeight + 1, width: textWidth, height: appHeight)
            )
        }
    }

    /// The keycap in the top-left corner: a rounded outline (keycap style) or the letter alone (plain style). Filled
    /// with the accent when the card is selected (keycap style).
    private func drawKeycap() {
        let keycap = NSRect(x: Self.inset, y: Self.inset, width: HopMetrics.keycapSize, height: HopMetrics.keycapSize)
        let path = NSBezierPath(roundedRect: keycap, xRadius: 6, yRadius: 6)
        let letterColor: NSColor
        switch hintStyle {
        case .keycap:
            if isSelected {
                palette.accent.setFill()
                path.fill()
                letterColor = palette.keycapText
            } else {
                palette.border.setStroke()
                path.lineWidth = 1
                path.stroke()
                letterColor = palette.secondary
            }
        case .plain:
            letterColor = isSelected ? palette.accent : palette.secondary
        }
        if let hint {
            drawCentered(String(hint), font: HopFonts.keycap, color: letterColor, in: keycap)
        }
    }

    /// The screen-number chip, left of the glyph (in the corner when the glyph is hidden).
    private func drawScreenChip(_ number: Int) {
        let right = bounds.width - Self.inset - (glyph == nil ? 0 : HopMetrics.glyphSize.width + 6)
        let chip = NSRect(
            x: right - HopMetrics.screenChipWidth,
            y: Self.inset + 2 + (HopMetrics.glyphSize.height - HopMetrics.screenChipHeight) / 2,
            width: HopMetrics.screenChipWidth,
            height: HopMetrics.screenChipHeight
        )
        let outline = NSBezierPath(roundedRect: chip.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        outline.lineWidth = 1
        palette.secondary.withAlphaComponent(0.6).setStroke()
        outline.stroke()
        drawCentered("\(number)", font: HopFonts.screenNumber, color: palette.secondary, in: chip)
    }

    private func drawCenteredTruncated(_ text: String, font: NSFont, color: NSColor, in rect: NSRect) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        paragraph.alignment = .center
        let string = NSAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        )
        string.draw(in: rect)
    }
}
