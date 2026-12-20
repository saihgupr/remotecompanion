import AppKit
import Foundation

extension NSAttributedString.Key {
    static let rcCodePill = NSAttributedString.Key("com.saihgupr.rcassistant.codePill")
    static let rcQuoteBlock = NSAttributedString.Key("com.saihgupr.rcassistant.quoteBlock")
    static let rcQuoteError = NSAttributedString.Key("com.saihgupr.rcassistant.quoteError")
    static let rcTurnSeparator = NSAttributedString.Key("com.saihgupr.rcassistant.turnSeparator")
}

/// Custom NSLayoutManager that paints subtle rounded inline code pills,
/// merged multi-line quote output cards with left accent bars, and hairline
/// separators between turns while keeping text 100% native & selectable.
final class RCTranscriptLayoutManager: NSLayoutManager {
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage, storage.length > 0 else { return }

        let charRange = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let maxWidth = textContainers.first?.containerSize.width ?? 640

        // 1. Subtle hairline divider on dedicated empty separator line above subsequent user turns.
        storage.enumerateAttribute(.rcTurnSeparator, in: charRange, options: []) { value, attrRange, _ in
            guard (value as? Bool) == true else { return }
            let gRange = glyphRange(forCharacterRange: attrRange, actualCharacterRange: nil)
            guard gRange.location != NSNotFound, gRange.length > 0 else { return }
            let lineRect = lineFragmentRect(forGlyphAt: gRange.location, effectiveRange: nil)
            let y = origin.y + lineRect.midY
            let path = NSBezierPath()
            path.move(to: NSPoint(x: origin.x, y: y))
            path.line(to: NSPoint(x: origin.x + max(120, maxWidth), y: y))
            path.lineWidth = 0.75
            RCTheme.hairline.setStroke()
            path.stroke()
        }

        // 2. Merged rounded card + left accent bar for quoted step output & error details.
        storage.enumerateAttribute(.rcQuoteBlock, in: charRange, options: []) { value, attrRange, _ in
            guard (value as? Bool) == true else { return }
            let isError = (storage.attribute(.rcQuoteError, at: attrRange.location, effectiveRange: nil) as? Bool) ?? false
            let gRange = glyphRange(forCharacterRange: attrRange, actualCharacterRange: nil)
            guard gRange.location != NSNotFound, gRange.length > 0 else { return }

            var unionRect = NSRect.null
            enumerateLineFragments(forGlyphRange: gRange) { rect, _, _, _, _ in
                unionRect = unionRect.isNull ? rect : unionRect.union(rect)
            }
            guard !unionRect.isNull else { return }

            let cardRect = NSRect(
                x: origin.x + 14,
                y: origin.y + unionRect.minY - 4,
                width: max(120, min(maxWidth - 20, max(unionRect.width + 18, 220))),
                height: unionRect.height + 6
            )
            let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: 8, yRadius: 8)
            (isError ? RCTheme.errorGlyph.withAlphaComponent(0.08) : RCTheme.quoteFill).setFill()
            cardPath.fill()

            let barRect = NSRect(x: cardRect.minX + 6, y: cardRect.minY + 6, width: 2.5, height: max(6, cardRect.height - 12))
            let barPath = NSBezierPath(roundedRect: barRect, xRadius: 1.25, yRadius: 1.25)
            (isError ? RCTheme.errorGlyph.withAlphaComponent(0.65) : RCTheme.hairlineStrong.withAlphaComponent(0.9)).setFill()
            barPath.fill()
        }

        // 3. Rounded pills behind inline monospaced commands.
        storage.enumerateAttribute(.rcCodePill, in: charRange, options: []) { value, attrRange, _ in
            guard (value as? Bool) == true else { return }
            let gRange = glyphRange(forCharacterRange: attrRange, actualCharacterRange: nil)
            guard gRange.location != NSNotFound, gRange.length > 0 else { return }

            guard let tc = textContainer(forGlyphAt: gRange.location, effectiveRange: nil) else { return }
            enumerateEnclosingRects(
                forGlyphRange: gRange,
                withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                in: tc
            ) { rect, _ in
                let pillRect = NSRect(
                    x: origin.x + rect.minX - 4,
                    y: origin.y + rect.minY + 1,
                    width: rect.width + 8,
                    height: max(15, rect.height - 2)
                )
                let path = NSBezierPath(roundedRect: pillRect, xRadius: 5, yRadius: 5)
                RCTheme.cardStrong.setFill()
                path.fill()
                RCTheme.hairlineStrong.withAlphaComponent(0.14).setStroke()
                path.lineWidth = 0.75
                path.stroke()
            }
        }
    }
}

