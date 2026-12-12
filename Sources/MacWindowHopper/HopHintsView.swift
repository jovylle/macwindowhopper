// HopHintsView.swift
// The Hop Hints drawing: one solid panel with a header line, a vertical list of window rows, and a footer of
// key hints. Each row has a hint keycap, the app icon, the title and app name, and a position glyph showing
// where the window sits on its screen. Everything is drawn with NSView.draw, so a selection change is instant.
// The Show settings (PanelLayout, Core) decide which of those parts are drawn; the title is always drawn.
//
// Gotchas:
// - The views are flipped (y grows downward), so layout reads top to bottom. The position glyph is its own
//   non-flipped view, because WindowGlyph works in Cocoa coordinates (y grows upward).
// - There is no system shadow and no vibrancy. The panel draws its own shadow inside a margin, so the window
//   edge does not cut it off. The margin is part of the window size (windowSize(for:)).
// - Colors come from the look (HopLayout.look, a LookPreset): HopPalette picks the dark or light side of its palette
//   from the appearance that is passed in. The default look (hop) is the design spec's original values.
// - The look also sets the hint style (keycap or plain letter), the selected-row style (bar or pill) and the panel's
//   corner radius. The row fill and the keycap letter use the look's values; the layout code does not change.
// - The panel keeps the default look's drawing exactly: the same rects, alphas and fonts (checked by the --render-demo
//   hash in the README workflow).
// - Titles are one line and truncate at the tail. A newline in a title becomes a space.
// - At most 9 rows show. The visible page follows the selection (ListViewport), and it moves only when the
//   selection leaves it.
// - Custom order (allowsReorder, set from session.order == .custom) changes the mouse. A press records the point and
//   commits only on release, and only if the pointer did not move more than 6 pt (window coordinates). Past 4 pt it is
//   a drag: release on a visible row moves that row there (HopPanelView.onMove). Release off the visible page, or on
//   the same row, does nothing. A drag never commits, and the drop itself does not commit either. The drop uses the
//   pointer's height only. Outside custom order a press commits on mouse down, as before, and a drag does nothing.
// - While a drag runs, a picture of the dragged tile follows the pointer (the ghost, with a shadow), the original is
//   faded to 30%, and the tile under the pointer gets an accent fill and a solid 3 pt outline (the drop lands there). The drag threshold is 6 pt, so a click with a slightly moving pointer still commits.
// - A drag in a hold session does not end it: the panel does not take the keyboard, and nothing here calls the
//   session on mouse down or during the drag. If Option is released during the drag, the session commits as it does
//   now (SwitcherController.optionReleased), and the drop that follows finds no session and does nothing.
// - The panel width follows the longest title, from 420 to 460 points (plus room for the screen chip when shown).
//   Height follows the visible row count and the parts that are drawn (PanelLayout.height).
// - All screens (more than one screen, and the setting): each row shows a screen-number chip left of its glyph (when
//   Screen number is on), the header reads "All screens · N windows", and each glyph is drawn against the row's own
//   screen (HopRow.screenFrame). With one screen nothing changes, even in All screens.
// - Row views report accessibility label "<hint>, <title>, <app name>" and their selected state. The hint is left out
//   when Hint letters are off.
// - Density (row height 44 or 36), the position glyph and the app name come from HopLayout, which the app builds
//   from AppSettings. With the defaults the drawing is exactly the original layout. Hiding the glyph widens the
//   title; hiding the app name centers the title in the row; hiding the keycap or the icon moves the title left.
// - The footer shows the key hints (Key hints on, with rows), or a notice (for example "This window cannot be closed"),
//   or the Accessibility note when there are no rows. It is not drawn when it has nothing to say. Escape cancels, but
//   the footer does not say so.
// - Card view (HopLayout.viewStyle == .cards, the default from Settings): the rows are HopCardView tiles in a grid
//   (CardGrid, Core). Columns, visible grid rows, arrow navigation and the drop target come from CardGrid; the panel
//   is at least 420 pt wide and the cards are centered in it. The tiles share HopTileView (mouse, selection) with the
//   list rows, so clicking, dragging and the custom order behave the same. The render demo and the look previews
//   always use the list (HopLayout's own default), so their hash is unchanged.
// - The default footer must fit the minimum panel (420 pt) without truncating. Check it with
//   --render-demo --short-titles, which draws the panel at its minimum width. "⇧⇥ back" is not in the footer
//   (Shift+Tab still works; README lists it).

import AppKit
import MacWindowHopperCore

