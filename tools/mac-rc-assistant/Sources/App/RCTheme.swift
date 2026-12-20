import AppKit
import Foundation

extension NSColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b, a: CGFloat
        if cleaned.count == 8 {
            r = CGFloat((value >> 24) & 0xFF) / 255.0
            g = CGFloat((value >> 16) & 0xFF) / 255.0
            b = CGFloat((value >> 8) & 0xFF) / 255.0
            a = CGFloat(value & 0xFF) / 255.0
        } else if cleaned.count == 6 {
            r = CGFloat((value >> 16) & 0xFF) / 255.0
            g = CGFloat((value >> 8) & 0xFF) / 255.0
            b = CGFloat(value & 0xFF) / 255.0
            a = 1.0
        } else {
            r = 1; g = 1; b = 1; a = 1
        }
        self.init(srgbRed: r, green: g, blue: b, alpha: a)
    }
}

enum RCTheme {
    // Palette tokens matching tools/alfred-rc-chat/rcchat.alfredui/ui.json
    static let surface = NSColor(hex: "#141416EC")
    static let surfaceSolid = NSColor(hex: "#141416")
    static let sidebar = NSColor(hex: "#0F0F11E8")
    static let elevated = NSColor(hex: "#1C1C20")
    static let composerTint = NSColor(hex: "#0A0A0C90")
    static let pill = NSColor(hex: "#FFFFFF14")
    static let pillHover = NSColor(hex: "#FFFFFF1E")
    static let card = NSColor(hex: "#FFFFFF0B")
    static let cardStrong = NSColor(hex: "#FFFFFF10")
    static let quoteFill = NSColor(hex: "#FFFFFF07")
    static let hairline = NSColor(hex: "#FFFFFF0F")
    static let hairlineStrong = NSColor(hex: "#FFFFFF1F")
    static let text = NSColor(hex: "#F5F5F7")
    static let body = NSColor(hex: "#E5E5EA")
    static let muted = NSColor(hex: "#A1A1AA")
    static let faint = NSColor(hex: "#7C7C84")
    static let subtle = NSColor(hex: "#5C5C62")
    static let inverted = NSColor(hex: "#111113")
    static let signal = NSColor(hex: "#30D158")
    static let signalOff = NSColor(hex: "#7C7C84")
    static let errorGlyph = NSColor(hex: "#FF6961")
    static let errorTint = NSColor(hex: "#FF696126")

    static let sidebarDefaultWidth: CGFloat = 236
    static let sidebarMinWidth: CGFloat = 200
    static let sidebarMaxWidth: CGFloat = 320
    static let defaultWindowSize = NSSize(width: 920, height: 720)
    static let minWindowSize = NSSize(width: 740, height: 540)
    static let maxWindowSize = NSSize(width: 1240, height: 1100)

    static func symbolImage(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
    }

    static func loadBrandMark() -> NSImage? {
        if let url = Bundle.main.url(forResource: "rc-mark", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        if let appIcon = NSApp.applicationIconImage {
            return appIcon
        }
        return nil
    }

    static func monospacedFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.monospacedSystemFont(ofSize: size, weight: weight)
    }

    static func tabularSystemFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
    }

    static func makeWindowBackdrop() -> NSVisualEffectView {
        let effect = NSVisualEffectView()
        effect.blendingMode = .behindWindow
        effect.material = .underWindowBackground
        effect.state = .followsWindowActiveState
        effect.appearance = NSAppearance(named: .darkAqua)
        effect.wantsLayer = true
        effect.layer?.backgroundColor = surface.withAlphaComponent(0.92).cgColor
        return effect
    }

    /// Creates a Liquid Glass surface on macOS 26+ (Tahoe / 27) with a crisp
    /// NSVisualEffectView fallback on macOS 14–15. Always place child controls
    /// inside the returned `contentView`, never directly on the container view.
    static func makeGlassSurface(cornerRadius: CGFloat, tintColor: NSColor? = nil) -> (container: NSView, contentView: NSView) {
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.style = .clear
            glass.cornerRadius = cornerRadius
            glass.tintColor = tintColor
            let content = NSView()
            content.wantsLayer = false
            glass.contentView = content
            return (glass, content)
        } else {
            let effect = NSVisualEffectView()
            effect.blendingMode = .withinWindow
            effect.material = .hudWindow
            effect.state = .active
            effect.appearance = NSAppearance(named: .darkAqua)
            effect.wantsLayer = true
            effect.layer?.cornerRadius = cornerRadius
            effect.layer?.cornerCurve = .continuous
            effect.layer?.masksToBounds = true
            effect.layer?.backgroundColor = (tintColor ?? elevated).cgColor
            effect.layer?.borderWidth = 1
            effect.layer?.borderColor = hairlineStrong.cgColor
            return (effect, effect)
        }
    }

    static func styleProminentGlassButton(_ button: NSButton, capsule: Bool = true) {
        if #available(macOS 26.0, *) {
            button.bezelStyle = .glass
            button.borderShape = capsule ? .capsule : .roundedRectangle
        } else {
            button.bezelStyle = .rounded
        }
        button.keyEquivalent = "\r"
        button.isBordered = true
    }

    static func styleSecondaryGlassButton(_ button: NSButton, capsule: Bool = true) {
        if #available(macOS 26.0, *) {
            button.bezelStyle = .glass
            button.borderShape = capsule ? .capsule : .roundedRectangle
        } else {
            button.bezelStyle = .rounded
        }
        button.isBordered = true
    }
}

