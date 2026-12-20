import AppKit
import Foundation

final class RCComposerView: NSView, NSTextViewDelegate {
    var onSend: ((String) -> Void)?
    var onHistoryStep: ((String, String) -> String?)?
    var onRequestDeviceMenu: ((NSView) -> Void)?
    var onIntrinsicHeightChanged: (() -> Void)?

    private let scrollView = NSScrollView()
    private let textView = RCComposerTextView()
    private let placeholderLabel = NSTextField(labelWithString: "Ask your iPhone…")
    private let devicePill = RCDevicePillButton()
    private let sendButton = RCSendCircleButton()
    private let phaseLabel = NSTextField(labelWithString: "")
    private let footerHintLabel = NSTextField(labelWithString: "↑↓ history  ·  Return send  ·  ⇧Return new line")
    private weak var glassContentView: NSView?
    private var textHeightConstraint: NSLayoutConstraint!
    private var currentBusy = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    private func setup() {
        let glass = RCTheme.makeGlassSurface(cornerRadius: 22, tintColor: RCTheme.composerTint)
        let card = glass.container
        let content = glass.contentView
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        // Subtle inner hairline accent around the glass card on macOS 26+ for crisp edges in light & dark mode.
        if #available(macOS 26.0, *) {
            content.wantsLayer = true
            content.layer?.cornerRadius = 22
            content.layer?.cornerCurve = .continuous
            content.layer?.borderWidth = 0.75
            glassContentView = content
            updateGlassContentAppearance()
        }

        // Scrollable multiline input
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        textView.delegate = self
        textView.isRichText = false
        textView.importsGraphics = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.drawsBackground = false
        textView.font = NSFont.systemFont(ofSize: 13.5)
        textView.textColor = RCTheme.text
        textView.insertionPointColor = RCTheme.text
        textView.textContainerInset = NSSize(width: 2, height: 5)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.minSize = NSSize(width: 0, height: 24)
        textView.selectedTextAttributes = [
            .backgroundColor: RCTheme.selection,
            .foregroundColor: RCTheme.text,
        ]
        textView.onSubmit = { [weak self] in
            self?.triggerSend()
        }
        textView.onHistoryKey = { [weak self] direction in
            guard let self else { return false }
            guard let replacement = self.onHistoryStep?(direction, self.textView.string) else {
                return false
            }
            self.setComposerText(replacement, moveCursorToEnd: true)
            return true
        }
        scrollView.documentView = textView

        placeholderLabel.font = NSFont.systemFont(ofSize: 13.5)
        placeholderLabel.textColor = RCTheme.faint
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false

        devicePill.onClick = { [weak self] anchor in
            self?.onRequestDeviceMenu?(anchor)
        }
        devicePill.translatesAutoresizingMaskIntoConstraints = false

        sendButton.onClick = { [weak self] in
            self?.triggerSend()
        }
        sendButton.translatesAutoresizingMaskIntoConstraints = false

        content.addSubview(scrollView)
        content.addSubview(placeholderLabel)
        content.addSubview(devicePill)
        content.addSubview(sendButton)

        let footer = NSView()
        footer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(footer)

        phaseLabel.font = RCTheme.tabularSystemFont(size: 10.5)
        phaseLabel.textColor = RCTheme.muted
        phaseLabel.lineBreakMode = .byTruncatingTail
        phaseLabel.translatesAutoresizingMaskIntoConstraints = false

        footerHintLabel.font = NSFont.systemFont(ofSize: 10)
        footerHintLabel.textColor = RCTheme.subtle
        footerHintLabel.translatesAutoresizingMaskIntoConstraints = false

        footer.addSubview(phaseLabel)
        footer.addSubview(footerHintLabel)