enum HopMetrics {
    /// The panel's width limits. Short titles get the minimum; the widest title is capped at the maximum.
    static let minimumPanelWidth: CGFloat = 420
    static let maximumPanelWidth: CGFloat = 460
    /// Room around the panel for its shadow (blur 24, offset 8).
    static let shadowMargin: CGFloat = 32
    // The layout numbers live in PanelLayout (Core), so the tests check the same values the panel draws with.
    static let padding = PanelLayout.padding
    static let barHeight = PanelLayout.barHeight
    static let gap = PanelLayout.gap
    static let regularRowHeight = PanelLayout.regularRowHeight
    static let compactRowHeight = PanelLayout.compactRowHeight
    static let rowSpacing = PanelLayout.rowSpacing
    static let maxVisibleRows = PanelLayout.maxVisibleRows
    static let messageHeight = PanelLayout.messageHeight
    static let keycapSize: CGFloat = 24
    static let iconSize: CGFloat = 28
    static let glyphSize = NSSize(width: 30, height: 19)
    /// The screen-number chip (All screens): its size, and the room it takes with its gap on the right.
    static let screenChipWidth: CGFloat = 20
    static let screenChipHeight: CGFloat = 16
    static let screenChipReserve = PanelLayout.screenChipReserve
    static let selectionBarWidth: CGFloat = 3
    static let accentFillAlpha: CGFloat = 0.85
    static let selectionFillAlpha: CGFloat = 0.14
    /// The fill of a selected row in the pill style (LookPreset.RowStyle.pill).
    static let pillFillAlpha: CGFloat = 0.18
}

enum HopFonts {
    static let title = NSFont.systemFont(ofSize: 13, weight: .medium)
    static let appName = NSFont.systemFont(ofSize: 11, weight: .regular)
    static let keycap = NSFont.monospacedSystemFont(ofSize: 12, weight: .bold)
    static let screenNumber = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
    static let header = NSFont.systemFont(ofSize: 11, weight: .semibold)
    static let caption = NSFont.systemFont(ofSize: 11, weight: .regular)
    static let message = NSFont.systemFont(ofSize: 13, weight: .medium)

    /// The height of one line of text in `font`: ascender, descender and leading.
    static func lineHeight(_ font: NSFont) -> CGFloat {
        font.ascender - font.descender + font.leading
    }
}

/// The colors of one look in one appearance. Built from the look's palette (LookPreset.Palette), in sRGB.
struct HopPalette {
    let background: NSColor
    let text: NSColor
    let secondary: NSColor
    /// The hairline: the keycap outline and the panel edge.
    let border: NSColor
    let accent: NSColor
    /// The letter on the selected keycap (the keycap is filled with the accent).
    let keycapText: NSColor

    /// The hop look in dark appearance: the default before any panel is configured.
    static let dark = HopPalette(LookPreset.hop.palette.dark)

    init(_ colors: LookPreset.Palette.Colors) {
        background = NSColor(hopHex: colors.background)
        text = NSColor(hopHex: colors.text)
        secondary = NSColor(hopHex: colors.secondaryText)
        border = NSColor(hopHex: colors.hairline)
        accent = NSColor(hopHex: colors.accent)
        keycapText = NSColor(hopHex: colors.accentText)
    }

    /// The palette of `look` for the dark or light side, picked from `appearance`.
    static func matching(_ appearance: NSAppearance, look: LookPreset) -> HopPalette {
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return HopPalette(isDark ? look.palette.dark : look.palette.light)
    }
}

/// How the panel is drawn: which parts show and how big the rows are (PanelLayout, from the settings), and the look's
/// drawing style. The defaults (hop, every part on) are the original layout.
struct HopLayout: Equatable {
    /// The parts drawn, the density and the panel height inputs.
    var parts: PanelLayout
    /// The look: its palette, hint style, row style and corner radius.
    var look: LookPreset
    /// Cards (a grid) or the list. This type's default is the list, so the demo and the look previews keep the original
    /// drawing; the app passes the Settings value through init(settings:).
    var viewStyle: AppSettings.ViewStyle

    init(
        parts: PanelLayout = PanelLayout(),
        look: LookPreset = LookPreset.defaultPreset,
        viewStyle: AppSettings.ViewStyle = .list
    ) {
        self.parts = parts
        self.look = look
        self.viewStyle = viewStyle
    }

    /// The layout the settings ask for: the parts, the density, the look and the view style.
    init(settings: AppSettings) {
        self.init(parts: PanelLayout(settings: settings), look: settings.lookPreset, viewStyle: settings.viewStyle)
    }

    /// The layout a look draws with: its density, glyph and app name, and every other part on. Always the list.
    init(look: LookPreset) {
        self.init(parts: PanelLayout(settings: AppSettings.defaults.applying(look)), look: look, viewStyle: .list)
    }

    var isCards: Bool {
        viewStyle == .cards
    }

    var rowHeight: CGFloat {
        parts.rowHeight
    }

    /// The panel's corner radius, from the look.
    var cornerRadius: CGFloat {
        look.definition.cornerRadius
    }
}

/// One window as the panel shows it.
struct HopRow {
    let title: String
    let appName: String
    let icon: NSImage
    /// The window frame in Cocoa coordinates (bottom-left origin).
    let windowFrame: CGRect
    /// The frame of the screen this window is on, in Cocoa coordinates. The position glyph is drawn against it.
    let screenFrame: CGRect
    /// The 1-based number shown in the screen chip, or nil when no chip is shown.
    let screenNumber: Int?
}

