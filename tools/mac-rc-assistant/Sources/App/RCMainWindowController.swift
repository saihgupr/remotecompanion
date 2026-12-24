import AppKit
import Foundation

final class RCMainWindowController: NSWindowController, NSToolbarDelegate {
    private let storage: RCStorage
    private let runnerQueue = DispatchQueue(label: "com.saihgupr.rcassistant.runner", qos: .userInitiated)

    private var state: RCState
    private var pendingTimer: Timer?
    private var activeSettingsController: RCSettingsSheetController?
    private var temporaryPhase: (text: String, emphasized: Bool)?

    private let splitViewController = NSSplitViewController()
    private let sidebarController = RCSidebarViewController()
    private let detailController = NSViewController()

    private let headerTitleLabel = NSTextField(labelWithString: "New chat")
    private let headerMetaLabel = NSTextField(labelWithString: "")
    private let moreButton = RCHoverIconButton(
        symbolName: "ellipsis",
        pointSize: 13.5,
        weight: .medium,
        tooltip: "More actions",
        accessibilityLabel: "More actions"
    )
    private let activityBar = RCActivityBarView()

    private let transcriptScrollView = NSScrollView()
    private let transcriptTextView: NSTextView
    private let welcomeView = RCWelcomeView()
    private let composerView = RCComposerView()

    private weak var headerView: NSView?
    private var headerTitleLeadingConstraint: NSLayoutConstraint?
    private var sidebarSplitItem: NSSplitViewItem?
    private var sidebarCollapseObservation: NSKeyValueObservation?
    private var layoutObservers: [NSObjectProtocol] = []
    private var composerContainerBottomConstraint: NSLayoutConstraint?

