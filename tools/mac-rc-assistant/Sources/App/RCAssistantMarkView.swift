import AppKit
import Foundation

/// Animated RC Assistant brand mark for the sidebar.
/// Twin counter-rotating comet rings with breathing radii around the centre dot,
/// matching the Web UI assistant icon, drawn on the dark circular badge.
final class RCAssistantMarkView: NSView {
    // Geometry and timings mirror the Web UI assistant icon (120 x 120 viewBox).
    private static let designSize: CGFloat = 120

    private static let outerRadiusMin: CGFloat = 39.5
    private static let outerRadiusMax: CGFloat = 44.5
    private static let outerStroke: CGFloat = 8.4
    private static let outerSweep: CGFloat = 0.24
    private static let outerSpin: TimeInterval = 9.2
    private static let outerBreath: TimeInterval = 11.6

    private static let innerRadiusMin: CGFloat = 23.5
    private static let innerRadiusMax: CGFloat = 27.5
    private static let innerStroke: CGFloat = 8.8
    private static let innerSweep: CGFloat = 0.20
    private static let innerSpin: TimeInterval = 6.8
    private static let innerBreath: TimeInterval = 9.2
    private static let innerBreathDelay: TimeInterval = 4.6

    private static let coreRadiusMin: CGFloat = 11.2
    private static let coreRadiusMax: CGFloat = 11.75
    private static let coreBreath: TimeInterval = 6.8

    private static let tileFill = NSColor(hex: "#303031").cgColor
    private static let tileStroke = NSColor(white: 1, alpha: 0.14).cgColor
    private static let outerTrack = NSColor(hex: "#535357").cgColor
    private static let innerTrack = NSColor(hex: "#47474b").cgColor
    private static let outerComet = NSColor(hex: "#fcfcfe").cgColor
    private static let innerComet = NSColor(hex: "#a6a7ac").cgColor
    private static let coreFill = NSColor(hex: "#e4e5e7").cgColor

    private var displayTimer: Timer?
    private var animationStart: TimeInterval = ProcessInfo.processInfo.systemUptime

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    deinit {
        displayTimer?.invalidate()
    }

    override var isOpaque: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            startAnimating()
        } else {
            stopAnimating()
        }
    }

    override func viewDidHide() {
        super.viewDidHide()
        stopAnimating()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        if window != nil { startAnimating() }
    }

    private var prefersReducedMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func startAnimating() {
        stopAnimating()
        animationStart = ProcessInfo.processInfo.systemUptime
        needsDisplay = true
        guard !prefersReducedMotion else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.needsDisplay = true
        }
        timer.tolerance = 0.01
        RunLoop.main.add(timer, forMode: .common)
        displayTimer = timer
    }

    private func stopAnimating() {
        displayTimer?.invalidate()
        displayTimer = nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let side = min(bounds.width, bounds.height)
        guard side > 0 else { return }

        let tileRect = bounds.insetBy(dx: 0.25, dy: 0.25)
        let corner = min(tileRect.width, tileRect.height) / 2
        let tilePath = CGPath(roundedRect: tileRect, cornerWidth: corner, cornerHeight: corner, transform: nil)
        ctx.addPath(tilePath)
        ctx.setFillColor(Self.tileFill)
        ctx.fillPath()
        ctx.addPath(tilePath)
        ctx.setStrokeColor(Self.tileStroke)
        ctx.setLineWidth(0.5)
        ctx.strokePath()

        let scale = side / Self.designSize
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let elapsed = prefersReducedMotion ? 0 : ProcessInfo.processInfo.systemUptime - animationStart

        let outerRadius = Self.outerRadiusMin + (Self.outerRadiusMax - Self.outerRadiusMin) * breath(elapsed, period: Self.outerBreath)
        let innerRadius = Self.innerRadiusMin + (Self.innerRadiusMax - Self.innerRadiusMin) * breath(elapsed, period: Self.innerBreath, delay: Self.innerBreathDelay)
        let coreRadius = Self.coreRadiusMin + (Self.coreRadiusMax - Self.coreRadiusMin) * breath(elapsed, period: Self.coreBreath)

        let topAngle = CGFloat.pi / 2
        let outerSpan = 2 * CGFloat.pi * Self.outerSweep
        let innerSpan = 2 * CGFloat.pi * Self.innerSweep
        let outerCenter = topAngle - outerSpan / 2 - 2 * CGFloat.pi * cycle(elapsed, Self.outerSpin)
        let innerCenter = topAngle - innerSpan / 2 + 2 * CGFloat.pi * cycle(elapsed, Self.innerSpin)

        strokeCircle(ctx, center: center, radius: outerRadius * scale, width: Self.outerStroke * scale, color: Self.outerTrack)
        strokeCircle(ctx, center: center, radius: innerRadius * scale, width: Self.innerStroke * scale, color: Self.innerTrack)
        strokeArc(ctx, center: center, radius: outerRadius * scale, width: Self.outerStroke * scale, color: Self.outerComet, from: outerCenter - outerSpan / 2, to: outerCenter + outerSpan / 2)
        strokeArc(ctx, center: center, radius: innerRadius * scale, width: Self.innerStroke * scale, color: Self.innerComet, from: innerCenter - innerSpan / 2, to: innerCenter + innerSpan / 2)

        let coreRect = CGRect(x: center.x - coreRadius * scale, y: center.y - coreRadius * scale, width: 2 * coreRadius * scale, height: 2 * coreRadius * scale)
        ctx.setFillColor(Self.coreFill)
        ctx.fillEllipse(in: coreRect)
    }

    private func cycle(_ time: TimeInterval, _ period: TimeInterval) -> CGFloat {
        let value = (time / period).truncatingRemainder(dividingBy: 1)
        return CGFloat(value < 0 ? value + 1 : value)
    }

    private func breath(_ time: TimeInterval, period: TimeInterval, delay: TimeInterval = 0) -> CGFloat {
        let total = period * 2
        var progress = ((time + delay).truncatingRemainder(dividingBy: total)) / total
        if progress < 0 { progress += 1 }
        let triangle = progress < 0.5 ? progress * 2 : (1 - progress) * 2
        let t = CGFloat(triangle)
        return t * t * (3 - 2 * t)
    }

    private func strokeCircle(_ ctx: CGContext, center: CGPoint, radius: CGFloat, width: CGFloat, color: CGColor) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
        ctx.strokeEllipse(in: rect)
        ctx.restoreGState()
    }

    private func strokeArc(_ ctx: CGContext, center: CGPoint, radius: CGFloat, width: CGFloat, color: CGColor, from start: CGFloat, to end: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()
    }
}