/// Everything the panel draws. The app builds it from live windows; the render demo builds it from fake data.
struct HopPanelContent {
    var rows: [HopRow]
    var selectedIndex: Int
    /// Shown in the centered message area when there are no rows.
    var message: String?
    /// The screen's name, or nil to show "This screen".
    var screenName: String?
    /// With no rows: the footer points at Accessibility settings.
    var showsAccessibilityHint: Bool
    /// The parts drawn, the density and the look. The default is the original layout.
    var layout = HopLayout()
    /// A one-line footer notice that replaces the footer hints while it is set.
    var notice: String?
    /// True when the rows come from more than one screen (All screens): the header says so and each row shows its
    /// screen number.
    var showsScreenNumbers = false
    /// True in the custom order: a row can be dragged to another visible row (HopPanelView.onMove).
    var allowsReorder = false

    /// True when the screen-number chips are drawn: All screens with more than one screen, and the Screen number setting.
    var showsChips: Bool {
        showsScreenNumbers && layout.parts.showsScreenChip
    }

    /// True when the footer has a message that is not a key hint: a notice, or the Accessibility note with no rows.
    /// A message keeps the footer row even when Key hints are off.
    var hasFooterMessage: Bool {
        notice != nil || (rows.isEmpty && showsAccessibilityHint)
    }

    /// The footer's text, or nil when the footer is not drawn. A notice comes first, then the Accessibility note (no
    /// rows), then the key hints (rows, and Key hints on). Hint letters are named only when they are on.
    var footerText: String? {
        if let notice { return notice }
        if rows.isEmpty {
            return showsAccessibilityHint ? "Open Accessibility settings in the menu bar" : nil
        }
        guard layout.parts.showsKeyHints else { return nil }
        return layout.parts.showsHintLetters
            ? "\u{21E5} next   letter hops   \u{232B} close   \u{21E7}\u{232B} quit"
            : "\u{21E5} next   \u{232B} close   \u{21E7}\u{232B} quit"
    }

    /// Builds the content for the live switcher: one row per window, with its icon and display title. `screens` is
    /// the array the windows' screenIndex values refer to. `screen` is the one under the pointer (the header name).
    static func make(
        windows: [SwitchableWindow],
        selectedIndex: Int,
        message: String?,
        screen: NSScreen,
        screens: [NSScreen],
        showsAllScreens: Bool,
        needsAccessibility: Bool,
        layout: HopLayout = HopLayout(),
        notice: String? = nil,
        allowsReorder: Bool = false
    ) -> HopPanelContent {
        // With one screen, All screens looks like This screen: no chips and the usual header.
        let showsScreenNumbers = showsAllScreens && screens.count > 1
        let showsChips = showsScreenNumbers && layout.parts.showsScreenChip
        let rows = windows.map { window -> HopRow in
            let raw = window.candidate.title.isEmpty ? window.appName : window.candidate.title
            let icon = NSRunningApplication(processIdentifier: window.candidate.processID)?.icon
                ?? NSImage(named: NSImage.applicationIconName)
                ?? NSImage()
            let windowScreen = screens.indices.contains(window.screenIndex) ? screens[window.screenIndex] : screen
            return HopRow(
                title: raw.components(separatedBy: .newlines).joined(separator: " "),
                appName: window.appName,
                icon: icon,
                windowFrame: window.candidate.frame,
                screenFrame: windowScreen.frame,
                screenNumber: showsChips ? window.screenIndex + 1 : nil
            )
        }
        return HopPanelContent(
            rows: rows,
            selectedIndex: selectedIndex,
            message: message,
            screenName: screen.localizedName,
            showsAccessibilityHint: needsAccessibility,
            layout: layout,
            notice: notice,
            showsScreenNumbers: showsScreenNumbers,
            allowsReorder: allowsReorder
        )
    }
}

/// The whole panel: header, rows (or a message), footer, and the panel background with its shadow.
final class HopPanelView: NSView {
    /// Called with the window's index when a row is clicked.
    var onRowClick: ((Int) -> Void)?
    /// Called with (from, to) when a row is dragged to another visible row in the custom order. Never called for a
    /// drop on the same row or off the visible page.
    var onMove: ((Int, Int) -> Void)?

    private var content = HopPanelContent(
        rows: [],
        selectedIndex: 0,
        message: nil,
        screenName: nil,
        showsAccessibilityHint: false
    )
    private var palette = HopPalette.dark
    /// The first visible row (list) or the first visible grid row (cards).
    private var viewportStart = 0
    private var rowViews: [HopTileView] = []
    /// The picture of the dragged tile that follows the pointer (moveGhost).
    private var ghost: NSImageView?

    override var isFlipped: Bool { true }

