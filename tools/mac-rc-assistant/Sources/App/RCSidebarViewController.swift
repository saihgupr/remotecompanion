import AppKit
import Foundation

final class RCSidebarViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate, NSMenuDelegate {
    var onNewChat: (() -> Void)?
    var onSelectConversation: ((String) -> Void)?
    var onDeleteConversation: ((String) -> Void)?
    var onCopyTranscript: (() -> Void)?
    var onFilterChanged: ((String) -> Void)?
    var onOpenSettings: (() -> Void)?

    private var rows: [RCConversation] = []
    private var activeID: String = ""
    private var isBusy: Bool = false
    private var suppressingSelectionCallback = false

    private let newChatButton = RCHoverIconButton(
        symbolName: "square.and.pencil",
        pointSize: 13.5,
        weight: .medium,
        tooltip: "New Chat (⌘N)",
        accessibilityLabel: "New Chat"
    )
    private let filterField = NSTextField()
    private let filterClearButton = RCHoverIconButton(
        symbolName: "xmark.circle.fill",
        pointSize: 11.5,
        weight: .regular,
        tooltip: "Clear filter",
        accessibilityLabel: "Clear filter",
        idleTint: RCTheme.subtle,
        hoverTint: RCTheme.text,
        hoverBackground: .clear
    )
    private let countLabel = NSTextField(labelWithString: "0 chats")
    private let tableView = NSTableView()
    private let emptyLabel = NSTextField(labelWithString: "No chats yet")
    private let statusDot = RCSurfaceView()
    private let subtitleLabel = NSTextField(labelWithString: "iPhone · rc")
    private let gearButton = RCHoverIconButton(
        symbolName: "gearshape",
        pointSize: 13.5,
        weight: .medium,
        tooltip: "Settings (⌘,)",
        accessibilityLabel: "Settings"
    )
    private let tableMenu = NSMenu()
    private var contextMenuConversationID: String?

