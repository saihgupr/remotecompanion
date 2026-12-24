import AppKit
import Foundation

final class RCSettingsSheetController: NSWindowController {
    var onSaveBinary: ((String) -> RCSettingsSaveOutcome)?
    var onSaveStartOnNewChat: ((Bool) -> Void)?
    var onRevealDataFolder: (() -> Void)?
    var onOpenLog: (() -> Void)?
    var onClearHistory: (() -> Bool)?

    private let rcBinField = NSTextField()
    private let startOnNewChatSwitch = NSSwitch()
    private let statusLabel = NSTextField(wrappingLabelWithString: "Use rc, rc-ipad or any wrapper that runs RemoteCompanion Assistant.")
    private let historyLabel = NSTextField(labelWithString: "")
    private let clearButton = NSButton(title: "Clear History…", target: nil, action: nil)
    private let dataPathText: String
    private let logPathText: String
    private let isBusy: Bool
    private let startOnNewChat: Bool
    private weak var hostWindow: NSWindow?

    init(
        rcBin: String,
        dataDirectory: String,
        logPath: String,
        chatCount: Int,
        messageCount: Int,
        isBusy: Bool,
        startOnNewChat: Bool
    ) {
        self.dataPathText = dataDirectory
        self.logPathText = logPath
        self.isBusy = isBusy
        self.startOnNewChat = startOnNewChat

        let sheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 510, height: 390),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        sheet.titleVisibility = .hidden
        sheet.titlebarAppearsTransparent = true
        sheet.backgroundColor = RCTheme.surfaceSolid
        sheet.isReleasedWhenClosed = false
        super.init(window: sheet)

        buildUI(rcBin: rcBin, chatCount: chatCount, messageCount: messageCount)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    func present(on parent: NSWindow) {
        guard let sheet = window else { return }
        hostWindow = parent
        parent.beginSheet(sheet)
        sheet.makeFirstResponder(rcBinField)
    }

    private func buildUI(rcBin: String, chatCount: Int, messageCount: Int) {
        guard let contentView = window?.contentView else { return }

        let title = NSTextField(labelWithString: "Settings")
        title.font = NSFont.systemFont(ofSize: 18, weight: .semibold)
        title.textColor = RCTheme.text
        title.translatesAutoresizingMaskIntoConstraints = false

        let desc = NSTextField(wrappingLabelWithString: "RC Assistant talks to your iPhone or iPad through the rc command line on this Mac.")
        desc.font = NSFont.systemFont(ofSize: 12)
        desc.textColor = RCTheme.muted
        desc.translatesAutoresizingMaskIntoConstraints = false

        // Grouped monochrome card
        let card = RCSurfaceView()
        card.fillColor = RCTheme.settingsCardFill
        card.strokeColor = RCTheme.settingsCardStroke
        card.strokeWidth = 0.75
        card.cornerRadius = 12
        card.translatesAutoresizingMaskIntoConstraints = false

        let cmdLabel = makeRowLabel("Command")
        let cmdInputWrap = RCSurfaceView()
        cmdInputWrap.fillColor = RCTheme.settingsInputFill
        cmdInputWrap.strokeColor = RCTheme.hairlineStrong
        cmdInputWrap.strokeWidth = 0.75
        cmdInputWrap.cornerRadius = 7
        cmdInputWrap.translatesAutoresizingMaskIntoConstraints = false

        rcBinField.stringValue = rcBin
        rcBinField.font = RCTheme.monospacedFont(size: 12)
        rcBinField.textColor = RCTheme.text
        rcBinField.isBordered = false
        rcBinField.drawsBackground = false
        rcBinField.focusRingType = .none
        rcBinField.placeholderAttributedString = NSAttributedString(
            string: "/usr/local/bin/rc",
            attributes: [.foregroundColor: RCTheme.subtle, .font: RCTheme.monospacedFont(size: 12)]
        )
        rcBinField.cell?.usesSingleLineMode = true
        rcBinField.cell?.isScrollable = true
        rcBinField.translatesAutoresizingMaskIntoConstraints = false
        cmdInputWrap.addSubview(rcBinField)

        let browseBtn = NSButton(title: "Browse…", target: self, action: #selector(handleBrowse))
        browseBtn.font = NSFont.systemFont(ofSize: 11.5)
        browseBtn.controlSize = .small
        browseBtn.translatesAutoresizingMaskIntoConstraints = false

        let cmdRow = NSStackView(views: [cmdInputWrap, browseBtn])
        cmdRow.orientation = .horizontal
        cmdRow.alignment = .centerY
        cmdRow.spacing = 8
        cmdRow.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            rcBinField.leadingAnchor.constraint(equalTo: cmdInputWrap.leadingAnchor, constant: 8),
            rcBinField.trailingAnchor.constraint(equalTo: cmdInputWrap.trailingAnchor, constant: -8),
            rcBinField.topAnchor.constraint(equalTo: cmdInputWrap.topAnchor, constant: 6),
            rcBinField.bottomAnchor.constraint(equalTo: cmdInputWrap.bottomAnchor, constant: -6),
            cmdInputWrap.heightAnchor.constraint(equalToConstant: 28),
        ])