    /// The size of the whole window for `content`: the panel plus the shadow margin on every side.
    static func windowSize(for content: HopPanelContent) -> NSSize {
        let panel = panelSize(for: content)
        return NSSize(
            width: panel.width + HopMetrics.shadowMargin * 2,
            height: panel.height + HopMetrics.shadowMargin * 2
        )
    }

    /// The size of the panel itself, without the shadow margin.
    static func panelSize(for content: HopPanelContent) -> NSSize {
        if content.layout.isCards {
            let parts = content.layout.parts
            let width = max(parts.cardsWidth(count: content.rows.count), HopMetrics.minimumPanelWidth)
            return NSSize(
                width: ceil(width),
                height: parts.cardsHeight(count: content.rows.count, hasMessage: content.hasFooterMessage)
            )
        }
        let widest = content.rows.reduce(CGFloat(0)) { max($0, titleWidth($1.title)) }
        let chrome = content.layout.parts.chromeWidth(showsChips: content.showsChips)
        let width = min(max(chrome + widest, HopMetrics.minimumPanelWidth), HopMetrics.maximumPanelWidth)
        let height = content.layout.parts.height(rowCount: content.rows.count, hasMessage: content.hasFooterMessage)
        return NSSize(width: ceil(width), height: height)
    }

    /// Shows `content`, using the palette of `appearance`.
    func configure(_ content: HopPanelContent, appearance: NSAppearance) {
        self.content = content
        palette = HopPalette.matching(appearance, look: content.layout.look)
        viewportStart = viewport(selected: content.selectedIndex, current: 0)
        rebuildRows()
    }

    /// The first visible row (list) or grid row (cards) for `selected`.
    private func viewport(selected: Int, current: Int) -> Int {
        if content.layout.isCards {
            return CardGrid(count: content.rows.count).firstVisibleRow(selected: selected, current: current)
        }
        return ListViewport.start(
            count: content.rows.count,
            selected: selected,
            current: current,
            rows: HopMetrics.maxVisibleRows
        )
    }