    override func loadView() {
        let root = RCSurfaceView()
        root.allowsWindowDrag = true
        root.wantsLayer = true
        // On macOS 26+, NSSplitViewItem(sidebarWithViewController:) provides native floating Liquid Glass.
        if #unavailable(macOS 26.0) {
            let vfx = NSVisualEffectView()
            vfx.blendingMode = .behindWindow
            vfx.material = .sidebar
            vfx.state = .followsWindowActiveState
            vfx.appearance = NSAppearance(named: .darkAqua)
            vfx.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(vfx)
            NSLayoutConstraint.activate([
                vfx.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                vfx.trailingAnchor.constraint(equalTo: root.trailingAnchor),
                vfx.topAnchor.constraint(equalTo: root.topAnchor),
                vfx.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            ])
            root.fillColor = RCTheme.sidebar.withAlphaComponent(0.65)
        } else {
            root.fillColor = .clear
        }
        view = root
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupLayout()
        setupContextMenu()
    }

    private func setupLayout() {
        // Top header strip clearing traffic lights
        let topBar = RCSurfaceView()
        topBar.allowsWindowDrag = true
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)

        newChatButton.target = self
        newChatButton.action = #selector(handleNewChat)
        newChatButton.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(newChatButton)

        // Brand row
        let brandRow = NSView()
        brandRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(brandRow)

        let iconView = NSImageView()
        iconView.image = RCTheme.loadBrandMark()
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let brandLabel = NSTextField(labelWithString: "RC Assistant")
        brandLabel.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        brandLabel.textColor = RCTheme.text
        brandLabel.translatesAutoresizingMaskIntoConstraints = false

        brandRow.addSubview(iconView)
        brandRow.addSubview(brandLabel)

        // Capsule Filter pill
        let filterWrap = RCSurfaceView()
        filterWrap.fillColor = RCTheme.card
        filterWrap.strokeColor = RCTheme.hairline
        filterWrap.strokeWidth = 1
        filterWrap.cornerRadius = 10
        filterWrap.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(filterWrap)

        let searchIcon = NSImageView()
        searchIcon.image = RCTheme.symbolImage("magnifyingglass", size: 11.5, weight: .medium)
        searchIcon.contentTintColor = RCTheme.subtle
        searchIcon.translatesAutoresizingMaskIntoConstraints = false

        filterField.isBordered = false
        filterField.drawsBackground = false
        filterField.focusRingType = .none
        filterField.font = NSFont.systemFont(ofSize: 12)
        filterField.textColor = RCTheme.text
        filterField.placeholderAttributedString = NSAttributedString(
            string: "Filter…",
            attributes: [
                .foregroundColor: RCTheme.subtle,
                .font: NSFont.systemFont(ofSize: 12),
            ]
        )
        filterField.delegate = self
        filterField.cell?.usesSingleLineMode = true
        filterField.cell?.wraps = false
        filterField.cell?.isScrollable = true
        filterField.translatesAutoresizingMaskIntoConstraints = false

        filterClearButton.alphaValue = 0
        filterClearButton.isEnabled = false
        filterClearButton.target = self
        filterClearButton.action = #selector(handleClearFilter)
        filterClearButton.translatesAutoresizingMaskIntoConstraints = false

        filterWrap.addSubview(searchIcon)
        filterWrap.addSubview(filterField)
        filterWrap.addSubview(filterClearButton)

        // RECENT header
        let sectionHeader = NSView()
        sectionHeader.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sectionHeader)

        let recentLabel = NSTextField(labelWithString: "")
        let recentAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: RCTheme.subtle,
            .kern: 0.7,
        ]
        recentLabel.attributedStringValue = NSAttributedString(string: "RECENT", attributes: recentAttrs)
        recentLabel.translatesAutoresizingMaskIntoConstraints = false

        countLabel.font = RCTheme.tabularSystemFont(size: 10.5)
        countLabel.textColor = RCTheme.subtle
        countLabel.translatesAutoresizingMaskIntoConstraints = false

        sectionHeader.addSubview(recentLabel)
        sectionHeader.addSubview(countLabel)

        // Scrollable conversations table
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("session"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.backgroundColor = .clear
        tableView.rowHeight = 36
        tableView.intercellSpacing = NSSize(width: 0, height: 2)
        tableView.selectionHighlightStyle = .regular
        tableView.focusRingType = .none
        tableView.allowsEmptySelection = true
        tableView.allowsMultipleSelection = false
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.style = .sourceList
        tableView.dataSource = self
        tableView.delegate = self
        tableView.menu = tableMenu
        scrollView.documentView = tableView

        emptyLabel.font = NSFont.systemFont(ofSize: 12)
        emptyLabel.textColor = RCTheme.subtle
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        // Bottom hairline + status/settings footer
        let divider = RCSurfaceView()
        divider.fillColor = RCTheme.hairline
        divider.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(divider)

        let footer = NSView()
        footer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(footer)

        statusDot.cornerRadius = 3
        statusDot.fillColor = RCTheme.signal
        statusDot.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        subtitleLabel.textColor = RCTheme.faint
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        gearButton.target = self
        gearButton.action = #selector(handleOpenSettings)
        gearButton.translatesAutoresizingMaskIntoConstraints = false

        footer.addSubview(statusDot)
        footer.addSubview(subtitleLabel)
        footer.addSubview(gearButton)

        NSLayoutConstraint.activate([
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.topAnchor.constraint(equalTo: view.topAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 42),

            newChatButton.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -10),
            newChatButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor, constant: 2),
            newChatButton.widthAnchor.constraint(equalToConstant: 28),
            newChatButton.heightAnchor.constraint(equalToConstant: 28),

            brandRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            brandRow.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            brandRow.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 2),
            brandRow.heightAnchor.constraint(equalToConstant: 36),

            iconView.leadingAnchor.constraint(equalTo: brandRow.leadingAnchor),
            iconView.centerYAnchor.constraint(equalTo: brandRow.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),

            brandLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 9),
            brandLabel.trailingAnchor.constraint(lessThanOrEqualTo: brandRow.trailingAnchor),
            brandLabel.centerYAnchor.constraint(equalTo: brandRow.centerYAnchor),

            filterWrap.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            filterWrap.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            filterWrap.topAnchor.constraint(equalTo: brandRow.bottomAnchor, constant: 8),
            filterWrap.heightAnchor.constraint(equalToConstant: 30),

            searchIcon.leadingAnchor.constraint(equalTo: filterWrap.leadingAnchor, constant: 9),
            searchIcon.centerYAnchor.constraint(equalTo: filterWrap.centerYAnchor),
            searchIcon.widthAnchor.constraint(equalToConstant: 13),
            searchIcon.heightAnchor.constraint(equalToConstant: 13),

            filterField.leadingAnchor.constraint(equalTo: searchIcon.trailingAnchor, constant: 6),
            filterField.trailingAnchor.constraint(equalTo: filterClearButton.leadingAnchor, constant: -4),
            filterField.centerYAnchor.constraint(equalTo: filterWrap.centerYAnchor),

            filterClearButton.trailingAnchor.constraint(equalTo: filterWrap.trailingAnchor, constant: -5),
            filterClearButton.centerYAnchor.constraint(equalTo: filterWrap.centerYAnchor),
            filterClearButton.widthAnchor.constraint(equalToConstant: 18),
            filterClearButton.heightAnchor.constraint(equalToConstant: 18),

            sectionHeader.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            sectionHeader.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            sectionHeader.topAnchor.constraint(equalTo: filterWrap.bottomAnchor, constant: 14),
            sectionHeader.heightAnchor.constraint(equalToConstant: 16),

            recentLabel.leadingAnchor.constraint(equalTo: sectionHeader.leadingAnchor),
            recentLabel.centerYAnchor.constraint(equalTo: sectionHeader.centerYAnchor),

            countLabel.trailingAnchor.constraint(equalTo: sectionHeader.trailingAnchor),
            countLabel.centerYAnchor.constraint(equalTo: sectionHeader.centerYAnchor),

            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6),
            scrollView.topAnchor.constraint(equalTo: sectionHeader.bottomAnchor, constant: 4),
            scrollView.bottomAnchor.constraint(equalTo: divider.topAnchor, constant: -4),

            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 34),

            divider.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            divider.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            divider.heightAnchor.constraint(equalToConstant: 1),
            divider.bottomAnchor.constraint(equalTo: footer.topAnchor),

            footer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 42),

            statusDot.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 14),
            statusDot.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            statusDot.widthAnchor.constraint(equalToConstant: 6),
            statusDot.heightAnchor.constraint(equalToConstant: 6),

            subtitleLabel.leadingAnchor.constraint(equalTo: statusDot.trailingAnchor, constant: 7),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: gearButton.leadingAnchor, constant: -6),
            subtitleLabel.centerYAnchor.constraint(equalTo: footer.centerYAnchor),

            gearButton.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -10),
            gearButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            gearButton.widthAnchor.constraint(equalToConstant: 28),
            gearButton.heightAnchor.constraint(equalToConstant: 28),
        ])
    }

    private func setupContextMenu() {
        tableMenu.delegate = self
        tableMenu.appearance = NSAppearance(named: .darkAqua)
    }

    func update(state: RCState, filteredRows: [RCConversation], isBusy: Bool) {
        self.rows = filteredRows
        self.activeID = state.active
        self.isBusy = isBusy

        newChatButton.isEnabled = !isBusy

        let needle = state.filter.trimmingCharacters(in: .whitespacesAndNewlines)
        if filterField.stringValue != state.filter {
            filterField.stringValue = state.filter
        }
        updateClearButtonVisibility(visible: !needle.isEmpty)

        countLabel.stringValue = needle.isEmpty
            ? RCFormatting.plural(state.conversations.count, "chat")
            : RCFormatting.plural(filteredRows.count, "match")

        subtitleLabel.stringValue = RCDeviceRunner.sidebarSubtitle(for: state.rcBin)
        statusDot.fillColor = (!isBusy && state.transportError) ? RCTheme.signalOff : RCTheme.signal

        emptyLabel.isHidden = !filteredRows.isEmpty
        emptyLabel.stringValue = needle.isEmpty ? "No chats yet" : "No matching chats"

        suppressingSelectionCallback = true
        tableView.reloadData()
        if let selectedIndex = filteredRows.firstIndex(where: { $0.id == state.active }) {
            tableView.selectRowIndexes(IndexSet(integer: selectedIndex), byExtendingSelection: false)
        } else {
            tableView.deselectAll(nil)
        }
        suppressingSelectionCallback = false
    }

    private func updateClearButtonVisibility(visible: Bool) {
        filterClearButton.isEnabled = visible
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            filterClearButton.animator().alphaValue = visible ? 1.0 : 0.0
        }
    }

    func focusFilterField() {
        view.window?.makeFirstResponder(filterField)
    }

    // MARK: - Actions

    @objc private func handleNewChat() {
        onNewChat?()
    }

    @objc private func handleOpenSettings() {
        onOpenSettings?()
    }

    @objc private func handleClearFilter() {
        filterField.stringValue = ""
        updateClearButtonVisibility(visible: false)
        onFilterChanged?("")
    }

    @objc private func handleDeleteContextRow() {
        guard let cid = contextMenuConversationID else { return }
        onDeleteConversation?(cid)
    }

    @objc private func handleCopyContextRow() {
        onCopyTranscript?()
    }

    // MARK: - NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        guard (obj.object as? NSTextField) === filterField else { return }
        let query = filterField.stringValue
        updateClearButtonVisibility(visible: !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        onFilterChanged?(query)
    }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === tableMenu else { return }
        menu.removeAllItems()
        let clicked = tableView.clickedRow
        guard clicked >= 0 && clicked < rows.count else {
            contextMenuConversationID = nil
            return
        }
        let conv = rows[clicked]
        contextMenuConversationID = conv.id

        let deleteItem = NSMenuItem(title: "Delete chat", action: #selector(handleDeleteContextRow), keyEquivalent: "")
        deleteItem.target = self
        deleteItem.isEnabled = !isBusy
        deleteItem.image = RCTheme.symbolImage("trash", size: 12.5)
        menu.addItem(deleteItem)

        if conv.id == activeID {
            menu.addItem(.separator())
            let copyItem = NSMenuItem(title: "Copy Transcript", action: #selector(handleCopyContextRow), keyEquivalent: "")
            copyItem.target = self
            copyItem.image = RCTheme.symbolImage("doc.on.doc", size: 12.5)
            menu.addItem(copyItem)
        }
    }

    // MARK: - NSTableViewDataSource / Delegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        RCSessionRowView()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let conv = rows[row]
        let isActive = conv.id == activeID
        let identifier = NSUserInterfaceItemIdentifier("RCSessionCellView")
        let cell = (tableView.makeView(withIdentifier: identifier, owner: self) as? RCSessionCellView) ?? {
            let v = RCSessionCellView()
            v.identifier = identifier
            return v
        }()
        cell.configure(title: conv.title, age: RCFormatting.formatAge(conv.updated), isActive: isActive)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !suppressingSelectionCallback else { return }
        let row = tableView.selectedRow
        guard row >= 0 && row < rows.count else { return }
        let selected = rows[row]
        if isBusy {
            suppressingSelectionCallback = true
            if let activeIndex = rows.firstIndex(where: { $0.id == activeID }) {
                tableView.selectRowIndexes(IndexSet(integer: activeIndex), byExtendingSelection: false)
            } else {
                tableView.deselectAll(nil)
            }
            suppressingSelectionCallback = false
        }
        onSelectConversation?(selected.id)
    }
}