        let launchLabel = makeRowLabel("Launch")
        let startOnNewChatLabel = NSTextField(labelWithString: "Start on a new chat")
        startOnNewChatLabel.font = NSFont.systemFont(ofSize: 12)
        startOnNewChatLabel.textColor = RCTheme.body
        startOnNewChatLabel.translatesAutoresizingMaskIntoConstraints = false

        startOnNewChatSwitch.state = startOnNewChat ? .on : .off
        startOnNewChatSwitch.target = self
        startOnNewChatSwitch.action = #selector(handleStartOnNewChatChanged)
        startOnNewChatSwitch.setAccessibilityLabel("Start on a new chat")
        startOnNewChatSwitch.translatesAutoresizingMaskIntoConstraints = false

        let launchRow = NSStackView(views: [startOnNewChatLabel, NSView(), startOnNewChatSwitch])
        launchRow.orientation = .horizontal
        launchRow.alignment = .centerY
        launchRow.spacing = 8
        launchRow.translatesAutoresizingMaskIntoConstraints = false

        let storageLabel = makeRowLabel("Storage")
        let storageValue = NSTextField(labelWithString: dataPathText)
        storageValue.font = RCTheme.monospacedFont(size: 10.5)
        storageValue.textColor = RCTheme.muted
        storageValue.lineBreakMode = .byTruncatingMiddle
        storageValue.isSelectable = true
        storageValue.translatesAutoresizingMaskIntoConstraints = false

        let logLabel = makeRowLabel("Log")
        let logValue = NSTextField(labelWithString: logPathText)
        logValue.font = RCTheme.monospacedFont(size: 10.5)
        logValue.textColor = RCTheme.muted
        logValue.lineBreakMode = .byTruncatingMiddle
        logValue.isSelectable = true
        logValue.translatesAutoresizingMaskIntoConstraints = false

        let openLogBtn = NSButton(title: "Open Log", target: self, action: #selector(handleOpenLog))
        openLogBtn.font = NSFont.systemFont(ofSize: 11.5)
        openLogBtn.controlSize = .small
        openLogBtn.setContentHuggingPriority(.required, for: .horizontal)
        openLogBtn.translatesAutoresizingMaskIntoConstraints = false

        let logRow = NSStackView(views: [logValue, openLogBtn])
        logRow.orientation = .horizontal
        logRow.alignment = .centerY
        logRow.spacing = 8
        logRow.translatesAutoresizingMaskIntoConstraints = false

        let historyTitleLabel = makeRowLabel("History")
        historyLabel.stringValue = "\(RCFormatting.plural(chatCount, "chat"))  ·  \(RCFormatting.plural(messageCount, "message"))"
        historyLabel.font = NSFont.systemFont(ofSize: 12)
        historyLabel.textColor = RCTheme.muted
        historyLabel.translatesAutoresizingMaskIntoConstraints = false

        clearButton.target = self
        clearButton.action = #selector(handleClearHistory)
        clearButton.font = NSFont.systemFont(ofSize: 11.5)
        clearButton.controlSize = .small
        clearButton.isEnabled = !isBusy && chatCount > 0
        clearButton.setContentHuggingPriority(.required, for: .horizontal)

        let historyRow = NSStackView(views: [historyLabel, NSView(), clearButton])
        historyRow.orientation = .horizontal
        historyRow.alignment = .centerY
        historyRow.spacing = 8
        historyRow.translatesAutoresizingMaskIntoConstraints = false

        let grid = NSGridView(views: [
            [cmdLabel, cmdRow],
            [launchLabel, launchRow],
            [storageLabel, storageValue],
            [logLabel, logRow],
            [historyTitleLabel, historyRow],
        ])
        grid.rowSpacing = 12
        grid.columnSpacing = 14
        grid.xPlacement = .fill
        grid.yPlacement = .center
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 0).width = 66
        grid.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(grid)

        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = RCTheme.faint
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        let divider = RCSurfaceView()
        divider.fillColor = RCTheme.hairline
        divider.translatesAutoresizingMaskIntoConstraints = false