    /// Moves the selection. The rows are rebuilt only when the visible page changes.
    func select(_ index: Int) {
        content.selectedIndex = index
        let start = viewport(selected: index, current: viewportStart)
        if start == viewportStart {
            for row in rowViews {
                row.isSelected = row.index == index
            }
        } else {
            viewportStart = start
            rebuildRows()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        palette = HopPalette.matching(effectiveAppearance, look: content.layout.look)
        for row in rowViews {
            row.palette = palette
        }
        needsDisplay = true
    }

    private var panelRect: NSRect {
        let size = Self.panelSize(for: content)
        return NSRect(x: HopMetrics.shadowMargin, y: HopMetrics.shadowMargin, width: size.width, height: size.height)
    }

    /// The top of the list area: below the header when the header is drawn.
    private var listTop: CGFloat {
        let panel = panelRect
        let header = content.layout.parts.showsHeader ? HopMetrics.barHeight + HopMetrics.gap : 0
        return panel.minY + HopMetrics.padding + header
    }

    private func rebuildRows() {
        for row in rowViews {
            row.removeFromSuperview()
        }
        rowViews = []
        guard !content.rows.isEmpty else {
            needsDisplay = true
            return
        }
        if content.layout.isCards {
            rebuildCards()
            return
        }
        let panel = panelRect
        let innerWidth = panel.width - HopMetrics.padding * 2
        let firstRowY = listTop
        let end = min(viewportStart + HopMetrics.maxVisibleRows, content.rows.count)

        for index in viewportStart..<max(end, viewportStart) {
            // Hint letters are drawn only when they are on (Settings). Off, the row has no keycap and no hint.
            let hint = content.layout.parts.showsHintLetters ? HintAssigner.letter(forIndex: index) : nil
            let row = HopRowView(
                index: index,
                hint: hint,
                data: content.rows[index],
                layout: content.layout
            )
            row.palette = palette
            row.isSelected = index == content.selectedIndex
            row.onClick = { [weak self] clicked in self?.onRowClick?(clicked) }
            row.allowsReorder = content.allowsReorder
            row.onDrop = { [weak self] from, windowPoint in self?.dragEnded(from: from, at: windowPoint) }
            row.onDragUpdate = { [weak self] from, windowPoint in self?.dragMoved(from: from, at: windowPoint) }
            let slot = CGFloat(index - viewportStart)
            row.frame = NSRect(
                x: panel.minX + HopMetrics.padding,
                y: firstRowY + slot * (content.layout.rowHeight + HopMetrics.rowSpacing),
                width: innerWidth,
                height: content.layout.rowHeight
            )
            addSubview(row)
            rowViews.append(row)
        }
        needsDisplay = true
    }

    /// The card grid's left edge: the cards are centered in the panel.
    private var gridOriginX: CGFloat {
        let panel = panelRect
        let columns = CardGrid(count: content.rows.count).columns
        return panel.midX - CardGrid.contentWidth(columns: columns) / 2
    }

    /// Builds the visible cards of the grid.
    private func rebuildCards() {
        let grid = CardGrid(count: content.rows.count)
        let cardHeight = CardGrid.cardHeight(for: content.layout.parts.density)
        let originX = gridOriginX
        let originY = listTop
        for index in grid.visibleIndexes(from: viewportStart) {
            let hint = content.layout.parts.showsHintLetters ? HintAssigner.letter(forIndex: index) : nil
            let card = HopCardView(index: index, hint: hint, data: content.rows[index], layout: content.layout)
            card.palette = palette
            card.isSelected = index == content.selectedIndex
            card.onClick = { [weak self] clicked in self?.onRowClick?(clicked) }
            card.allowsReorder = content.allowsReorder
            card.onDrop = { [weak self] from, windowPoint in self?.dragEnded(from: from, at: windowPoint) }
            card.onDragUpdate = { [weak self] from, windowPoint in self?.dragMoved(from: from, at: windowPoint) }
            let column = CGFloat(grid.column(of: index))
            let row = CGFloat(grid.row(of: index) - viewportStart)
            card.frame = NSRect(
                x: originX + column * (CardGrid.cardWidth + CardGrid.spacing),
                y: originY + row * (cardHeight + CardGrid.spacing),
                width: CardGrid.cardWidth,
                height: cardHeight
            )
            addSubview(card)
            rowViews.append(card)
        }
        needsDisplay = true
    }

    /// The row a drop at `windowPoint` (window coordinates) lands on, or nil when the pointer is off the visible page.
    private func dropRow(at windowPoint: NSPoint) -> Int? {
        let point = convert(windowPoint, from: nil)
        if content.layout.isCards {
            return CardGrid(count: content.rows.count).dropIndex(
                pointX: point.x,
                pointY: point.y,
                originX: gridOriginX,
                originY: listTop,
                firstRow: viewportStart,
                cardHeight: CardGrid.cardHeight(for: content.layout.parts.density)
            )
        }
        let pitch = content.layout.rowHeight + HopMetrics.rowSpacing
        let page = rowViews.count
        guard ReorderDrop.isOnPage(pointY: point.y, firstRowY: listTop, pitch: pitch, visibleCount: page) else {
            return nil
        }
        return ReorderDrop.targetRow(
            pointY: point.y,
            firstRowY: listTop,
            pitch: pitch,
            firstVisible: viewportStart,
            visibleCount: page,
            rowCount: content.rows.count
        )
    }

    /// A drag moved: mark the tile the drop would land on. A nil point (drag over) clears the mark.
    private func dragMoved(from index: Int, at windowPoint: NSPoint?) {
        moveGhost(of: index, to: windowPoint)
        var target: Int?
        if let windowPoint, let hovered = dropRow(at: windowPoint), hovered != index {
            target = hovered
        }
        for tile in rowViews {
            tile.isDropTarget = tile.index == target
        }
    }

    /// The floating copy of the dragged tile that follows the pointer. Created on the first move, removed when the drag
    /// ends (a nil point). It is a picture of the tile, so it never takes a mouse event.
    private func moveGhost(of index: Int, to windowPoint: NSPoint?) {
        guard let windowPoint else {
            ghost?.removeFromSuperview()
            ghost = nil
            return
        }
        if ghost == nil {
            guard let tile = rowViews.first(where: { $0.index == index }),
                  let rep = tile.bitmapImageRepForCachingDisplay(in: tile.bounds) else { return }
            // Take the picture at full strength: the tile itself is already faded as the drag source.
            let fade = tile.alphaValue
            tile.alphaValue = 1
            tile.cacheDisplay(in: tile.bounds, to: rep)
            tile.alphaValue = fade
            // An opaque backing in the panel color, so the cards under the ghost do not show through it.
            let background = palette.background
            let selected = palette.accent.withAlphaComponent(HopMetrics.selectionFillAlpha)
            let radius = content.layout.cornerRadius > 14 ? 20 : CGFloat(12)
            let image = NSImage(size: tile.bounds.size)
            image.lockFocus()
            let bounds = NSRect(origin: .zero, size: tile.bounds.size)
            let shape = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
            background.setFill()
            shape.fill()
            selected.setFill()
            shape.fill()
            let snapshot = NSImage(size: tile.bounds.size)
            snapshot.addRepresentation(rep)
            snapshot.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1)
            image.unlockFocus()
            let picture = NSImageView(image: image)
            // 80% of the tile, so the tile it hovers over stays visible around it.
            picture.frame = NSRect(origin: tile.frame.origin, size: NSSize(width: tile.frame.width * 0.8, height: tile.frame.height * 0.8))
            picture.alphaValue = 1
            picture.wantsLayer = true
            picture.shadow = {
                let shadow = NSShadow()
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
                shadow.shadowBlurRadius = 14
                shadow.shadowOffset = NSSize(width: 0, height: -6)
                return shadow
            }()
            addSubview(picture)
            ghost = picture
        }
        guard let ghost else { return }
        let point = convert(windowPoint, from: nil)
        ghost.setFrameOrigin(NSPoint(x: point.x - ghost.frame.width / 2, y: point.y - ghost.frame.height / 2))
    }

