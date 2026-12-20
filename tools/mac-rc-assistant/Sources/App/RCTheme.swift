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

    static func dynamic(light: String, dark: String) -> NSColor {
        let lightColor = NSColor(hex: light)
        let darkColor = NSColor(hex: dark)
        return NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? darkColor : lightColor
        }
    }

    /// Returns a dynamic color that applies `alpha` when resolved, avoiding the
    /// static freeze caused by calling `withAlphaComponent(_:)` on a dynamic color.
    func dynamicWithAlpha(_ alpha: CGFloat) -> NSColor {
        let base = self
        return NSColor(name: nil) { appearance in
            var resolved: NSColor = base
            appearance.performAsCurrentDrawingAppearance {
                resolved = base.usingColorSpace(.sRGB) ?? base
            }
            return resolved.withAlphaComponent(alpha)
        }
    }

    func cgColor(in appearance: NSAppearance) -> CGColor {
        var resolved = CGColor.clear
        appearance.performAsCurrentDrawingAppearance {
            resolved = self.cgColor
        }
        return resolved
    }
}

enum RCTheme {
    // Adaptive monochrome graphite palette
    static let surface = NSColor.dynamic(light: "#F5F5F7EC", dark: "#141416EC")
    static let surfaceSolid = NSColor.dynamic(light: "#F5F5F7", dark: "#141416")
    static let backdropFill = NSColor.dynamic(light: "#F5F5F7EB", dark: "#141416EB")
    static let sidebar = NSColor.dynamic(light: "#EAEAECE8", dark: "#0F0F11E8")
    static let sidebarFallback = NSColor.dynamic(light: "#EAEAECA6", dark: "#0F0F11A6")
    static let elevated = NSColor.dynamic(light: "#FFFFFF", dark: "#1C1C20")
    static let composerTint = NSColor.dynamic(light: "#FFFFFFA8", dark: "#0A0A0C90")
    static let composerGlassFill = NSColor.dynamic(light: "#FFFFFFC8", dark: "#1C1C20B0")
    static let composerBorder = NSColor.dynamic(light: "#00000018", dark: "#FFFFFF38")
    static let pill = NSColor.dynamic(light: "#00000012", dark: "#FFFFFF14")
    static let pillHover = NSColor.dynamic(light: "#0000001C", dark: "#FFFFFF1E")
    static let pillBorder = NSColor.dynamic(light: "#0000001C", dark: "#FFFFFF24")
    static let rowHover = NSColor.dynamic(light: "#0000000B", dark: "#FFFFFF0C")
    static let selection = NSColor.dynamic(light: "#00000024", dark: "#FFFFFF38")
    static let card = NSColor.dynamic(light: "#00000009", dark: "#FFFFFF0B")
    static let cardStrong = NSColor.dynamic(light: "#00000010", dark: "#FFFFFF10")
    static let quoteFill = NSColor.dynamic(light: "#00000007", dark: "#FFFFFF07")
    static let quoteBar = NSColor.dynamic(light: "#00000047", dark: "#FFFFFFE6")
    static let codePillStroke = NSColor.dynamic(light: "#0000001C", dark: "#FFFFFF24")
    static let settingsCardFill = NSColor.dynamic(light: "#FFFFFFCC", dark: "#FFFFFF0D")
    static let settingsCardStroke = NSColor.dynamic(light: "#0000001A", dark: "#FFFFFF24")
    static let settingsInputFill = NSColor.dynamic(light: "#FFFFFF", dark: "#00000047")
    static let activityTrack = NSColor.dynamic(light: "#0000000E", dark: "#FFFFFF0A")
    static let hairline = NSColor.dynamic(light: "#00000014", dark: "#FFFFFF0F")
    static let hairlineStrong = NSColor.dynamic(light: "#00000024", dark: "#FFFFFF1F")
    static let text = NSColor.dynamic(light: "#111113", dark: "#F5F5F7")
    static let body = NSColor.dynamic(light: "#1C1C1E", dark: "#E5E5EA")
    static let muted = NSColor.dynamic(light: "#52525B", dark: "#A1A1AA")
    static let faint = NSColor.dynamic(light: "#6E6E77", dark: "#7C7C84")
    static let subtle = NSColor.dynamic(light: "#86868B", dark: "#5C5C62")
    static let disabledTint = subtle.dynamicWithAlpha(0.5)
    static let inverted = NSColor.dynamic(light: "#F5F5F7", dark: "#111113")
    static let sendHover = NSColor.dynamic(light: "#000000", dark: "#FFFFFF")
    static let signal = NSColor.dynamic(light: "#1F9D45", dark: "#30D158")
    static let signalOff = NSColor.dynamic(light: "#6E6E77", dark: "#7C7C84")
    static let errorGlyph = NSColor.dynamic(light: "#D70015", dark: "#FF6961")
    static let errorTint = NSColor.dynamic(light: "#D7001518", dark: "#FF696126")
    static let errorQuoteFill = NSColor.dynamic(light: "#D7001512", dark: "#FF696114")
    static let errorQuoteBar = NSColor.dynamic(light: "#D70015B3", dark: "#FF6961A6")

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
        let effect = RCAdaptiveVisualEffectView()
        effect.blendingMode = .behindWindow
        effect.material = .underWindowBackground
        effect.state = .followsWindowActiveState
        effect.wantsLayer = true
        effect.layerFillColor = backdropFill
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
            let effect = RCAdaptiveVisualEffectView()
            effect.blendingMode = .withinWindow
            effect.material = .hudWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = cornerRadius
            effect.layer?.cornerCurve = .continuous
            effect.layer?.masksToBounds = true
            effect.layer?.borderWidth = 1
            effect.layerFillColor = tintColor ?? elevated
            effect.layerBorderColor = hairlineStrong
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

private final class RCAdaptiveVisualEffectView: NSVisualEffectView {
    var layerFillColor: NSColor? {
        didSet { updateLayerColors() }
    }
    var layerBorderColor: NSColor? {
        didSet { updateLayerColors() }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateLayerColors()
    }

    private func updateLayerColors() {
        wantsLayer = true
        let appearance = effectiveAppearance
        layer?.backgroundColor = layerFillColor?.cgColor(in: appearance)
        layer?.borderColor = layerBorderColor?.cgColor(in: appearance)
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
        let appearance = effectiveAppearance
        layer?.backgroundColor = fillColor?.cgColor(in: appearance)
        layer?.borderColor = strokeColor?.cgColor(in: appearance)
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

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    override var isEnabled: Bool {
        didSet { updateAppearance() }
    }

    private func updateAppearance() {
        let activeHover = isHovered && isEnabled
        let bgColor = activeHover ? hoverBackground.cgColor(in: effectiveAppearance) : NSColor.clear.cgColor
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.allowsImplicitAnimation = true
            contentTintColor = activeHover ? hoverTint : (isEnabled ? idleTint : RCTheme.disabledTint)
            layer?.backgroundColor = bgColor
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
        barLayer.cornerRadius = 1
        layer?.addSublayer(trackLayer)
        layer?.addSublayer(barLayer)
        alphaValue = 0
        updateLayerColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateLayerColors()
    }

    private func updateLayerColors() {
        let appearance = effectiveAppearance
        trackLayer.backgroundColor = RCTheme.activityTrack.cgColor(in: appearance)
        barLayer.backgroundColor = RCTheme.signal.cgColor(in: appearance)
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