    init(storage: RCStorage, initialPrompt: String?) {
        self.storage = storage
        self.state = storage.loadState()

        // Custom text stack with RCTranscriptLayoutManager for rounded pills & quote cards.
        let textStorage = NSTextStorage()
        let layoutManager = RCTranscriptLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer(size: NSSize(width: 600, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = true
        textContainer.lineFragmentPadding = 0
        layoutManager.addTextContainer(textContainer)
        self.transcriptTextView = NSTextView(frame: .zero, textContainer: textContainer)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: RCTheme.defaultWindowSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = RCConstants.appName
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.toolbarStyle = .unifiedCompact
        window.isMovableByWindowBackground = true
        window.minSize = RCTheme.minWindowSize
        window.maxSize = RCTheme.maxWindowSize
        window.backgroundColor = RCTheme.surfaceSolid
        window.isOpaque = false
        window.collectionBehavior = [.fullScreenPrimary]

        super.init(window: window)

        let autosaveKey = "RCAssistantMainWindow"
        let hasSavedFrame = UserDefaults.standard.string(forKey: "NSWindow Frame \(autosaveKey)") != nil

        let toolbar = NSToolbar(identifier: "RCAssistantMainToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.showsBaselineSeparator = false
        window.toolbar = toolbar

        // Build detailController.view before attaching NSSplitViewItem so the split view hosts backdrop.
        setupDetailPane()
        setupSplitView()
        wireCallbacks()

        if hasSavedFrame && window.setFrameUsingName(autosaveKey) &&
            window.frame.width >= RCTheme.minWindowSize.width &&
            window.frame.height >= RCTheme.minWindowSize.height {
            // Restored user's last saved frame.
        } else {
            window.setContentSize(RCTheme.defaultWindowSize)
            window.center()
        }
        window.setFrameAutosaveName(autosaveKey)
        // Reset explicit frame once after layout so first launch uses exact 920×720.
        if !hasSavedFrame {
            DispatchQueue.main.async { [weak window] in
                guard let window else { return }
                window.setContentSize(RCTheme.defaultWindowSize)
                window.center()
            }
        }

        let startOnNewChat = UserDefaults.standard.bool(forKey: RCConstants.startOnNewChatKey)
        let bootPending = storage.withStateLock { () -> RCPendingRequest? in
            var loaded = storage.loadStateUnlocked()
            let pending = RCEngine.boot(
                state: &loaded,
                initialPrompt: initialPrompt,
                startNewChat: startOnNewChat
            )
            do {
                try storage.saveStateUnlocked(loaded)
            } catch {
                storage.log("Failed to persist boot state: \(error.localizedDescription)")
            }
            self.state = loaded
            return pending
        }

        renderAll(clearComposer: true, scrollToEnd: true)
        if let bootPending {
            dispatchAsk(for: bootPending)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    deinit {
        stopPendingTimer()
        for observer in layoutObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - Window & Split View

    private func setupSplitView() {
        splitViewController.splitView.isVertical = true
        splitViewController.splitView.dividerStyle = .thin

        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarController)
        sidebarItem.allowsFullHeightLayout = true
        sidebarItem.canCollapse = true
        sidebarItem.minimumThickness = RCTheme.sidebarMinWidth
        sidebarItem.maximumThickness = RCTheme.sidebarMaxWidth
        sidebarItem.holdingPriority = NSLayoutConstraint.Priority(260)
        sidebarItem.titlebarSeparatorStyle = .none
        self.sidebarSplitItem = sidebarItem

        let detailItem = NSSplitViewItem(viewController: detailController)
        detailItem.allowsFullHeightLayout = true
        detailItem.minimumThickness = 460
        detailItem.titlebarSeparatorStyle = .none

        splitViewController.addSplitViewItem(sidebarItem)
        splitViewController.addSplitViewItem(detailItem)
        splitViewController.splitView.setPosition(RCTheme.sidebarDefaultWidth, ofDividerAt: 0)

        window?.contentViewController = splitViewController
        if UserDefaults.standard.bool(forKey: RCConstants.sidebarCollapsedKey) {
            sidebarItem.isCollapsed = true
        }
        self.sidebarCollapseObservation = sidebarItem.observe(\.isCollapsed, options: [.new]) { [weak self] _, change in
            guard let self else { return }
            if let collapsed = change.newValue {
                UserDefaults.standard.set(collapsed, forKey: RCConstants.sidebarCollapsedKey)
            }
            DispatchQueue.main.async {
                self.syncHeaderTitleOffset()
            }
        }
        syncHeaderTitleOffset()
    }

    private func setupDetailPane() {
        let backdrop = RCTheme.makeWindowBackdrop()
        backdrop.postsFrameChangedNotifications = true
        detailController.view = backdrop

        // Header bar sitting cleanly inside the unified compact titlebar band
        let header = RCSurfaceView()
        header.allowsWindowDrag = true
        header.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(header)
        headerView = header

        let nc = NotificationCenter.default
        layoutObservers.append(
            nc.addObserver(forName: NSView.frameDidChangeNotification, object: backdrop, queue: nil) { [weak self] _ in
                self?.syncHeaderTitleOffset()
            }
        )
        if let window {
            for name in [
                NSWindow.didResizeNotification,
                NSWindow.didEnterFullScreenNotification,
                NSWindow.didExitFullScreenNotification,
            ] {
                layoutObservers.append(
                    nc.addObserver(forName: name, object: window, queue: nil) { [weak self] _ in
                        self?.syncHeaderTitleOffset()
                        DispatchQueue.main.async {
                            self?.syncHeaderTitleOffset()
                        }
                    }
                )
            }
        }

        headerTitleLabel.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        headerTitleLabel.textColor = RCTheme.text
        headerTitleLabel.lineBreakMode = .byTruncatingTail
        headerTitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        headerTitleLabel.translatesAutoresizingMaskIntoConstraints = false

        headerMetaLabel.font = RCTheme.tabularSystemFont(size: 11)
        headerMetaLabel.textColor = RCTheme.faint
        headerMetaLabel.setContentHuggingPriority(.required, for: .horizontal)
        headerMetaLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        headerMetaLabel.translatesAutoresizingMaskIntoConstraints = false

        moreButton.target = self
        moreButton.action = #selector(handleMoreMenu)
        moreButton.translatesAutoresizingMaskIntoConstraints = false

        header.addSubview(headerTitleLabel)
        header.addSubview(headerMetaLabel)
        header.addSubview(moreButton)

        activityBar.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(activityBar)

        // Transcript scroll view spanning beneath the soft edges & floating glass composer
        transcriptScrollView.drawsBackground = false
        transcriptScrollView.borderType = .noBorder
        transcriptScrollView.hasVerticalScroller = true
        transcriptScrollView.autohidesScrollers = true
        transcriptScrollView.automaticallyAdjustsContentInsets = false
        transcriptScrollView.contentInsets = NSEdgeInsets(top: 10, left: 0, bottom: 16, right: 0)
        transcriptScrollView.clipsToBounds = true
        transcriptScrollView.contentView.clipsToBounds = true
        transcriptScrollView.translatesAutoresizingMaskIntoConstraints = false

        transcriptTextView.isEditable = false
        transcriptTextView.isSelectable = true
        transcriptTextView.drawsBackground = false
        transcriptTextView.isRichText = true
        transcriptTextView.isVerticallyResizable = true
        transcriptTextView.isHorizontallyResizable = false
        transcriptTextView.minSize = NSSize(width: 0, height: 0)
        transcriptTextView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        transcriptTextView.autoresizingMask = [.width]
        transcriptTextView.textContainerInset = NSSize(width: 44, height: 14)
        transcriptTextView.selectedTextAttributes = [
            .backgroundColor: RCTheme.selection,
            .foregroundColor: RCTheme.text,
        ]
        transcriptScrollView.documentView = transcriptTextView
        transcriptScrollView.wantsLayer = true
        backdrop.addSubview(transcriptScrollView)

        welcomeView.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(welcomeView)

        composerView.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(composerView)

        let titleLeading = headerTitleLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 24)
        headerTitleLeadingConstraint = titleLeading
        let bottomConstraint = composerView.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor)
        composerContainerBottomConstraint = bottomConstraint

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: backdrop.topAnchor),
            header.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 44),

            titleLeading,
            headerTitleLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor, constant: 0),
            headerTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: headerMetaLabel.leadingAnchor, constant: -12),