    /// A drag ended: move the row to the visible row under the drop. A drop on the same row, or off the page, does
    /// nothing. The controller rebuilds the panel, so the row view that reported this drop may be gone afterwards.
    private func dragEnded(from index: Int, at windowPoint: NSPoint) {
        guard let target = dropRow(at: windowPoint), target != index else { return }
        onMove?(index, target)
    }

    override func draw(_ dirtyRect: NSRect) {
        let panel = panelRect
        drawBackground(panel)
        if content.layout.parts.showsHeader {
            drawHeader(in: panel)
        }
        if content.rows.isEmpty {
            drawMessage(in: panel)
        }
        drawFooter(in: panel)
    }

    private func drawBackground(_ panel: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 24
        shadow.shadowOffset = NSSize(width: 0, height: -8)
        shadow.set()
        palette.background.setFill()
        let radius = content.layout.cornerRadius
        NSBezierPath(roundedRect: panel, xRadius: radius, yRadius: radius).fill()
        NSGraphicsContext.restoreGraphicsState()

        let edge = NSBezierPath(
            roundedRect: panel.insetBy(dx: 0.5, dy: 0.5),
            xRadius: radius - 0.5,
            yRadius: radius - 0.5
        )
        edge.lineWidth = 1
        palette.border.setStroke()
        edge.stroke()
    }

    private func drawHeader(in panel: NSRect) {
        let band = NSRect(
            x: panel.minX + HopMetrics.padding,
            y: panel.minY + HopMetrics.padding,
            width: panel.width - HopMetrics.padding * 2,
            height: HopMetrics.barHeight
        )
        drawText(
            "HOP",
            attributes: [.font: HopFonts.header, .foregroundColor: palette.accent, .kern: 2.2],
            in: band,
            alignment: .left
        )
        let rightText: String
        let count = content.rows.count
        let windows = count == 1 ? "1 window" : "\(count) windows"
        if content.showsScreenNumbers {
            rightText = "All screens · \(windows)"
        } else {
            let screenName = content.screenName ?? "This screen"
            rightText = "\(screenName) · \(windows)"
        }
        drawText(
            rightText,
            attributes: [.font: HopFonts.caption, .foregroundColor: palette.secondary],
            in: band,
            alignment: .right
        )
    }

    private func drawMessage(in panel: NSRect) {
        let area = NSRect(
            x: panel.minX + HopMetrics.padding,
            y: listTop,
            width: panel.width - HopMetrics.padding * 2,
            height: HopMetrics.messageHeight
        )
        drawText(
            content.message ?? "No windows on this screen",
            attributes: [.font: HopFonts.message, .foregroundColor: palette.text],
            in: area,
            alignment: .center
        )
    }

    private func drawFooter(in panel: NSRect) {
        // Nothing to say: no footer row (PanelLayout.height leaves it out too).
        guard let text = content.footerText else { return }
        let band = NSRect(
            x: panel.minX + HopMetrics.padding,
            y: panel.maxY - HopMetrics.padding - HopMetrics.barHeight,
            width: panel.width - HopMetrics.padding * 2,
            height: HopMetrics.barHeight
        )
        drawText(text, attributes: [.font: HopFonts.caption, .foregroundColor: palette.secondary], in: band, alignment: .left)
    }

    private func drawText(
        _ text: String,
        attributes: [NSAttributedString.Key: Any],
        in rect: NSRect,
        alignment: NSTextAlignment
    ) {
        let string = NSAttributedString(string: text, attributes: attributes)
        let size = string.size()
        let x: CGFloat
        switch alignment {
        case .center: x = rect.midX - size.width / 2
        case .right: x = rect.maxX - size.width
        default: x = rect.minX
        }
        string.draw(at: NSPoint(x: x, y: rect.midY - size.height / 2))
    }

    private static func titleWidth(_ title: String) -> CGFloat {
        (title as NSString).size(withAttributes: [.font: HopFonts.title]).width
    }
}

/// One window in the panel, as a list row or a card. It holds what both share: the window index, the palette, the
/// selected state and the mouse (click, or press and drag in the custom order).
class HopTileView: NSView {
    let index: Int
    var onClick: ((Int) -> Void)?
    /// Custom order: the tile can be dragged. Set by HopPanelView from HopPanelContent.allowsReorder.
    var allowsReorder = false
    /// Custom order: a drag ended here. Gets the tile's index and the release point in window coordinates.
    var onDrop: ((Int, NSPoint) -> Void)?
    /// Custom order: where the press started (window coordinates), or nil when no press is in progress.
    private var pressPoint: NSPoint?
    private var isDragging = false
    /// Movement in points that turns a press into a drag.
    private static let dragThreshold: CGFloat = 6
    /// Custom order: called while a drag runs with the tile's index and the pointer (window coordinates), and with
    /// nil when the drag ends. The panel uses it to mark the tile the drop would land on.
    var onDragUpdate: ((Int, NSPoint?) -> Void)?
    /// True while this tile is the one being dragged: it is drawn faded.
    private(set) var isDragSource = false {
        didSet { alphaValue = isDragSource ? 0.3 : 1 }
    }
    /// True while a drag hovers over this tile: it is drawn with a dashed accent outline.
    var isDropTarget = false {
        didSet {
            guard oldValue != isDropTarget else { return }
            needsDisplay = true
        }
    }
    var palette = HopPalette.dark {
        didSet {
            paletteChanged()
            needsDisplay = true
        }
    }
    var isSelected = false {
        didSet {
            guard oldValue != isSelected else { return }
            needsDisplay = true
            setAccessibilitySelected(isSelected)
        }
    }

