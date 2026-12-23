import SwiftUI

/// Experimental fixed-size native list. The platform owns viewport layout and cell reuse;
/// the existing row content remains the visual and accessibility reference.
@MainActor struct NativeCatalogueList<Revision: Equatable, Row: View> {
    let count: Int
    let rowHeight: CGFloat
    let projection: UUID
    let revision: Revision
    let reset: UUID
    let restoredRow: Int?
    let revealRow: Int?
    let onTop: (Int) -> Void
    let row: (Int) -> Row

    static var enabled: Bool {
        if ProcessInfo.processInfo.environment["TDJ_NATIVE_CATALOGUE"] == "1" { return true }
        #if os(iOS)
            return Bundle.main.object(forInfoDictionaryKey: "GenErikNativeCatalogueTrial") as? Bool == true
        #else
            return false
        #endif
    }
}

#if os(macOS)
import AppKit

extension NativeCatalogueList: NSViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.hasHorizontalScroller = false
        let table = NSTableView()
        table.headerView = nil
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .none
        table.rowSizeStyle = .custom
        table.rowHeight = rowHeight
        table.intercellSpacing = .zero
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.style = .plain
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Catalogue"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.autoresizingMask = [.width]
        scroll.documentView = table
        context.coordinator.attach(table, scroll: scroll)
        return scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        context.coordinator.update(self)
    }

    @MainActor final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        private var input: NativeCatalogueList
        private weak var table: NSTableView?
        private weak var scroll: NSScrollView?
        private var appliedProjection: UUID?
        private var appliedRevision: Revision?
        private var appliedReset: UUID?
        private var appliedReveal: Int?
        private var requestedTop: Int?
        private var suppressScroll = false

        init(_ input: NativeCatalogueList) { self.input = input }

        func attach(_ table: NSTableView, scroll: NSScrollView) {
            self.table = table
            self.scroll = scroll
            table.dataSource = self
            table.delegate = self
            scroll.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(boundsChanged), name: NSView.boundsDidChangeNotification,
                object: scroll.contentView)
        }

        @objc private func boundsChanged() {
            guard !suppressScroll, let scroll, input.count > 0 else { return }
            let top = min(input.count - 1, max(0, Int(scroll.contentView.bounds.minY / input.rowHeight)))
            guard requestedTop != top else { return }
            requestedTop = top
            let reset = input.reset
            let projection = input.projection
            DispatchQueue.main.async { [weak self] in
                guard let self, self.input.reset == reset, self.input.projection == projection, self.requestedTop == top else { return }
                self.input.onTop(top)
            }
        }

        func update(_ next: NativeCatalogueList) {
            guard let table, let scroll else { return }
            let reset = appliedReset != next.reset
            let projectionChanged = appliedProjection != next.projection
            let changed = appliedRevision != next.revision
            let reveal = appliedReveal != next.revealRow
            let oldOrigin = scroll.contentView.bounds.origin
            input = next
            appliedProjection = next.projection
            appliedRevision = next.revision
            appliedReset = next.reset
            appliedReveal = next.revealRow
            suppressScroll = true
            defer { suppressScroll = false }
            if projectionChanged {
                requestedTop = nil
                table.reloadData()
                table.layoutSubtreeIfNeeded()
            } else if changed {
                let visible = table.rows(in: scroll.contentView.bounds)
                if visible.location != NSNotFound {
                    for index in visible.location..<min(next.count, NSMaxRange(visible)) {
                        if let host = table.view(atColumn: 0, row: index, makeIfNecessary: false) as? NSHostingView<Row> {
                            host.rootView = next.row(index)
                        }
                    }
                }
            }
            if reset {
                requestedTop = nil
                let index = min(max(next.restoredRow ?? 0, 0), max(next.count - 1, 0))
                scroll.contentView.scroll(to: NSPoint(x: 0, y: CGFloat(index) * next.rowHeight))
                scroll.reflectScrolledClipView(scroll.contentView)
            } else if reveal, let index = next.revealRow, (0..<next.count).contains(index) {
                table.scrollRowToVisible(index)
            } else if projectionChanged {
                let y = next.restoredRow.map { CGFloat($0) * next.rowHeight } ?? oldOrigin.y
                scroll.contentView.scroll(to: NSPoint(x: oldOrigin.x, y: y))
                scroll.reflectScrolledClipView(scroll.contentView)
            }
        }

        func numberOfRows(in tableView: NSTableView) -> Int { input.count }
        func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard (0..<input.count).contains(row) else { return nil }
            let id = NSUserInterfaceItemIdentifier("CatalogueRow")
            let content = input.row(row)
            if let host = tableView.makeView(withIdentifier: id, owner: self) as? NSHostingView<Row> {
                host.rootView = content
                return host
            }
            let host = NSHostingView(rootView: content)
            host.identifier = id
            host.sizingOptions = []
            return host
        }
    }
}
#elseif os(iOS)
import UIKit