enum RCTranscriptRenderer {
    static func buildAttributedTranscript(conversation: RCConversation, pending: RCPendingRequest?) -> NSAttributedString {
        let output = NSMutableAttributedString()
        var didRenderAny = false

        for message in conversation.messages {
            switch message.role {
            case .user:
                output.append(renderUserMessage(message, needsSeparator: didRenderAny))
                didRenderAny = true
            case .assistant:
                output.append(renderAssistantMessage(message))
                didRenderAny = true
            }
        }

        if let pending, pending.conversationId == conversation.id {
            let pStyle = NSMutableParagraphStyle()
            pStyle.paragraphSpacingBefore = 8
            pStyle.paragraphSpacing = 12
            let thinking = NSAttributedString(
                string: "Thinking…\n",
                attributes: [
                    .font: NSFontManager.shared.convert(NSFont.systemFont(ofSize: 13.5), toHaveTrait: .italicFontMask),
                    .foregroundColor: RCTheme.muted,
                    .paragraphStyle: pStyle,
                ]
            )
            output.append(thinking)
        }

        return output
    }

    private static func renderUserMessage(_ message: RCMessage, needsSeparator: Bool) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let text = (message.text ?? "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = text.components(separatedBy: "\n")
        let firstLine = lines.first ?? ""
        let stamp = RCFormatting.formatTime(message.ts)

        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.headIndent = 18
        style.paragraphSpacingBefore = needsSeparator ? 4 : 4
        style.paragraphSpacing = lines.count > 1 ? 3 : 8

        if needsSeparator {
            let sepStyle = NSMutableParagraphStyle()
            sepStyle.minimumLineHeight = 1
            sepStyle.maximumLineHeight = 1
            sepStyle.paragraphSpacingBefore = 14
            sepStyle.paragraphSpacing = 12
            result.append(NSAttributedString(
                string: "\u{200B}\n",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 1),
                    .foregroundColor: NSColor.clear,
                    .paragraphStyle: sepStyle,
                    .rcTurnSeparator: true,
                ]
            ))
        }

        result.append(NSAttributedString(
            string: "›  ",
            attributes: [
                .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
                .foregroundColor: RCTheme.muted,
                .paragraphStyle: style,
            ]
        ))
        result.append(NSAttributedString(
            string: firstLine,
            attributes: [
                .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
                .foregroundColor: RCTheme.text,
                .paragraphStyle: style,
            ]
        ))
        result.append(NSAttributedString(
            string: "  ·  \(stamp)\n",
            attributes: [
                .font: RCTheme.tabularSystemFont(size: 11, weight: .regular),
                .foregroundColor: RCTheme.faint,
                .paragraphStyle: style,
            ]
        ))

        if lines.count > 1 {
            let contStyle = NSMutableParagraphStyle()
            contStyle.lineSpacing = 3
            contStyle.firstLineHeadIndent = 18
            contStyle.headIndent = 18
            contStyle.paragraphSpacing = 8
            let rest = lines.dropFirst().joined(separator: "\n") + "\n"
            result.append(NSAttributedString(
                string: rest,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 13.5, weight: .medium),
                    .foregroundColor: RCTheme.text.withAlphaComponent(0.92),
                    .paragraphStyle: contStyle,
                ]
            ))
        }

        return result
    }

    private static func renderAssistantMessage(_ message: RCMessage) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let ok = message.ok ?? false
        let transport = message.transportError ?? false
        let stamp = RCFormatting.formatTime(message.ts)
        let ms = message.durationMs ?? 0
        var metaBits = [stamp]
        if ms > 0 {
            metaBits.append(RCFormatting.durationLabel(ms))
        }
        let meta = metaBits.joined(separator: "  ·  ")

        var reply = RCFormatting.effectiveReply(for: message)
        let error = (message.error ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let steps = message.steps ?? []
        let alternatives = message.alternatives ?? []

        let bodyStyle = NSMutableParagraphStyle()
        bodyStyle.lineSpacing = 4
        bodyStyle.lineHeightMultiple = 1.18
        bodyStyle.paragraphSpacing = steps.isEmpty && alternatives.isEmpty && error.isEmpty ? 12 : 8

        if transport {
            if reply.isEmpty { reply = "Can't reach the iPhone" }
            result.append(NSAttributedString(
                string: reply,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 13.5, weight: .semibold),
                    .foregroundColor: RCTheme.text,
                    .paragraphStyle: bodyStyle,
                ]
            ))
            result.append(NSAttributedString(
                string: "  ·  \(meta)\n",
                attributes: [
                    .font: RCTheme.tabularSystemFont(size: 11),
                    .foregroundColor: RCTheme.faint,
                    .paragraphStyle: bodyStyle,
                ]
            ))
            let helpStyle = NSMutableParagraphStyle()
            helpStyle.lineSpacing = 3
            helpStyle.paragraphSpacing = 8
            result.append(NSAttributedString(
                string: "Make sure RemoteCompanion is running and this Mac can reach your device, then try again.\n",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 13),
                    .foregroundColor: RCTheme.muted,
                    .paragraphStyle: helpStyle,
                ]
            ))
            if !error.isEmpty && error.lowercased() != reply.lowercased() {
                result.append(renderQuoteBlock(error, limit: 8, isError: true))
            }
            return result
        }

        if !ok {
            if reply.isEmpty { reply = error.isEmpty ? "I couldn't do that" : error }
        } else if reply.isEmpty {
            reply = "Done."
        }

        result.append(NSAttributedString(
            string: reply,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13.5, weight: .regular),
                .foregroundColor: RCTheme.body,
                .paragraphStyle: bodyStyle,
            ]
        ))
        result.append(NSAttributedString(
            string: "  ·  \(meta)\n",
            attributes: [
                .font: RCTheme.tabularSystemFont(size: 11),
                .foregroundColor: RCTheme.faint,
                .paragraphStyle: bodyStyle,
            ]
        ))

        if !ok && !error.isEmpty && error.lowercased() != reply.lowercased() {
            result.append(renderQuoteBlock(error, limit: 8, isError: true))
        }

        for step in steps {
            result.append(renderStep(step, reply: reply))
        }

        let shownAlternatives = Array(alternatives.prefix(5))
        if !shownAlternatives.isEmpty {
            let headerStyle = NSMutableParagraphStyle()
            headerStyle.paragraphSpacingBefore = 6
            headerStyle.paragraphSpacing = 5
            result.append(NSAttributedString(
                string: "Other matches\n",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                    .foregroundColor: RCTheme.muted,
                    .paragraphStyle: headerStyle,
                ]
            ))

            for alt in shownAlternatives {
                let altStyle = NSMutableParagraphStyle()
                altStyle.lineSpacing = 3
                altStyle.headIndent = 14
                altStyle.paragraphSpacing = 4

                let name = !alt.name.isEmpty ? alt.name : (!alt.command.isEmpty ? alt.command : "Option")
                result.append(NSAttributedString(
                    string: "•  ",
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 12.5),
                        .foregroundColor: RCTheme.subtle,
                        .paragraphStyle: altStyle,
                    ]
                ))
                result.append(NSAttributedString(
                    string: name,
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
                        .foregroundColor: RCTheme.text,
                        .paragraphStyle: altStyle,
                    ]
                ))
                if !alt.command.isEmpty {
                    result.append(NSAttributedString(
                        string: "   ",
                        attributes: [.font: NSFont.systemFont(ofSize: 12), .paragraphStyle: altStyle]
                    ))
                    result.append(renderCodePill(alt.command, style: altStyle))
                }
                result.append(NSAttributedString(string: "\n", attributes: [.paragraphStyle: altStyle]))
            }
        }

        return result
    }

    private static func renderStep(_ step: RCStep, reply: String) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let summary = !step.summary.isEmpty ? step.summary : ((step.intent?.isEmpty == false) ? step.intent! : "Step")
        let command = RCFormatting.displayCommand(step.command, matchedTarget: step.matchedTarget)
        let shownOutput = RCFormatting.stepOutputToShow(step, reply: reply)
        let failed = (step.output?.hasPrefix("Error:") ?? false)
        let glyph = failed ? "✕" : "✓"

        let lineStyle = NSMutableParagraphStyle()
        lineStyle.lineSpacing = 3
        lineStyle.headIndent = 18
        lineStyle.paragraphSpacing = shownOutput == nil ? 6 : 4

        out.append(NSAttributedString(
            string: "\(glyph)  ",
            attributes: [
                .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
                .foregroundColor: failed ? RCTheme.errorGlyph : RCTheme.signal,
                .paragraphStyle: lineStyle,
            ]
        ))
        out.append(NSAttributedString(
            string: summary,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: RCTheme.text,
                .paragraphStyle: lineStyle,
            ]
        ))
        if !command.isEmpty {
            out.append(NSAttributedString(
                string: "   ",
                attributes: [.font: NSFont.systemFont(ofSize: 12), .paragraphStyle: lineStyle]
            ))
            out.append(renderCodePill(command, style: lineStyle))
        }
        out.append(NSAttributedString(string: "\n", attributes: [.paragraphStyle: lineStyle]))

        if let shownOutput {
            out.append(renderQuoteBlock(shownOutput.text, limit: 14, isError: shownOutput.failed))
        }
        return out
    }

    private static func renderCodePill(_ rawCommand: String, style: NSParagraphStyle) -> NSAttributedString {
        var display = rawCommand
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if display.count > 180 {
            display = String(display.prefix(177)) + "…"
        }
        return NSAttributedString(
            string: display,
            attributes: [
                .font: RCTheme.monospacedFont(size: 11.2, weight: .medium),
                .foregroundColor: RCTheme.body.withAlphaComponent(0.92),
                .rcCodePill: true,
                .paragraphStyle: style,
            ]
        )
    }

    private static func renderQuoteBlock(_ text: String, limit: Int, isError: Bool) -> NSAttributedString {
        let (lines, truncated) = RCFormatting.truncateLines(text, limit: limit)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.firstLineHeadIndent = 30
        style.headIndent = 30
        style.paragraphSpacingBefore = 3
        style.paragraphSpacing = 7

        var content = lines.joined(separator: "\n")
        if truncated > 0 {
            content += "\n… \(truncated) more line\(truncated == 1 ? "" : "s")"
        }
        content += "\n"

        let attrs: [NSAttributedString.Key: Any] = [
            .font: isError ? NSFont.systemFont(ofSize: 12.2) : RCTheme.monospacedFont(size: 11.5),
            .foregroundColor: isError ? RCTheme.errorGlyph.withAlphaComponent(0.95) : RCTheme.muted,
            .paragraphStyle: style,
            .rcQuoteBlock: true,
            .rcQuoteError: isError,
        ]
        return NSAttributedString(string: content, attributes: attrs)
    }
}