    init(index: Int) {
        self.index = index
        super.init(frame: .zero)
    }

    /// Tiles are built in code only; storyboards and nib archives are not used.
    required init?(coder: NSCoder) {
        return nil
    }

    /// A subclass updates the parts that hold their own palette (the position glyph).
    func paletteChanged() {}

    override var isFlipped: Bool { true }

    override func mouseDown(with event: NSEvent) {
        // Outside the custom order a press commits at once, as it always has.
        guard allowsReorder else {
            onClick?(index)
            return
        }
        pressPoint = event.locationInWindow
        isDragging = false
    }

    /// Custom order only. Once the pointer is more than `dragThreshold` points from the press, the press is a drag.
    override func mouseDragged(with event: NSEvent) {
        guard allowsReorder, let start = pressPoint else { return }
        let dx = event.locationInWindow.x - start.x
        let dy = event.locationInWindow.y - start.y
        if (dx * dx + dy * dy).squareRoot() > Self.dragThreshold {
            isDragging = true
            isDragSource = true
        }
        if isDragging {
            onDragUpdate?(index, event.locationInWindow)
        }
    }

    /// Custom order only. A press without a drag commits the tile. A drag ends in onDrop (a move, or nothing).
    override func mouseUp(with event: NSEvent) {
        guard allowsReorder, pressPoint != nil else { return }
        pressPoint = nil
        if isDragging {
            isDragging = false
            isDragSource = false
            onDragUpdate?(index, nil)
            onDrop?(index, event.locationInWindow)
        } else {
            onClick?(index)
        }
    }

    /// A strong accent fill and a solid 3 pt outline when a drag hovers over this tile. Subclasses call it last in draw.
    func drawDropHighlight(radius: CGFloat) {
        guard isDropTarget else { return }
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: radius, yRadius: radius)
        palette.accent.withAlphaComponent(0.3).setFill()
        shape.fill()
        shape.lineWidth = 3
        palette.accent.setStroke()
        shape.stroke()
    }

    func drawCentered(_ text: String, font: NSFont, color: NSColor, in rect: NSRect) {
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let size = string.size()
        string.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
    }

    func drawTruncated(_ text: String, font: NSFont, color: NSColor, in rect: NSRect) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let string = NSAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        )
        string.draw(in: rect)
    }
}

/// One row: hint keycap, app icon, title over app name, and the position glyph. Clicking it reports its index.
final class HopRowView: HopTileView {
    /// The hint letter in the keycap. Nil when Hint letters are off or the row has no letter.
    private let hint: Character?
    private let data: HopRow
    private let parts: PanelLayout
    private let hintStyle: LookPreset.HintStyle
    private let rowStyle: LookPreset.RowStyle
    private let glyph: WindowGlyphView?