        let revealBtn = NSButton(title: "Reveal Data Folder", target: self, action: #selector(handleReveal))
        revealBtn.font = NSFont.systemFont(ofSize: 12)
        RCTheme.styleSecondaryGlassButton(revealBtn, capsule: true)
        revealBtn.translatesAutoresizingMaskIntoConstraints = false

        let cancelBtn = NSButton(title: "Cancel", target: self, action: #selector(handleCancel))
        cancelBtn.font = NSFont.systemFont(ofSize: 12)
        cancelBtn.keyEquivalent = "\u{1b}"
        RCTheme.styleSecondaryGlassButton(cancelBtn, capsule: true)
        cancelBtn.translatesAutoresizingMaskIntoConstraints = false

        let saveBtn = NSButton(title: "Save", target: self, action: #selector(handleSave))
        saveBtn.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        RCTheme.styleProminentGlassButton(saveBtn, capsule: true)
        saveBtn.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(title)
        contentView.addSubview(desc)
        contentView.addSubview(card)
        contentView.addSubview(statusLabel)
        contentView.addSubview(divider)
        contentView.addSubview(revealBtn)
        contentView.addSubview(cancelBtn)
        contentView.addSubview(saveBtn)

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 22),
            title.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            title.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),

            desc.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            desc.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            desc.trailingAnchor.constraint(equalTo: title.trailingAnchor),

            card.topAnchor.constraint(equalTo: desc.bottomAnchor, constant: 16),
            card.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: title.trailingAnchor),

            grid.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            grid.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
            grid.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            grid.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),

            statusLabel.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 12),
            statusLabel.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            statusLabel.trailingAnchor.constraint(equalTo: title.trailingAnchor),

            divider.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 14),
            divider.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1),

            revealBtn.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 14),
            revealBtn.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            revealBtn.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -18),

            cancelBtn.centerYAnchor.constraint(equalTo: revealBtn.centerYAnchor),
            cancelBtn.trailingAnchor.constraint(equalTo: saveBtn.leadingAnchor, constant: -8),

            saveBtn.centerYAnchor.constraint(equalTo: revealBtn.centerYAnchor),
            saveBtn.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            saveBtn.widthAnchor.constraint(greaterThanOrEqualToConstant: 68),
        ])
    }

    private func makeRowLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        label.textColor = RCTheme.body
        label.alignment = .right
        return label
    }

    @objc private func handleBrowse() {
        guard let sheet = window else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.prompt = "Choose"
        panel.directoryURL = URL(fileURLWithPath: "/usr/local/bin", isDirectory: true)
        panel.beginSheetModal(for: sheet) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.rcBinField.stringValue = url.path
            self?.statusLabel.stringValue = "Selected \(url.lastPathComponent). Click Save to apply."
            self?.statusLabel.textColor = RCTheme.muted
        }
    }

    @objc private func handleStartOnNewChatChanged() {
        statusLabel.stringValue = "Click Save to apply the launch setting."
        statusLabel.textColor = RCTheme.muted
    }

    @objc private func handleReveal() {
        onRevealDataFolder?()
    }

    @objc private func handleOpenLog() {
        onOpenLog?()
    }

    @objc private func handleClearHistory() {
        guard let sheet = window else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Clear all conversations?"
        alert.informativeText = "This permanently removes saved chats from \(dataPathText)."
        alert.addButton(withTitle: "Clear History")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        alert.beginSheetModal(for: sheet) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            if self.onClearHistory?() == true {
                self.historyLabel.stringValue = "0 chats  ·  0 messages"
                self.clearButton.isEnabled = false
                self.statusLabel.stringValue = "History cleared."
                self.statusLabel.textColor = RCTheme.muted
            }
        }
    }

    @objc private func handleCancel() {
        closeSheet()
    }

    @objc private func handleSave() {
        guard let outcome = onSaveBinary?(rcBinField.stringValue) else {
            closeSheet()
            return
        }
        switch outcome {
        case .invalid(let message):
            statusLabel.stringValue = message
            statusLabel.textColor = RCTheme.muted
        case .saved:
            onSaveStartOnNewChat?(startOnNewChatSwitch.state == .on)
            statusLabel.stringValue = "Saved"
            statusLabel.textColor = RCTheme.text
            closeSheet()
        }
    }

    private func closeSheet() {
        guard let sheet = window else { return }
        hostWindow?.endSheet(sheet)
        sheet.orderOut(nil)
    }
}
