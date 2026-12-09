import SwiftUI

struct AppSelectionList: NSViewRepresentable {
    let rules: [WindowRule]
    @Binding var selection: Set<String>
    let language: AppLanguage
    let selectionColor: NSColor

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let table = AppSelectionTable()
        table.style = .plain
        table.headerView = nil
        table.backgroundColor = .clear
        table.allowsMultipleSelection = true
        table.allowsEmptySelection = true
        table.allowsTypeSelect = true
        table.rowHeight = 29
        table.intercellSpacing = NSSize(width: 0, height: 3)
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.setAccessibilityLabel(language.text("Configured Apps"))
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("App"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.delegate = context.coordinator
        table.dataSource = context.coordinator

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = table
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let table = scroll.documentView as? NSTableView else { return }
        let coordinator = context.coordinator
        let old = coordinator.view
        coordinator.view = self
        coordinator.updating = true
        defer { coordinator.updating = false }
        if old.language != language || old.selectionColor != selectionColor ||
            !old.rules.elementsEqual(rules, by: { $0.id == $1.id && $0.name == $1.name }) {
            table.setAccessibilityLabel(language.text("Configured Apps"))
            table.reloadData()
        }
        let rows = IndexSet(rules.indices.filter { selection.contains(rules[$0].id) })
        if table.selectedRowIndexes != rows { table.selectRowIndexes(rows, byExtendingSelection: false) }
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var view: AppSelectionList
        var updating = false

        init(_ view: AppSelectionList) { self.view = view }

        func numberOfRows(in tableView: NSTableView) -> Int { view.rules.count }

        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            AppSelectionRow(color: view.selectionColor)
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            let label = NSTextField(labelWithString: view.rules[row].name)
            label.font = SettingsTypeface.nsFont(view.language, size: 13)
            label.textColor = .labelColor
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            let cell = NSTableCellView()
            cell.addSubview(label)
            cell.textField = label
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 16),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -15),
                label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
            return cell
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !updating, let table = notification.object as? NSTableView else { return }
            view.selection = Set(table.selectedRowIndexes.compactMap { row in
                view.rules.indices.contains(row) ? view.rules[row].id : nil
            })
        }
    }
}

private final class AppSelectionTable: NSTableView {
    private var selectionAnchor: Int?

    override func mouseDown(with event: NSEvent) {
        let row = row(at: convert(event.locationInWindow, from: nil))
        guard row >= 0 else {
            super.mouseDown(with: event)
            return
        }
        window?.makeFirstResponder(self)
        let extending = event.modifierFlags.contains(.command)
        if event.modifierFlags.contains(.shift) {
            let anchor = selectionAnchor.flatMap { selectedRowIndexes.contains($0) ? $0 : nil }
                ?? selectedRowIndexes.first ?? row
            selectRowIndexes(IndexSet(integersIn: min(anchor, row)...max(anchor, row)),
                             byExtendingSelection: extending)
            selectionAnchor = anchor
        } else if extending && selectedRowIndexes.contains(row) {
            deselectRow(row)
            selectionAnchor = selectedRowIndexes.last
        } else {
            selectRowIndexes(IndexSet(integer: row), byExtendingSelection: extending)
            selectionAnchor = row
        }
    }
}

private final class AppSelectionRow: NSTableRowView {
    private let color: NSColor

    init(color: NSColor) {
        self.color = color
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }

    override func drawSelection(in dirtyRect: NSRect) {
        color.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 10, dy: 1), xRadius: 6, yRadius: 6).fill()
    }
}