    init(
        index: Int,
        hint: Character?,
        data: HopRow,
        layout: HopLayout
    ) {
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

    /// Rows are built in code only; storyboards and nib archives are not used.
    required init?(coder: NSCoder) {
        return nil
    }

    override func paletteChanged() {
        glyph?.palette = palette
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        glyph?.frame = NSRect(
            x: newSize.width - 12 - HopMetrics.glyphSize.width,
            y: (newSize.height - HopMetrics.glyphSize.height) / 2,
            width: HopMetrics.glyphSize.width,
            height: HopMetrics.glyphSize.height
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        let height = bounds.height
        if isSelected {
            switch rowStyle {
            case .bar:
                palette.accent.withAlphaComponent(HopMetrics.selectionFillAlpha).setFill()
                NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
                palette.accent.setFill()
                NSRect(x: 0, y: 0, width: HopMetrics.selectionBarWidth, height: height).fill()
            case .pill:
                palette.accent.withAlphaComponent(HopMetrics.pillFillAlpha).setFill()
                NSBezierPath(roundedRect: bounds, xRadius: height / 2, yRadius: height / 2).fill()
            }
        }

        if parts.showsHintLetters {
            drawKeycap(height: height)
        }

        if parts.showsAppIcon {
            data.icon.draw(
                in: NSRect(
                    x: parts.iconX,
                    y: (height - HopMetrics.iconSize) / 2,
                    width: HopMetrics.iconSize,
                    height: HopMetrics.iconSize
                ),
                from: .zero,
                operation: .sourceOver,
                fraction: 1,
                respectFlipped: true,
                hints: nil
            )
        }

        if let screenNumber = data.screenNumber {
            drawScreenChip(screenNumber, height: height)
        }

        let textX = parts.titleX
        // The glyph and its gap take 54 pt on the right; without the glyph the title may use that room. The screen
        // chip (when shown) takes its own room, left of the glyph.
        let chipReserve = data.screenNumber == nil ? 0 : HopMetrics.screenChipReserve
        let textWidth = bounds.width - parts.rightReserve - chipReserve - textX
        let titleHeight = HopFonts.lineHeight(HopFonts.title)
        if parts.showsAppName {
            let appHeight = HopFonts.lineHeight(HopFonts.appName)
            let top = (height - (titleHeight + 1 + appHeight)) / 2
            drawTruncated(
                data.title,
                font: HopFonts.title,
                color: palette.text,
                in: NSRect(x: textX, y: top, width: textWidth, height: titleHeight)
            )
            drawTruncated(
                data.appName,
                font: HopFonts.appName,
                color: palette.secondary,
                in: NSRect(x: textX, y: top + titleHeight + 1, width: textWidth, height: appHeight)
            )
        } else {
            drawTruncated(
                data.title,
                font: HopFonts.title,
                color: palette.text,
                in: NSRect(x: textX, y: (height - titleHeight) / 2, width: textWidth, height: titleHeight)
            )
        }
        drawDropHighlight(radius: rowStyle == .pill ? height / 2 : 8)
    }

    /// The keycap at the left edge: a rounded outline (keycap style) or the letter alone (plain style). Filled with the
    /// accent when the row is selected (keycap style).
    private func drawKeycap(height: CGFloat) {
        let keycap = NSRect(
            x: PanelLayout.leftInset,
            y: (height - HopMetrics.keycapSize) / 2,
            width: HopMetrics.keycapSize,
            height: HopMetrics.keycapSize
        )
        let keycapPath = NSBezierPath(roundedRect: keycap, xRadius: 6, yRadius: 6)
        let letterColor: NSColor
        switch hintStyle {
        case .keycap:
            if isSelected {
                palette.accent.setFill()
                keycapPath.fill()
                letterColor = palette.keycapText
            } else {
                palette.border.setStroke()
                keycapPath.lineWidth = 1
                keycapPath.stroke()
                letterColor = palette.secondary
            }
        case .plain:
            // No box: the letter alone, in the accent when selected.
            letterColor = isSelected ? palette.accent : palette.secondary
        }
        if let hint {
            drawCentered(String(hint), font: HopFonts.keycap, color: letterColor, in: keycap)
        }
    }

    /// The screen-number chip, left of the glyph (at the right edge when the glyph is hidden).
    private func drawScreenChip(_ number: Int, height: CGFloat) {
        let right = bounds.width - (glyph == nil ? 12 : 48)
        let chip = NSRect(
            x: right - HopMetrics.screenChipWidth,
            y: (height - HopMetrics.screenChipHeight) / 2,
            width: HopMetrics.screenChipWidth,
            height: HopMetrics.screenChipHeight
        )
        let outline = NSBezierPath(roundedRect: chip.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        outline.lineWidth = 1
        palette.secondary.withAlphaComponent(0.6).setStroke()
        outline.stroke()
        drawCentered("\(number)", font: HopFonts.screenNumber, color: palette.secondary, in: chip)
    }
}

/// The position glyph: the screen as a rounded outline, with the window's rect filled inside it. It is
/// not flipped, so it uses the Cocoa coordinates that WindowGlyph expects.
final class WindowGlyphView: NSView {
    var palette = HopPalette.dark {
        didSet { needsDisplay = true }
    }
    private let windowFrame: CGRect
    private let screenFrame: CGRect

    init(windowFrame: CGRect, screenFrame: CGRect) {
        self.windowFrame = windowFrame
        self.screenFrame = screenFrame
        super.init(frame: .zero)
    }

    /// Built in code only; storyboards and nib archives are not used.
    required init?(coder: NSCoder) {
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        let outline = WindowGlyph.outline(screenSize: screenFrame.size, in: bounds)
        let frame = NSBezierPath(
            roundedRect: outline.insetBy(dx: 0.5, dy: 0.5),
            xRadius: 3,
            yRadius: 3
        )
        frame.lineWidth = 1
        palette.secondary.setStroke()
        frame.stroke()

        if let rect = WindowGlyph.windowRect(windowFrame: windowFrame, screenFrame: screenFrame, in: outline) {
            palette.accent.withAlphaComponent(HopMetrics.accentFillAlpha).setFill()
            NSBezierPath(rect: rect).fill()
        }
    }
}

private extension NSColor {
    /// An sRGB color from a 0xRRGGBB value.
    convenience init(hopHex hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