private final class RCSessionRowView: NSTableRowView {
    private var trackingArea: NSTrackingArea?
    private var hovered = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        needsDisplay = true
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        let rect = bounds.insetBy(dx: 4, dy: 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        RCTheme.pill.setFill()
        path.fill()
    }

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
        guard hovered && !isSelected else { return }
        let rect = bounds.insetBy(dx: 4, dy: 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        NSColor.white.withAlphaComponent(0.045).setFill()
        path.fill()
    }
}

private final class RCSessionCellView: NSTableCellView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let ageLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.cell?.truncatesLastVisibleLine = true
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        ageLabel.alignment = .right
        ageLabel.setContentHuggingPriority(.required, for: .horizontal)
        ageLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        ageLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(titleLabel)
        addSubview(ageLabel)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: ageLabel.leadingAnchor, constant: -8),

            ageLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            ageLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    func configure(title: String, age: String, isActive: Bool) {
        titleLabel.stringValue = title
        titleLabel.font = NSFont.systemFont(ofSize: 12.5, weight: isActive ? .medium : .regular)
        titleLabel.textColor = isActive ? RCTheme.text : RCTheme.muted

        ageLabel.stringValue = age
        ageLabel.font = RCTheme.tabularSystemFont(size: 10.5)
        ageLabel.textColor = isActive ? RCTheme.muted : RCTheme.subtle
    }
}
