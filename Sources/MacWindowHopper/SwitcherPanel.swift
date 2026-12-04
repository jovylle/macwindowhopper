// SwitcherPanel.swift
// The switcher UI: a borderless, floating panel centered on one screen, with a row of tiles (app icon and
// window title). Colors follow the system appearance (light and dark).
//
// Gotchas:
// - constrainFrameRect returns the rect unchanged. Without it AppKit pushes a panel at the menu bar level
//   below the bar.
// - Level is .popUpMenu. The panel is non-activating; it becomes key only for sticky sessions, so hold
//   sessions never take keyboard focus from the app underneath.
// - Selected-tile colors are resolved with performAsCurrentDrawingAppearance, so they update when the
//   system switches between light and dark.
// - Tile titles are truncated at the tail. An empty title falls back to the app name.

import AppKit
import MacWindowHopperCore

final class SwitcherPanel: NSPanel {
    var onCommand: ((SwitcherCommand) -> Void)?
    var onTileClick: ((Int) -> Void)?
    /// Called when a sticky panel loses key focus (the user clicked elsewhere); it cancels the session.
    var onResignKey: (() -> Void)?

    private static let padding: CGFloat = 16
    private static let spacing: CGFloat = 10
    private static let tileHeight: CGFloat = 116
    private static let tileMaxWidth: CGFloat = 180
    private static let tileMinWidth: CGFloat = 96

    private let effectView = NSVisualEffectView()
    private let row = NSStackView()
    private var tiles: [TileView] = []

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 150),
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
        hasShadow = true

        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 16
        effectView.layer?.masksToBounds = true
        contentView = effectView

        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = Self.spacing
        row.edgeInsets = NSEdgeInsets(top: Self.padding, left: Self.padding, bottom: Self.padding, right: Self.padding)
        row.translatesAutoresizingMaskIntoConstraints = false
        effectView.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            row.topAnchor.constraint(equalTo: effectView.topAnchor),
            row.bottomAnchor.constraint(equalTo: effectView.bottomAnchor),
        ])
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
        }
    }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }

    /// Shows the tiles for `windows` on the screen under the pointer, centered.
    func present(
        _ windows: [SwitchableWindow],
        selectedIndex: Int,
        message: String?,
        on screen: NSScreen,
        takeKeyboard: Bool
    ) {
        rebuildRow(windows, message: message, visibleWidth: screen.visibleFrame.width)
        select(selectedIndex)
        let size = contentSize(for: windows.count, message: message, visibleWidth: screen.visibleFrame.width)
        let visible = screen.visibleFrame
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        setFrame(NSRect(origin: origin, size: size), display: true)
        if takeKeyboard {
            makeKeyAndOrderFront(nil)
        } else {
            orderFrontRegardless()
        }
    }

    func select(_ index: Int) {
        for (position, tile) in tiles.enumerated() {
            tile.isSelected = position == index
        }
    }

    func dismiss() {
        orderOut(nil)
    }

    private func rebuildRow(_ windows: [SwitchableWindow], message: String?, visibleWidth: CGFloat) {
        for view in row.arrangedSubviews {
            row.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        tiles = []
        if let message, windows.isEmpty {
            let label = NSTextField(labelWithString: message)
            label.font = .systemFont(ofSize: 13)
            label.textColor = .labelColor
            row.addArrangedSubview(label)
            return
        }
        let width = tileWidth(count: windows.count, visibleWidth: visibleWidth)
        for (index, window) in windows.enumerated() {
            let tile = TileView(index: index, window: window, width: width)
            tile.onClick = { [weak self] clicked in self?.onTileClick?(clicked) }
            tiles.append(tile)
            row.addArrangedSubview(tile)
        }
    }

    private func tileWidth(count: Int, visibleWidth: CGFloat) -> CGFloat {
        guard count > 0 else { return Self.tileMaxWidth }
        let available = visibleWidth - 80 - Self.padding * 2 - Self.spacing * CGFloat(count - 1)
        return min(Self.tileMaxWidth, max(Self.tileMinWidth, available / CGFloat(count)))
    }

    private func contentSize(for count: Int, message: String?, visibleWidth: CGFloat) -> NSSize {
        if let message, count == 0 {
            let textWidth = (message as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13)]).width
            return NSSize(width: textWidth + Self.padding * 2, height: 56)
        }
        let width = tileWidth(count: count, visibleWidth: visibleWidth)
        let total = Self.padding * 2 + CGFloat(count) * width + Self.spacing * CGFloat(max(count - 1, 0))
        return NSSize(width: total, height: Self.tileHeight + Self.padding * 2)
    }
}

/// One window: its app icon above its title. Clicking it reports its index.
private final class TileView: NSView {
    private static let iconSize: CGFloat = 52

    let index: Int
    var onClick: ((Int) -> Void)?
    var isSelected = false {
        didSet {
            if oldValue != isSelected { refreshColors() }
        }
    }

    init(index: Int, window: SwitchableWindow, width: CGFloat) {
        self.index = index
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        translatesAutoresizingMaskIntoConstraints = false

        let icon = NSImageView(image: NSRunningApplication(processIdentifier: window.candidate.processID)?.icon
            ?? NSImage(named: NSImage.applicationIconName)
            ?? NSImage())
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false

        let title = window.candidate.title.isEmpty ? window.appName : window.candidate.title
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 12)
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 2
        label.translatesAutoresizingMaskIntoConstraints = false

        addSubview(icon)
        addSubview(label)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            heightAnchor.constraint(equalToConstant: 116),
            icon.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.widthAnchor.constraint(equalToConstant: Self.iconSize),
            icon.heightAnchor.constraint(equalToConstant: Self.iconSize),
            label.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 8),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
        ])
    }

    /// Tiles are built in code only; storyboards and nib archives are not used.
    required init?(coder: NSCoder) {
        return nil
    }

    override func mouseDown(with event: NSEvent) {
        onClick?(index)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshColors()
    }

    private func refreshColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = isSelected
                ? NSColor.controlAccentColor.withAlphaComponent(0.85).cgColor
                : NSColor.clear.cgColor
        }
    }
}