            headerMetaLabel.trailingAnchor.constraint(equalTo: moreButton.leadingAnchor, constant: -10),
            headerMetaLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor, constant: 0),

            moreButton.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -14),
            moreButton.centerYAnchor.constraint(equalTo: header.centerYAnchor, constant: 0),
            moreButton.widthAnchor.constraint(equalToConstant: 28),
            moreButton.heightAnchor.constraint(equalToConstant: 28),

            activityBar.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            activityBar.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
            activityBar.topAnchor.constraint(equalTo: header.bottomAnchor),
            activityBar.heightAnchor.constraint(equalToConstant: 2),

            transcriptScrollView.topAnchor.constraint(equalTo: activityBar.bottomAnchor),
            transcriptScrollView.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            transcriptScrollView.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
            transcriptScrollView.bottomAnchor.constraint(equalTo: composerView.topAnchor, constant: -6),

            welcomeView.topAnchor.constraint(equalTo: activityBar.bottomAnchor),
            welcomeView.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            welcomeView.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
            welcomeView.bottomAnchor.constraint(equalTo: composerView.topAnchor, constant: -6),

            composerView.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            composerView.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
            bottomConstraint,
        ])
    }

    private func wireCallbacks() {
        sidebarController.onNewChat = { [weak self] in self?.newChat() }
        sidebarController.onSelectConversation = { [weak self] id in self?.selectConversation(id) }
        sidebarController.onDeleteConversation = { [weak self] id in self?.deleteConversation(id) }
        sidebarController.onCopyTranscript = { [weak self] in self?.copyTranscript() }
        sidebarController.onFilterChanged = { [weak self] query in self?.updateFilter(query) }

        welcomeView.onSelectPrompt = { [weak self] prompt in
            self?.submitPrompt(prompt, forceNewConversation: false)
        }

        composerView.onSend = { [weak self] text in
            self?.submitPrompt(text, forceNewConversation: false)
        }
        composerView.onHistoryStep = { [weak self] direction, currentText in
            self?.stepHistory(direction: direction, currentText: currentText)
        }
        composerView.onRequestDeviceMenu = { [weak self] anchor in
            self?.showDeviceMenu(relativeTo: anchor)
        }
        composerView.onIntrinsicHeightChanged = { [weak self] in
            self?.syncTranscriptBottomInset()
        }
    }

    // MARK: - NSToolbarDelegate

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        nil
    }

    // MARK: - Public Actions (AppDelegate & Shortcuts)

    func focusWindow() {
        guard let window else { return }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        composerView.focusInput()
    }

    func handleExternalPrompt(_ prompt: String) {
        focusWindow()
        submitPrompt(prompt, forceNewConversation: true)
    }

    func newChat() {
        let allowed = storage.withStateLock { () -> Bool in
            var loaded = storage.loadStateUnlocked()
            let ok = RCEngine.newChat(state: &loaded)
            if ok {
                try? storage.saveStateUnlocked(loaded)
            }
            self.state = loaded
            return ok
        }
        if !allowed {
            temporaryPhase = ("Still working on the last request…", true)
            renderPhase()
            return
        }
        temporaryPhase = nil
        renderAll(clearComposer: true, scrollToEnd: false)
        composerView.focusInput()
    }

    func copyTranscript() {
        let conv = RCEngine.activeConversation(in: state)
        let markdown = RCFormatting.buildTranscriptMarkdown(conversation: conv, pending: state.pending)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(markdown, forType: .string)
        temporaryPhase = ("Transcript copied to clipboard", false)
        renderPhase()
    }

    func revealDataFolder() {
        NSWorkspace.shared.open(storage.dataDirectoryURL())
    }

    func openLogFile() {
        let logURL = storage.logFileURL()
        if FileManager.default.fileExists(atPath: logURL.path) {
            NSWorkspace.shared.open(logURL)
        } else {
            let parent = logURL.deletingLastPathComponent()
            NSWorkspace.shared.open(parent)
            temporaryPhase = ("No log file yet at rc-assistant.log", false)
            renderPhase()
        }
    }

    func toggleSidebar() {
        splitViewController.toggleSidebar(nil)
        DispatchQueue.main.async { [weak self] in
            self?.syncHeaderTitleOffset()
        }
    }

    private func syncHeaderTitleOffset() {
        guard let constraint = headerTitleLeadingConstraint, let header = headerView else { return }
        let baseLeading: CGFloat = 24
        let collapsed = sidebarSplitItem?.isCollapsed ?? false
        let fallbackCollapsedLeading: CGFloat = 139

        guard let window, header.window === window else {
            let target = collapsed ? fallbackCollapsedLeading : baseLeading
            if abs(constraint.constant - target) > 0.5 {
                constraint.constant = target
            }
            return
        }

        var target = baseLeading
        if let toolbar = window.toolbar,
           toolbar.isVisible,
           let toggleView = toolbar.items.first(where: { $0.itemIdentifier == .toggleSidebar })?.view,
           toggleView.window === window,
           !toggleView.isHiddenOrHasHiddenAncestor,
           toggleView.bounds.width > 0 {
            let toggleRect = toggleView.convert(toggleView.bounds, to: header)
            target = max(target, ceil(toggleRect.maxX + 16))
        } else if collapsed {
            target = max(target, fallbackCollapsedLeading)
        }

        if let zoomButton = window.standardWindowButton(.zoomButton),
           zoomButton.window === window,
           !zoomButton.isHiddenOrHasHiddenAncestor,
           zoomButton.bounds.width > 0 {
            let zoomRect = zoomButton.convert(zoomButton.bounds, to: header)
            target = max(target, ceil(zoomRect.maxX + 16))
        }

        if abs(constraint.constant - target) > 0.5 {
            constraint.constant = target
        }
    }

    func openSettings() {
        guard let window else { return }
        if window.attachedSheet != nil { return }
        let controller = RCSettingsSheetController(
            rcBin: state.rcBin,
            dataDirectory: storage.dataDirectoryURL().path,
            logPath: storage.logFileURL().path,
            chatCount: state.conversations.count,
            messageCount: RCEngine.totalMessageCount(in: state),
            isBusy: state.pending != nil,
            startOnNewChat: UserDefaults.standard.bool(forKey: RCConstants.startOnNewChatKey)
        )
        controller.onSaveBinary = { [weak self] path in
            guard let self else { return .invalid("Window closed") }
            return self.saveBinaryPath(path)
        }
        controller.onSaveStartOnNewChat = { enabled in
            UserDefaults.standard.set(enabled, forKey: RCConstants.startOnNewChatKey)
        }
        controller.onRevealDataFolder = { [weak self] in
            self?.revealDataFolder()
        }
        controller.onOpenLog = { [weak self] in
            self?.openLogFile()
        }
        controller.onClearHistory = { [weak self] in
            self?.clearHistory() ?? false
        }
        activeSettingsController = controller
        controller.present(on: window)
    }

    // MARK: - Conversation Operations

    private func submitPrompt(_ rawPrompt: String, forceNewConversation: Bool) {
        let outcome = storage.withStateLock { () -> RCBeginOutcome in
            var loaded = storage.loadStateUnlocked()
            let res = RCEngine.begin(
                state: &loaded,
                prompt: rawPrompt,
                forceNewConversation: forceNewConversation
            )
            if case .started = res {
                do {
                    try storage.saveStateUnlocked(loaded)
                } catch {
                    storage.log("Failed to save pending request: \(error.localizedDescription)")
                }
            }
            self.state = loaded
            return res
        }

        switch outcome {
        case .ignored:
            return
        case .busy:
            temporaryPhase = ("Still working on the last request…", true)
            renderPhase()
        case .started(let pending, let target):
            temporaryPhase = nil
            renderAll(clearComposer: true, scrollToEnd: true)
            dispatchAsk(for: pending, resolvedTarget: target)
        }
    }

    private func dispatchAsk(for pending: RCPendingRequest, resolvedTarget: RCTargetResolution? = nil) {
        let target = resolvedTarget ?? RCDeviceRunner.resolvePromptTarget(prompt: pending.prompt, currentBin: state.rcBin)
        startPendingTimer()

        runnerQueue.async { [weak self] in
            let result = RCDeviceRunner.runRC(prompt: target.prompt, configuredBin: target.rcBin)
            DispatchQueue.main.async {
                self?.finishAsk(pending: pending, target: target, result: result)
            }
        }
    }

    private func finishAsk(pending: RCPendingRequest, target: RCTargetResolution, result: RCCommandResult) {
        let applied = storage.withStateLock { () -> Bool in
            var loaded = storage.loadStateUnlocked()
            let ok = RCEngine.completeAsk(
                state: &loaded,
                requestID: pending.id,
                conversationID: pending.conversationId,
                result: result,
                routedDevice: target.routedDevice
            )
            if ok {
                do {
                    try storage.saveStateUnlocked(loaded)
                } catch {
                    storage.log("Failed to save completed reply: \(error.localizedDescription)")
                }
            }
            self.state = loaded
            return ok
        }

        if result.transportError {
            storage.log("rc ask failed (\(result.code)): \(result.error)")
        }

        stopPendingTimer()
        if applied {
            temporaryPhase = nil
            renderAll(clearComposer: false, scrollToEnd: true)
        }
    }

    private func selectConversation(_ id: String) {
        let changed = storage.withStateLock { () -> Bool in
            var loaded = storage.loadStateUnlocked()
            let ok = RCEngine.selectConversation(state: &loaded, id: id)
            if ok {
                try? storage.saveStateUnlocked(loaded)
            }
            self.state = loaded
            return ok
        }
        if !changed && state.pending != nil {
            temporaryPhase = ("Still working on the last request…", true)
            renderPhase()
            return
        }
        temporaryPhase = nil
        renderAll(clearComposer: false, scrollToEnd: true)
    }

    private func deleteConversation(_ id: String) {
        storage.withStateLock {
            var loaded = storage.loadStateUnlocked()
            if RCEngine.deleteConversation(state: &loaded, id: id) {
                try? storage.saveStateUnlocked(loaded)
            }
            self.state = loaded
        }
        temporaryPhase = nil
        renderAll(clearComposer: false, scrollToEnd: true)
    }

    private func clearHistory() -> Bool {
        let ok = storage.withStateLock { () -> Bool in
            var loaded = storage.loadStateUnlocked()
            let cleared = RCEngine.clearHistory(state: &loaded)
            if cleared {
                try? storage.saveStateUnlocked(loaded)
            }
            self.state = loaded
            return cleared
        }
        if ok {
            temporaryPhase = ("History cleared", false)
            renderAll(clearComposer: true, scrollToEnd: false)
        }
        return ok
    }

    private func updateFilter(_ query: String) {
        storage.withStateLock {
            var loaded = storage.loadStateUnlocked()
            loaded.filter = query
            try? storage.saveStateUnlocked(loaded)
            self.state = loaded
        }
        let filtered = RCFormatting.filteredConversations(in: state)
        sidebarController.update(state: state, filteredRows: filtered, isBusy: state.pending != nil)
    }

    private func stepHistory(direction: String, currentText: String) -> String? {
        let step = storage.withStateLock { () -> RCHistoryStepResult? in
            var loaded = storage.loadStateUnlocked()
            let res = RCEngine.historyStep(direction: direction, currentText: currentText, state: &loaded)
            if res != nil {
                try? storage.saveStateUnlocked(loaded)
            }
            self.state = loaded
            return res
        }
        guard let step else { return nil }
        if step.phaseText.isEmpty {
            temporaryPhase = nil
        } else {
            temporaryPhase = (step.phaseText, false)
        }
        renderPhase()
        return step.composerText
    }

    private func saveBinaryPath(_ path: String) -> RCSettingsSaveOutcome {
        let outcome = storage.withStateLock { () -> RCSettingsSaveOutcome in
            var loaded = storage.loadStateUnlocked()
            let res = RCEngine.setDevice(state: &loaded, path: path)
            if case .saved = res {
                try? storage.saveStateUnlocked(loaded)
            }
            self.state = loaded
            return res
        }
        if case .saved(let resolved) = outcome {
            temporaryPhase = ("Switched to \(RCDeviceRunner.deviceLabel(for: resolved))", false)
            renderAll(clearComposer: false, scrollToEnd: false)
        }
        return outcome
    }

    // MARK: - Menus

    private func showDeviceMenu(relativeTo anchor: NSView) {
        let menu = NSMenu()
        let currentResolved = RCDeviceRunner.expandAndNormalize(
            RCDeviceRunner.resolveRcBin(configured: state.rcBin) ?? state.rcBin
        )
        let devices = RCDeviceRunner.availableDevices(currentBin: state.rcBin)
        for path in devices {
            let label = RCDeviceRunner.deviceLabel(for: path)
            let name = URL(fileURLWithPath: path).lastPathComponent
            let title = label.lowercased() == name.lowercased() ? label : "\(label)  (\(name))"
            let item = NSMenuItem(title: title, action: #selector(handlePickDevice(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = path
            item.state = path == currentResolved ? .on : .off
            menu.addItem(item)
        }
        if !devices.isEmpty {
            menu.addItem(.separator())
        }
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(handleSettingsMenu), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let point = NSPoint(x: 0, y: anchor.bounds.height + 6)
        menu.popUp(positioning: nil, at: point, in: anchor)
    }

    @objc private func handlePickDevice(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        _ = saveBinaryPath(path)
    }

    @objc private func handleSettingsMenu() {
        openSettings()
    }

    @objc private func handleMoreMenu() {
        let menu = NSMenu()

        let newItem = NSMenuItem(title: "New Chat", action: #selector(handleMenuNewChat), keyEquivalent: "n")
        newItem.keyEquivalentModifierMask = .command
        newItem.target = self
        newItem.isEnabled = state.pending == nil
        newItem.image = RCTheme.symbolImage("square.and.pencil", size: 12.5)
        menu.addItem(newItem)

        let copyItem = NSMenuItem(title: "Copy Transcript", action: #selector(handleMenuCopy), keyEquivalent: "C")
        copyItem.keyEquivalentModifierMask = [.command, .shift]
        copyItem.target = self
        copyItem.image = RCTheme.symbolImage("doc.on.doc", size: 12.5)
        menu.addItem(copyItem)

        let revealItem = NSMenuItem(title: "Reveal Data Folder", action: #selector(handleMenuReveal), keyEquivalent: "")
        revealItem.target = self
        revealItem.image = RCTheme.symbolImage("folder", size: 12.5)
        menu.addItem(revealItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(handleSettingsMenu), keyEquivalent: ",")
        settingsItem.keyEquivalentModifierMask = .command
        settingsItem.target = self
        settingsItem.image = RCTheme.symbolImage("gearshape", size: 12.5)
        menu.addItem(settingsItem)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: moreButton)
    }

    @objc private func handleMenuNewChat() { newChat() }
    @objc private func handleMenuCopy() { copyTranscript() }
    @objc private func handleMenuReveal() { revealDataFolder() }

    // MARK: - Active-only Progress Timer (Zero idle CPU)

    private func startPendingTimer() {
        stopPendingTimer()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.tickPendingTimer()
        }
        timer.tolerance = 0.04
        RunLoop.main.add(timer, forMode: .common)
        pendingTimer = timer
        tickPendingTimer()
    }

    private func stopPendingTimer() {
        pendingTimer?.invalidate()
        pendingTimer = nil
    }

    private func tickPendingTimer() {
        guard let pending = state.pending else {
            stopPendingTimer()
            activityBar.setActive(false)
            renderPhase()
            return
        }
        let now = Date().timeIntervalSince1970
        let elapsed = max(0, now - pending.since)
        if elapsed > RCConstants.stalePending {
            let recovered = storage.withStateLock { () -> Bool in
                var loaded = storage.loadStateUnlocked()
                let didRecover = RCEngine.recoverStalePending(state: &loaded, now: now)
                if didRecover {
                    try? storage.saveStateUnlocked(loaded)
                }
                self.state = loaded
                return didRecover
            }
            stopPendingTimer()
            if recovered {
                temporaryPhase = nil
                renderAll(clearComposer: false, scrollToEnd: true)
            }
            return
        }
        let dotCount = 1 + (Int(elapsed * 2.0) % 3)
        let dots = String(repeating: ".", count: dotCount)
        let sweep = (elapsed.truncatingRemainder(dividingBy: 2.0)) / 2.0
        let progress = 0.08 + 0.84 * (1.0 - abs(2.0 * sweep - 1.0))
        composerView.setPhase(String(format: "Thinking%@  %.1fs", dots, elapsed), emphasized: true)
        activityBar.setActive(true, progress: CGFloat(progress))
    }

    // MARK: - Rendering

    private func renderAll(clearComposer: Bool, scrollToEnd: Bool) {
        let conv = RCEngine.activeConversation(in: state)
        let busy = state.pending != nil

        headerTitleLabel.stringValue = conv?.title ?? "New chat"
        let msgCount = conv?.messages.count ?? 0
        headerMetaLabel.stringValue = msgCount > 0 ? RCFormatting.plural(msgCount, "message") : ""

        let filtered = RCFormatting.filteredConversations(in: state)
        sidebarController.update(state: state, filteredRows: filtered, isBusy: busy)

        let label = RCDeviceRunner.deviceLabel(for: state.rcBin)
        composerView.setDevice(label: label, placeholder: RCDeviceRunner.composerPlaceholder(for: state.rcBin))
        composerView.setBusy(busy)
        if clearComposer {
            composerView.clear()
        }

        if let conv, !conv.messages.isEmpty {
            welcomeView.isHidden = true
            transcriptScrollView.isHidden = false
            let attr = RCTranscriptRenderer.buildAttributedTranscript(conversation: conv, pending: state.pending)
            transcriptTextView.textStorage?.setAttributedString(attr)
            if scrollToEnd {
                DispatchQueue.main.async { [weak self] in
                    self?.scrollTranscriptToEnd()
                }
            }
        } else {
            transcriptScrollView.isHidden = true
            welcomeView.isHidden = false
            transcriptTextView.textStorage?.setAttributedString(NSAttributedString())
        }

        if busy {
            activityBar.setActive(true, progress: 0.08)
        } else {
            stopPendingTimer()
            activityBar.setActive(false)
        }
        renderPhase()
        syncTranscriptBottomInset()
    }

    private func renderPhase() {
        if state.pending != nil {
            if let temporaryPhase {
                composerView.setPhase(temporaryPhase.text, emphasized: temporaryPhase.emphasized)
            }
            return
        }
        if let temporaryPhase {
            composerView.setPhase(temporaryPhase.text, emphasized: temporaryPhase.emphasized)
            return
        }
        let idle = RCEngine.idlePhaseText(for: state)
        composerView.setPhase(idle, emphasized: false)
    }

    private func syncTranscriptBottomInset() {
        // transcriptScrollView is pinned above composerView, so only a small bottom pad is needed.
    }

    private func scrollTranscriptToEnd() {
        guard let textContainer = transcriptTextView.textContainer,
              let layoutManager = transcriptTextView.layoutManager else { return }
        detailController.view.layoutSubtreeIfNeeded()
        layoutManager.ensureLayout(for: textContainer)
        transcriptTextView.sizeToFit()
        let usedHeight = layoutManager.usedRect(for: textContainer).height + transcriptTextView.textContainerInset.height * 2
        let contentHeight = max(transcriptTextView.frame.height, usedHeight)
        let clipView = transcriptScrollView.contentView
        let visibleHeight = clipView.bounds.height
        let maxY = max(-transcriptScrollView.contentInsets.top,
                       contentHeight + transcriptScrollView.contentInsets.bottom - visibleHeight)
        clipView.scroll(to: NSPoint(x: 0, y: maxY))
        transcriptScrollView.reflectScrolledClipView(clipView)
    }
}