        textHeightConstraint = scrollView.heightAnchor.constraint(equalToConstant: 28)

        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 36),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -36),
            card.topAnchor.constraint(equalTo: topAnchor, constant: 4),

            scrollView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            scrollView.topAnchor.constraint(equalTo: content.topAnchor, constant: 9),
            scrollView.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -9),
            scrollView.trailingAnchor.constraint(equalTo: devicePill.leadingAnchor, constant: -10),
            textHeightConstraint,

            placeholderLabel.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 2),
            placeholderLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            placeholderLabel.trailingAnchor.constraint(lessThanOrEqualTo: devicePill.leadingAnchor, constant: -10),

            devicePill.trailingAnchor.constraint(equalTo: sendButton.leadingAnchor, constant: -8),
            devicePill.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -8),
            devicePill.heightAnchor.constraint(equalToConstant: 28),

            sendButton.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -8),
            sendButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -7),
            sendButton.widthAnchor.constraint(equalToConstant: 30),
            sendButton.heightAnchor.constraint(equalToConstant: 30),

            footer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 46),
            footer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -46),
            footer.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 5),
            footer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            footer.heightAnchor.constraint(equalToConstant: 16),

            phaseLabel.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
            phaseLabel.trailingAnchor.constraint(lessThanOrEqualTo: footerHintLabel.leadingAnchor, constant: -12),
            phaseLabel.centerYAnchor.constraint(equalTo: footer.centerYAnchor),

            footerHintLabel.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            footerHintLabel.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
        ])
    }

    var text: String {
        textView.string
    }

    func focusInput() {
        window?.makeFirstResponder(textView)
    }

    func setComposerText(_ value: String, moveCursorToEnd: Bool = false) {
        textView.string = value
        placeholderLabel.isHidden = !value.isEmpty
        if moveCursorToEnd {
            let end = (value as NSString).length
            textView.setSelectedRange(NSRange(location: end, length: 0))
        }
        recomputeHeight()
    }

    func setDevice(label: String, placeholder: String) {
        devicePill.setTitleText(label)
        placeholderLabel.stringValue = placeholder
    }

    func setBusy(_ busy: Bool) {
        currentBusy = busy
        sendButton.setEnabledState(!busy)
    }

    func setPhase(_ text: String, emphasized: Bool) {
        phaseLabel.stringValue = text
        phaseLabel.textColor = emphasized ? RCTheme.text : RCTheme.muted
    }

    func clear() {
        setComposerText("", moveCursorToEnd: false)
    }

    private func triggerSend() {
        let value = textView.string
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        onSend?(value)
    }

    func textDidChange(_ notification: Notification) {
        placeholderLabel.isHidden = !textView.string.isEmpty
        recomputeHeight()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateGlassContentAppearance()
    }

    private func updateGlassContentAppearance() {
        guard let content = glassContentView else { return }
        let appearance = effectiveAppearance
        content.layer?.backgroundColor = RCTheme.composerGlassFill.cgColor(in: appearance)
        content.layer?.borderColor = RCTheme.composerBorder.cgColor(in: appearance)
    }

    override func layout() {
        super.layout()
        recomputeHeight()
    }

    private func recomputeHeight() {
        guard let layoutManager = textView.layoutManager,
              let container = textView.textContainer,
              container.containerSize.width > 20 else { return }
        layoutManager.ensureLayout(for: container)
        let used = layoutManager.usedRect(for: container).height + 10
        let clamped = max(28, min(124, ceil(used)))
        let needsScroll = used > 124
        if scrollView.hasVerticalScroller != needsScroll {
            scrollView.hasVerticalScroller = needsScroll
        }
        if abs(textHeightConstraint.constant - clamped) > 0.5 {
            textHeightConstraint.constant = clamped
            onIntrinsicHeightChanged?()
        }
    }
}

private final class RCComposerTextView: NSTextView {
    var onSubmit: (() -> Void)?
    var onHistoryKey: ((String) -> Bool)?

    override func keyDown(with event: NSEvent) {
        // Never hijack Return or Arrow keys while an IME composition is active.
        if hasMarkedText() {
            super.keyDown(with: event)
            return
        }
        let modifiers = event.modifierFlags.intersection([.shift, .command, .option, .control])
        // Return / Keypad Enter without Shift sends; Shift+Return inserts a newline.
        if (event.keyCode == 36 || event.keyCode == 76) {
            if modifiers.isEmpty {
                onSubmit?()
                return
            }
            if modifiers == .shift {
                insertNewline(nil)
                return
            }
        }
        // Up arrow (126) / Down arrow (125) without modifiers walk prompt history.
        if modifiers.isEmpty {
            if event.keyCode == 126, onHistoryKey?("prev") == true {
                return
            }
            if event.keyCode == 125, onHistoryKey?("next") == true {
                return
            }
        }
        super.keyDown(with: event)
    }

