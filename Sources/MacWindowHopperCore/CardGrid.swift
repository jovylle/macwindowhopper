// CardGrid.swift
// The card view's geometry and navigation: how many columns a number of windows gets, which window an arrow key
// moves to, which grid rows are visible, which card a drop lands on, and how big the panel is. Pure: no AppKit.
//
// Gotchas:
// - Indexes are row indexes (the order the cards are drawn in, left to right then top to bottom), not the Tab cycle.
//   In the custom order the two differ; the app maps a row to its cycle position.
// - Columns: 1 to 4 windows use that many columns, 5 and 6 use 3, 7 and more use 4. Every row is full except
//   maybe the last.
// - Left and Right wrap through the whole list. Up from the first row goes to the last row, and Down from the last
//   row goes to the first, both in the same column. When the last row is shorter than the column, the move lands on
//   the last card instead of an empty slot.
// - At most 3 grid rows are visible. The visible rows follow the selection through ListViewport, counted in grid rows.
// - dropIndex works in the cards' own coordinate space (the caller passes the grid origin) and clamps to the visible
//   page, like ReorderDrop does for the list. It returns nil outside the page or for NaN.
// - The cards' size follows the density: regular 150 x 128, compact 150 x 108. Panel height reuses the header,
//   footer, padding and message rules of the list (PanelLayout).

import CoreGraphics
import Foundation

public enum GridDirection: Equatable, Sendable {
    case left
    case right
    case up
    case down
}

public struct CardGrid: Equatable, Sendable {
    public static let maxColumns = 4
    public static let maxVisibleRows = 3
    public static let cardWidth: CGFloat = 150
    public static let regularCardHeight: CGFloat = 128
    public static let compactCardHeight: CGFloat = 108
    public static let spacing: CGFloat = 10

    public let count: Int

    public init(count: Int) {
        self.count = max(count, 0)
    }

    /// The number of columns: 0 for no windows.
    public var columns: Int {
        switch count {
        case 0: return 0
        case 1...4: return count
        case 5, 6: return 3
        default: return Self.maxColumns
        }
    }

    /// The number of grid rows: 0 for no windows.
    public var rowCount: Int {
        guard columns > 0 else { return 0 }
        return (count + columns - 1) / columns
    }

    /// The grid row (0-based) card `index` is on.
    public func row(of index: Int) -> Int {
        guard columns > 0 else { return 0 }
        return max(index, 0) / columns
    }

    /// The column (0-based) card `index` is in.
    public func column(of index: Int) -> Int {
        guard columns > 0 else { return 0 }
        return max(index, 0) % columns
    }

    /// The card the arrow key `direction` moves to from `index`. With no windows it returns 0.
    public func neighbor(of index: Int, _ direction: GridDirection) -> Int {
        guard count > 0 else { return 0 }
        let current = min(max(index, 0), count - 1)
        switch direction {
        case .left:
            return (current - 1 + count) % count
        case .right:
            return (current + 1) % count
        case .up:
            if current >= columns { return current - columns }
            return min((rowCount - 1) * columns + column(of: current), count - 1)
        case .down:
            if row(of: current) == rowCount - 1 { return column(of: current) }
            return min(current + columns, count - 1)
        }
    }

    /// The first visible grid row, so the row of `selected` is on the page. `current` is the first visible row before.
    public func firstVisibleRow(selected: Int, current: Int) -> Int {
        ListViewport.start(count: rowCount, selected: row(of: selected), current: current, rows: Self.maxVisibleRows)
    }

    /// How many grid rows are visible from `firstRow`.
    public func visibleRowCount(from firstRow: Int) -> Int {
        max(min(Self.maxVisibleRows, rowCount - max(firstRow, 0)), 0)
    }

    /// The indexes of the cards on the page that starts at grid row `firstRow`.
    public func visibleIndexes(from firstRow: Int) -> Range<Int> {
        let start = max(firstRow, 0) * columns
        let end = min((max(firstRow, 0) + visibleRowCount(from: firstRow)) * columns, count)
        return start..<max(end, start)
    }

    /// The card height for the density.
    public static func cardHeight(for density: AppSettings.Density) -> CGFloat {
        density == .compact ? compactCardHeight : regularCardHeight
    }

    /// The width of the cards and the gaps between them, for `columns` columns.
    public static func contentWidth(columns: Int) -> CGFloat {
        guard columns > 0 else { return 0 }
        return CGFloat(columns) * cardWidth + CGFloat(columns - 1) * spacing
    }

    /// The card under a point, clamped to the visible page, or nil when the point is outside the page.
    /// - Parameters:
    ///   - pointX, pointY: the pointer in the grid's coordinate space (y grows downward).
    ///   - originX, originY: the top-left corner of the first visible card, in the same space.
    ///   - firstRow: the first visible grid row.
    ///   - cardHeight: the height of one card.
    public func dropIndex(
        pointX: CGFloat,
        pointY: CGFloat,
        originX: CGFloat,
        originY: CGFloat,
        firstRow: Int,
        cardHeight: CGFloat
    ) -> Int? {
        guard count > 0, pointX.isFinite, pointY.isFinite, originX.isFinite, originY.isFinite, cardHeight > 0 else {
            return nil
        }
        let rows = visibleRowCount(from: firstRow)
        let pitchX = Self.cardWidth + Self.spacing
        let pitchY = cardHeight + Self.spacing
        let width = Self.contentWidth(columns: columns)
        let height = CGFloat(rows) * pitchY - Self.spacing
        guard rows > 0,
              pointX >= originX, pointX < originX + width,
              pointY >= originY, pointY < originY + height else {
            return nil
        }
        let column = min(max(Int(((pointX - originX) / pitchX).rounded(.down)), 0), columns - 1)
        let row = min(max(Int(((pointY - originY) / pitchY).rounded(.down)), 0), rows - 1)
        return min((firstRow + row) * columns + column, count - 1)
    }
}

extension PanelLayout {
    /// The height of the card list for `count` windows: the visible grid rows and the gaps between them. A message
    /// area when there are none.
    public func cardListHeight(count: Int) -> CGFloat {
        let grid = CardGrid(count: count)
        guard grid.rowCount > 0 else { return Self.messageHeight }
        let visible = min(grid.rowCount, CardGrid.maxVisibleRows)
        return CGFloat(visible) * CardGrid.cardHeight(for: density) + CGFloat(visible - 1) * CardGrid.spacing
    }

    /// The panel's height in points for the card view, without the shadow margin. Same header and footer rules as
    /// `height(rowCount:hasMessage:)`.
    public func cardsHeight(count: Int, hasMessage: Bool = false) -> CGFloat {
        var total = Self.padding * 2 + cardListHeight(count: count)
        if showsHeader {
            total += Self.barHeight + Self.gap
        }
        if showsFooter(rowCount: count, hasMessage: hasMessage) {
            total += Self.gap + Self.barHeight
        }
        return total
    }

    /// The width the cards need, with the panel padding on both sides. The app raises it to the panel minimum.
    public func cardsWidth(count: Int) -> CGFloat {
        CardGrid.contentWidth(columns: CardGrid(count: count).columns) + Self.padding * 2
    }
}