/// Interactive native welcome view displayed when a conversation has no messages.
final class RCWelcomeView: NSView {
    var onSelectPrompt: ((String) -> Void)?

    override var mouseDownCanMoveWindow: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    private func setup() {
        let column = NSStackView()
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 0
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)

        // Brand mark (rc-mark.png already carries its own rounded icon shape).
        let iconView = NSImageView()
        iconView.image = RCTheme.loadBrandMark()
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 44),
            iconView.heightAnchor.constraint(equalToConstant: 44),
        ])
        column.addArrangedSubview(iconView)
        column.setCustomSpacing(16, after: iconView)

        let title = NSTextField(labelWithString: "Welcome to RC Assistant")
        title.font = NSFont.systemFont(ofSize: 22, weight: .semibold)
        title.textColor = RCTheme.text
        column.addArrangedSubview(title)
        column.setCustomSpacing(5, after: title)

        let subtitle = NSTextField(labelWithString: "The RemoteCompanion Assistant, right on your Mac.")
        subtitle.font = NSFont.systemFont(ofSize: 13.5, weight: .regular)
        subtitle.textColor = RCTheme.muted
        column.addArrangedSubview(subtitle)
        column.setCustomSpacing(16, after: subtitle)

        let body = NSTextField(wrappingLabelWithString: "Describe what you want your setup to do. RC Assistant resolves it into steps, runs your enabled actions and routines, and keeps each conversation on this Mac.")
        body.font = NSFont.systemFont(ofSize: 13)
        body.textColor = RCTheme.body.withAlphaComponent(0.78)
        body.preferredMaxLayoutWidth = 460
        column.addArrangedSubview(body)
        column.setCustomSpacing(20, after: body)

        let examplesStack = NSStackView()
        examplesStack.orientation = .vertical
        examplesStack.alignment = .leading
        examplesStack.spacing = 8
        for example in RCFormatting.welcomeExamples {
            let row = RCWelcomePromptButton(prompt: example) { [weak self] prompt in
                self?.onSelectPrompt?(prompt)
            }
            examplesStack.addArrangedSubview(row)
        }
        column.addArrangedSubview(examplesStack)
        column.setCustomSpacing(22, after: examplesStack)

        let hint = NSTextField(labelWithString: "Type below and press Return.")
        hint.font = NSFont.systemFont(ofSize: 12.5)
        hint.textColor = RCTheme.faint
        column.addArrangedSubview(hint)
        column.setCustomSpacing(12, after: hint)

        let shortcuts = NSStackView()
        shortcuts.orientation = .horizontal
        shortcuts.alignment = .centerY
        shortcuts.spacing = 16
        shortcuts.setHuggingPriority(.required, for: .horizontal)
        shortcuts.addArrangedSubview(makeShortcutHint(keys: "⌘N", label: "new chat"))
        shortcuts.addArrangedSubview(makeShortcutHint(keys: "⌘,", label: "settings"))
        shortcuts.addArrangedSubview(makeShortcutHint(keys: "⌘⇧C", label: "copy transcript"))
        column.addArrangedSubview(shortcuts)

        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 44),
            column.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -44),
            column.centerXAnchor.constraint(equalTo: centerXAnchor),
            column.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -14),
            column.widthAnchor.constraint(lessThanOrEqualToConstant: 490),
            body.widthAnchor.constraint(lessThanOrEqualToConstant: 470),
        ])
    }

    private func makeShortcutHint(keys: String, label: String) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6

        let keycap = RCSurfaceView()
        keycap.fillColor = RCTheme.card
        keycap.strokeColor = RCTheme.hairlineStrong
        keycap.strokeWidth = 0.75
        keycap.cornerRadius = 5
        keycap.translatesAutoresizingMaskIntoConstraints = false

        let keyLabel = NSTextField(labelWithString: keys)
        keyLabel.font = RCTheme.monospacedFont(size: 10.5, weight: .medium)
        keyLabel.textColor = RCTheme.muted
        keyLabel.translatesAutoresizingMaskIntoConstraints = false
        keycap.addSubview(keyLabel)
        NSLayoutConstraint.activate([
            keyLabel.leadingAnchor.constraint(equalTo: keycap.leadingAnchor, constant: 5),
            keyLabel.trailingAnchor.constraint(equalTo: keycap.trailingAnchor, constant: -5),
            keyLabel.topAnchor.constraint(equalTo: keycap.topAnchor, constant: 2),
            keyLabel.bottomAnchor.constraint(equalTo: keycap.bottomAnchor, constant: -2),
        ])

        let text = NSTextField(labelWithString: label)
        text.font = NSFont.systemFont(ofSize: 11)
        text.textColor = RCTheme.subtle
        text.setContentHuggingPriority(.required, for: .horizontal)
        text.setContentCompressionResistancePriority(.required, for: .horizontal)

        row.setHuggingPriority(.required, for: .horizontal)
        row.addArrangedSubview(keycap)
        row.addArrangedSubview(text)
        return row
    }
}

