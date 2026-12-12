// LookPreview.swift
// The miniature of one look on a Settings card. It is the switcher's own drawing (HopPanelView) with three fake
// windows, shown at a reduced scale. The view's bounds are the full-size panel without its shadow margin, and its
// frame is the card's preview size, so AppKit scales the drawing down.
//
// Gotchas:
// - The scale comes from the bounds, not from a transform. Every card uses the same bounds (the regular-density
//   panel), so all cards share one scale. A compact look is shorter inside the same box.
// - SwiftUI resizes the view after configure, and a frame change resets the bounds. So setFrameSize pins the bounds
//   again. The layer masks the panel to the card, so the panel's shadow edge does not spill onto the card.
// - hitTest returns nil, so clicks reach the card's button, not this view.
// - The appearance is passed in. A look that follows the system uses the Settings window's color scheme.
// - The miniature follows the View setting: cards or list. Each fills the same preview box, so the cards style has its
//   own bounds (a different panel width), and so its own scale.
// - It reads no windows and no apps. Its icons are the demo's placeholder squares (DemoRender.miniatureContent).

import AppKit
import MacWindowHopperCore

final class LookPreviewView: NSView {
    private let panel = HopPanelView()

    /// The view style the miniature draws (Settings > Look > View). The cards or the list fill the same preview box.
    private var style = AppSettings.ViewStyle.list

    /// The regular-density panel without its shadow margin, for `style`: the bounds every card shows.
    private static func fullPanelSize(for style: AppSettings.ViewStyle) -> NSSize {
        var layout = HopLayout()
        layout.viewStyle = style
        return HopPanelView.panelSize(for: DemoRender.miniatureContent(layout: layout))
    }

    /// The bounds the drawing uses. The view scales them into its frame.
    private var fixedBounds: NSRect {
        let size = Self.fullPanelSize(for: style)
        return NSRect(x: HopMetrics.shadowMargin, y: HopMetrics.shadowMargin, width: size.width, height: size.height)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        addSubview(panel)
        bounds = fixedBounds
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        bounds = fixedBounds
    }

    /// Built in code only; storyboards and nib archives are not used.
    required init?(coder: NSCoder) {
        return nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    /// Draws `look` in dark or light. The panel's frame is its full window size; the visible part is the panel itself.
    func configure(_ look: LookPreset, dark: Bool, style: AppSettings.ViewStyle) {
        self.style = style
        var layout = HopLayout(look: look)
        layout.viewStyle = style
        let content = DemoRender.miniatureContent(layout: layout)
        guard let appearance = NSAppearance(named: dark ? .darkAqua : .aqua) else {
            return
        }
        panel.appearance = appearance
        panel.configure(content, appearance: appearance)
        panel.frame = NSRect(origin: .zero, size: HopPanelView.windowSize(for: content))
        bounds = fixedBounds
    }
}