    override func paste(_ sender: Any?) {
        pasteAsPlainText(sender)
    }
}

private final class RCDevicePillButton: NSView {
    var onClick: ((NSView) -> Void)?
    private let background = RCSurfaceView()
    private let titleLabel = NSTextField(labelWithString: "iPhone")
    private let chevron = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var hovered = false

    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        background.fillColor = RCTheme.cardStrong
        background.strokeColor = RCTheme.pillBorder
        background.strokeWidth = 0.75
        background.cornerRadius = 14
        background.translatesAutoresizingMaskIntoConstraints = false
        addSubview(background)

        titleLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        titleLabel.textColor = RCTheme.muted
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        chevron.image = RCTheme.symbolImage("chevron.down", size: 9, weight: .semibold)
        chevron.contentTintColor = RCTheme.faint
        chevron.translatesAutoresizingMaskIntoConstraints = false

        background.addSubview(titleLabel)
        background.addSubview(chevron)

        NSLayoutConstraint.activate([
            background.leadingAnchor.constraint(equalTo: leadingAnchor),
            background.trailingAnchor.constraint(equalTo: trailingAnchor),
            background.topAnchor.constraint(equalTo: topAnchor),
            background.bottomAnchor.constraint(equalTo: bottomAnchor),

            titleLabel.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 10),
            titleLabel.centerYAnchor.constraint(equalTo: background.centerYAnchor),

            chevron.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 4),
            chevron.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -9),
            chevron.centerYAnchor.constraint(equalTo: background.centerYAnchor, constant: 0.5),
            chevron.widthAnchor.constraint(equalToConstant: 10),
            chevron.heightAnchor.constraint(equalToConstant: 10),
        ])

        toolTip = "Switch target device"
        setAccessibilityRole(.popUpButton)
        setAccessibilityLabel("Switch target device")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    func setTitleText(_ text: String) {
        titleLabel.stringValue = text
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        updateAppearance()
    }

    override func mouseDown(with event: NSEvent) {
        onClick?(self)
    }

    private func updateAppearance() {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            ctx.allowsImplicitAnimation = true
            background.fillColor = hovered ? RCTheme.pillHover : RCTheme.cardStrong
            titleLabel.textColor = hovered ? RCTheme.text : RCTheme.muted
            chevron.contentTintColor = hovered ? RCTheme.text : RCTheme.faint
        }
    }
}

private final class RCSendCircleButton: NSView {
    var onClick: (() -> Void)?
    private let circle = RCSurfaceView()
    private let arrow = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var isEnabled = true
    private var hovered = false

    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        circle.fillColor = RCTheme.text
        circle.cornerRadius = 15
        circle.translatesAutoresizingMaskIntoConstraints = false
        addSubview(circle)

        arrow.image = RCTheme.symbolImage("arrow.up", size: 13, weight: .bold)
        arrow.contentTintColor = RCTheme.inverted
        arrow.translatesAutoresizingMaskIntoConstraints = false
        circle.addSubview(arrow)

        NSLayoutConstraint.activate([
            circle.leadingAnchor.constraint(equalTo: leadingAnchor),
            circle.trailingAnchor.constraint(equalTo: trailingAnchor),
            circle.topAnchor.constraint(equalTo: topAnchor),
            circle.bottomAnchor.constraint(equalTo: bottomAnchor),
            arrow.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
            arrow.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
        ])

        toolTip = "Send (Return)"
        setAccessibilityRole(.button)
        setAccessibilityLabel("Send message")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    func setEnabledState(_ enabled: Bool) {
        isEnabled = enabled
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            animator().alphaValue = enabled ? 1.0 : 0.35
        }
        updateHover()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        updateHover()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        updateHover()
    }

    override func mouseUp(with event: NSEvent) {
        guard isEnabled else { return }
        let local = convert(event.locationInWindow, from: nil)
        if bounds.contains(local) {
            onClick?()
        }
    }

    private func updateHover() {
        let activeHover = hovered && isEnabled
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            ctx.allowsImplicitAnimation = true
            circle.fillColor = activeHover ? RCTheme.sendHover : RCTheme.text
        }
    }
}