extension NativeCatalogueList: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITableView {
        let table = UITableView(frame: .zero, style: .plain)
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.rowHeight = rowHeight
        table.estimatedRowHeight = 0
        table.sectionHeaderHeight = 0
        table.sectionFooterHeight = 0
        table.sectionHeaderTopPadding = 0
        table.keyboardDismissMode = .interactive
        table.contentInsetAdjustmentBehavior = .never
        table.register(UITableViewCell.self, forCellReuseIdentifier: "CatalogueRow")
        context.coordinator.attach(table)
        return table
    }

    func updateUIView(_ view: UITableView, context: Context) { context.coordinator.update(self) }

    @MainActor final class Coordinator: NSObject, UITableViewDataSource, UITableViewDelegate {
        private var input: NativeCatalogueList
        private weak var table: UITableView?
        private var appliedProjection: UUID?
        private var appliedRevision: Revision?
        private var appliedReset: UUID?
        private var appliedReveal: Int?
        private var requestedTop: Int?
        private var suppressScroll = false

        init(_ input: NativeCatalogueList) { self.input = input }

        func attach(_ table: UITableView) {
            self.table = table
            table.dataSource = self
            table.delegate = self
        }

        func update(_ next: NativeCatalogueList) {
            guard let table else { return }
            let reset = appliedReset != next.reset
            let projectionChanged = appliedProjection != next.projection
            let changed = appliedRevision != next.revision
            let reveal = appliedReveal != next.revealRow
            let oldOffset = table.contentOffset
            input = next
            appliedProjection = next.projection
            appliedRevision = next.revision
            appliedReset = next.reset
            appliedReveal = next.revealRow
            suppressScroll = true
            defer { suppressScroll = false }
            if projectionChanged {
                requestedTop = nil
                table.reloadData()
                table.layoutIfNeeded()
            } else if changed {
                for index in table.indexPathsForVisibleRows ?? [] where index.row < next.count {
                    if let cell = table.cellForRow(at: index) { configure(cell, row: index.row) }
                }
            }
            if reset {
                requestedTop = nil
                if next.count > 0 {
                    let index = min(max(0, next.restoredRow ?? 0), next.count - 1)
                    table.scrollToRow(at: IndexPath(row: index, section: 0), at: .top, animated: false)
                }
            } else if reveal, let index = next.revealRow, (0..<next.count).contains(index) {
                table.scrollToRow(at: IndexPath(row: index, section: 0), at: .none, animated: false)
            } else if projectionChanged {
                let upper = max(0, CGFloat(next.count) * next.rowHeight - table.bounds.height)
                let y = next.restoredRow.map { CGFloat($0) * next.rowHeight } ?? oldOffset.y
                table.setContentOffset(CGPoint(x: 0, y: min(max(y, 0), upper)), animated: false)
            }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard !suppressScroll, input.count > 0 else { return }
            let top = min(input.count - 1, max(0, Int(scrollView.contentOffset.y / input.rowHeight)))
            guard requestedTop != top else { return }
            requestedTop = top
            let reset = input.reset
            let projection = input.projection
            DispatchQueue.main.async { [weak self] in
                guard let self, self.input.reset == reset, self.input.projection == projection, self.requestedTop == top else { return }
                self.input.onTop(top)
            }
        }

        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { input.count }
        func tableView(_ tableView: UITableView, willSelectRowAt indexPath: IndexPath) -> IndexPath? { nil }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let cell = tableView.dequeueReusableCell(withIdentifier: "CatalogueRow", for: indexPath)
            configure(cell, row: indexPath.row)
            return cell
        }

        private func configure(_ cell: UITableViewCell, row: Int) {
            let content = input.row(row)
            cell.selectionStyle = .none
            cell.backgroundColor = .clear
            cell.contentConfiguration = UIHostingConfiguration { content }.margins(.all, 0)
        }
    }
}
#endif
