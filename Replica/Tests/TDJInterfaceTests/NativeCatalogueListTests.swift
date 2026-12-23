#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TDJInterface

@MainActor @Test func nativeCatalogueReusesFixedRowsAndRestoresPosition() async throws {
    var evaluated = Set<Int>()
    var visibleRows = [Int]()
    let initialProjection = UUID()
    let reset = UUID()

    func list(phase: Int, token: UUID, restore: Int?, projection: UUID = initialProjection) -> NativeCatalogueList<Int, AnyView> {
        NativeCatalogueList(count: 5_996, rowHeight: 58, projection: projection, revision: phase,
            reset: token, restoredRow: restore, revealRow: nil, onTop: { visibleRows.append($0) },
            row: { index in
                evaluated.insert(index)
                return AnyView(Text("Song \(index), phase \(phase)").frame(maxWidth: .infinity, maxHeight: .infinity))
            })
    }

    let first = list(phase: 1, token: reset, restore: nil)
    let coordinator = first.makeCoordinator()
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 520, height: 464))
    scroll.hasVerticalScroller = true
    let table = NSTableView(frame: scroll.bounds)
    table.headerView = nil
    table.style = .plain
    table.rowSizeStyle = .custom
    table.rowHeight = 58
    table.intercellSpacing = .zero
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Catalogue"))
    column.width = 520
    table.addTableColumn(column)
    scroll.documentView = table
    coordinator.attach(table, scroll: scroll)
    coordinator.update(first)
    scroll.layoutSubtreeIfNeeded()
    table.layoutSubtreeIfNeeded()

    #expect(table.numberOfRows == 5_996)
    #expect(abs(table.bounds.height - 5_996 * 58) < 2)
    for row in 0..<8 { _ = table.view(atColumn: 0, row: row, makeIfNecessary: true) }
    #expect(evaluated.count < 100)

    let farRow = 5_000
    scroll.contentView.scroll(to: NSPoint(x: 0, y: CGFloat(farRow) * 58))
    scroll.reflectScrolledClipView(scroll.contentView)
    table.layoutSubtreeIfNeeded()
    for row in farRow..<(farRow + 8) { _ = table.view(atColumn: 0, row: row, makeIfNecessary: true) }
    #expect(evaluated.contains(farRow))
    #expect(evaluated.count < 100)
    try await Task.sleep(for: .milliseconds(50))
    #expect(visibleRows.last == farRow)

    let previousOffset = scroll.contentView.bounds.minY
    coordinator.update(list(phase: 2, token: reset, restore: nil))
    #expect(abs(scroll.contentView.bounds.minY - previousOffset) < 1)

    let restoredRow = 456
    let nextReset = UUID()
    coordinator.update(list(phase: 2, token: nextReset, restore: restoredRow))
    #expect(abs(scroll.contentView.bounds.minY - CGFloat(restoredRow) * 58) < 1)

    // A refreshed playlist may move the same occurrence to a new row.
    let movedOccurrence = 481
    coordinator.update(list(phase: 2, token: nextReset, restore: movedOccurrence, projection: UUID()))
    #expect(abs(scroll.contentView.bounds.minY - CGFloat(movedOccurrence) * 58) < 1)
}
#endif