private final class RCWelcomePromptButton: NSView {
    private let prompt: String
    private let action: (String) -> Void
    private var trackingArea: NSTrackingArea?
    private let background = RCSurfaceView()
    private let arrow = NSImageView()
    private var hovered = false

    override var mouseDownCanMoveWindow: Bool { false }

    init(prompt: String, action: @escaping (String) -> Void) {
        self.prompt = prompt
        self.action = action
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        background.fillColor = RCTheme.card
        background.strokeColor = RCTheme.hairline
        background.strokeWidth = 0.75
        background.cornerRadius = 10
        background.translatesAutoresizingMaskIntoConstraints = false
        addSubview(background)

        let label = NSTextField(labelWithString: prompt)
        label.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        label.textColor = RCTheme.text.withAlphaComponent(0.92)
        label.translatesAutoresizingMaskIntoConstraints = false

        arrow.image = RCTheme.symbolImage("arrow.up.right", size: 10.5, weight: .medium)
        arrow.contentTintColor = RCTheme.subtle
        arrow.translatesAutoresizingMaskIntoConstraints = false

        background.addSubview(label)
        background.addSubview(arrow)

        NSLayoutConstraint.activate([
            background.leadingAnchor.constraint(equalTo: leadingAnchor),
            background.trailingAnchor.constraint(equalTo: trailingAnchor),
            background.topAnchor.constraint(equalTo: topAnchor),
            background.bottomAnchor.constraint(equalTo: bottomAnchor),
            label.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 12),
            label.centerYAnchor.constraint(equalTo: background.centerYAnchor),
            label.topAnchor.constraint(equalTo: background.topAnchor, constant: 7),
            label.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -7),
            arrow.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 10),
            arrow.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -11),
            arrow.centerYAnchor.constraint(equalTo: background.centerYAnchor),
        ])

        setAccessibilityRole(.button)
        setAccessibilityLabel(prompt)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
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
        updateStyle()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        updateStyle()
    }

    override func mouseUp(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        if bounds.contains(local) {
            action(prompt)
        }
    }

    private func updateStyle() {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.allowsImplicitAnimation = true
            background.fillColor = hovered ? RCTheme.pill : RCTheme.card
            background.strokeColor = hovered ? RCTheme.hairlineStrong : RCTheme.hairline
            arrow.contentTintColor = hovered ? RCTheme.text : RCTheme.subtle
        }
    }
}