final class RCSurfaceView: NSView {
    var fillColor: NSColor? {
        didSet { updateLayerAppearance() }
    }
    var strokeColor: NSColor? {
        didSet { updateLayerAppearance() }
    }
    var strokeWidth: CGFloat = 0 {
        didSet { updateLayerAppearance() }
    }
    var cornerRadius: CGFloat = 0 {
        didSet { updateLayerAppearance() }
    }
    var allowsWindowDrag: Bool = false

    override var mouseDownCanMoveWindow: Bool {
        allowsWindowDrag
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.cornerCurve = .continuous
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateLayerAppearance()
    }

    private func updateLayerAppearance() {
        wantsLayer = true
        layer?.backgroundColor = fillColor?.cgColor
        layer?.borderColor = strokeColor?.cgColor
        layer?.borderWidth = strokeWidth
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
    }
}

final class RCHoverIconButton: NSButton {
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private let hoverBackground: NSColor
    private let idleTint: NSColor
    private let hoverTint: NSColor

    init(
        symbolName: String,
        pointSize: CGFloat = 13.5,
        weight: NSFont.Weight = .medium,
        tooltip: String,
        accessibilityLabel: String,
        idleTint: NSColor = RCTheme.faint,
        hoverTint: NSColor = RCTheme.text,
        hoverBackground: NSColor = RCTheme.pill
    ) {
        self.idleTint = idleTint
        self.hoverTint = hoverTint
        self.hoverBackground = hoverBackground
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        image = RCTheme.symbolImage(symbolName, size: pointSize, weight: weight)
        imagePosition = .imageOnly
        contentTintColor = idleTint
        toolTip = tooltip
        setAccessibilityLabel(accessibilityLabel)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        guard isEnabled else { return }
        isHovered = true
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
        updateAppearance()
    }

    override var isEnabled: Bool {
        didSet { updateAppearance() }
    }

    private func updateAppearance() {
        let activeHover = isHovered && isEnabled
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.allowsImplicitAnimation = true
            contentTintColor = activeHover ? hoverTint : (isEnabled ? idleTint : RCTheme.subtle.withAlphaComponent(0.5))
            layer?.backgroundColor = activeHover ? hoverBackground.cgColor : NSColor.clear.cgColor
        }
    }
}

final class RCActivityBarView: NSView {
    private let trackLayer = CALayer()
    private let barLayer = CALayer()
    private var progressValue: CGFloat = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        trackLayer.backgroundColor = NSColor(hex: "#FFFFFF0A").cgColor
        barLayer.backgroundColor = RCTheme.signal.cgColor
        barLayer.cornerRadius = 1
        layer?.addSublayer(trackLayer)
        layer?.addSublayer(barLayer)
        alphaValue = 0
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.frame = bounds
        updateBarFrame()
        CATransaction.commit()
    }

    func setActive(_ active: Bool, progress: CGFloat = 0.08) {
        progressValue = max(0, min(1, progress))
        if active {
            if alphaValue < 1 {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.16
                    animator().alphaValue = 1
                }
            }
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.18)
            updateBarFrame()
            CATransaction.commit()
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                animator().alphaValue = 0
            }
        }
    }

    private func updateBarFrame() {
        let width = max(0, bounds.width * progressValue)
        barLayer.frame = CGRect(x: 0, y: 0, width: width, height: bounds.height)
    }
}
