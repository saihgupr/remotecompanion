import WidgetKit
import SwiftUI

struct RCButtonsEntry: TimelineEntry {
    let date: Date
    let slot: RCWidgetSlot
}

struct RCButtonsProvider: TimelineProvider {
    let slotNumber: Int

    func placeholder(in context: Context) -> RCButtonsEntry {
        RCButtonsEntry(date: Date(), slot: RCWidgetsSnapshot.placeholder.slot(number: 1))
    }

    func getSnapshot(in context: Context, completion: @escaping (RCButtonsEntry) -> Void) {
        let snapshot = context.isPreview ? RCWidgetsSnapshot.placeholder : RCWidgetsSnapshot.load()
        completion(RCButtonsEntry(date: Date(), slot: snapshot.slot(number: slotNumber)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RCButtonsEntry>) -> Void) {
        let slot = RCWidgetsSnapshot.load().slot(number: slotNumber)
        completion(Timeline(entries: [RCButtonsEntry(date: Date(), slot: slot)], policy: .never))
    }
}

struct RCButtonTileContent: View {
    let button: RCWidgetButton
    let tileStyle: String
    let compact: Bool
    let tight: Bool
    let wide: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: wide ? 16 : 14, style: .continuous)
        Group {
            if wide {
                wideBody
            } else if tileStyle == "badge" {
                badgeBody
            } else {
                neutralBody
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            shape
                .fill(Color.rcTileBackground())
                .overlay(
                    shape.strokeBorder(Color.rcTileBorder(), lineWidth: 0.75)
                )
        )
        .contentShape(shape)
    }

    // A name of several words takes two lines where there's room; one long word shrinks instead,
    // so it isn't broken in the middle
    private var labelLines: Int {
        !tight && button.label.contains(" ") ? 2 : 1
    }

    private var neutralBody: some View {
        let iconSize: CGFloat = tight ? 17 : (compact ? 20 : 22)
        let labelSize: CGFloat = tight ? 10 : (compact ? 10.5 : 11.5)
        return VStack(spacing: tight ? 3 : (compact ? 4 : 5)) {
            Image(systemName: button.icon)
                .font(.system(size: iconSize, weight: .medium))
                .foregroundColor(Color.rcGlyphTint(button.tint))
                .frame(height: tight ? 20 : (compact ? 24 : 28))
            Text(button.label)
                .font(.system(size: labelSize, weight: .medium))
                .foregroundColor(.primary)
                .multilineTextAlignment(.center)
                .lineLimit(labelLines)
                .minimumScaleFactor(0.5)
                .allowsTightening(true)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, tight || compact ? 3 : 5)
    }

    private var badgeBody: some View {
        let discSize: CGFloat = tight ? 22 : (compact ? 27 : 30)
        let iconSize: CGFloat = tight ? 11.5 : (compact ? 13.5 : 15)
        let labelSize: CGFloat = tight ? 10 : (compact ? 10.5 : 11.5)
        let padV: CGFloat = tight ? 5 : (compact ? 4.5 : 8)
        let padH: CGFloat = tight ? 6.5 : (compact ? 7 : 8)
        return VStack(spacing: tight || compact ? 3 : 5) {
            ZStack {
                Circle()
                    .fill(Color.rcTint(button.tint))
                    .frame(width: discSize, height: discSize)
                Image(systemName: button.icon)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundColor(Color.rcBadgeGlyph(button.tint))
            }
            Text(button.label)
                .font(.system(size: labelSize, weight: .semibold))
                .foregroundColor(.primary)
                .multilineTextAlignment(.center)
                .lineLimit(labelLines)
                .minimumScaleFactor(0.5)
                .allowsTightening(true)
        }
        .padding(.horizontal, padH)
        .padding(.vertical, padV)
    }

    private var wideBody: some View {
        let wellSize: CGFloat = tight ? 20 : (compact ? 24 : 30)
        let iconSize: CGFloat = tight ? 11 : (compact ? 12.5 : 15)
        let labelSize: CGFloat = tight ? 12.5 : (compact ? 13.5 : 14)
        let padV: CGFloat = tight ? 5 : (compact ? 7 : 8)
        let padH: CGFloat = tight ? 8 : (compact ? 10 : 12)
        return VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if tileStyle == "badge" {
                    Circle()
                        .fill(Color.rcTint(button.tint))
                    Image(systemName: button.icon)
                        .font(.system(size: iconSize, weight: .semibold))
                        .foregroundColor(Color.rcBadgeGlyph(button.tint))
                } else {
                    RoundedRectangle(cornerRadius: wellSize * 0.3, style: .continuous)
                        .fill(Color.rcWellBackground())
                    Image(systemName: button.icon)
                        .font(.system(size: iconSize, weight: .semibold))
                        .foregroundColor(Color.rcGlyphTint(button.tint))
                }
            }
            .frame(width: wellSize, height: wellSize)
            Spacer(minLength: 2)
            Text(button.label)
                .font(.system(size: labelSize, weight: .semibold))
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, padH)
        .padding(.vertical, padV)
    }
}

struct RCButtonTileView: View {
    let slotNumber: Int
    let button: RCWidgetButton
    let tileStyle: String
    let compact: Bool
    let tight: Bool
    let wide: Bool
    let usesLink: Bool

    var body: some View {
        if usesLink {
            Link(destination: RCWidgetURL.button(slot: slotNumber, buttonId: button.id)) {
                RCButtonTileContent(button: button, tileStyle: tileStyle, compact: compact, tight: tight, wide: wide)
            }
        } else {
            RCButtonTileContent(button: button, tileStyle: tileStyle, compact: compact, tight: tight, wide: wide)
        }
    }
}

struct RCButtonsEmptyView: View {
    let title: String

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.14))
                    .frame(width: 38, height: 38)
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.accentColor)
            }
            Text(title.isEmpty ? "RC Buttons" : title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.primary)
                .lineLimit(1)
            Text("Set up in RC › Settings › Widgets")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct RCButtonsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RCButtonsEntry

    private var maxButtons: Int {
        switch family {
        case .systemSmall: return 4
        case .systemMedium: return 4
        case .systemLarge: return 8
        default: return 8
        }
    }

    private var columnsCount: Int {
        return 2
    }

    private var showsHeader: Bool {
        if family == .systemSmall { return false }
        return entry.slot.showHeader && !entry.slot.title.isEmpty
    }

    var body: some View {
        let buttons = Array(entry.slot.buttons.prefix(maxButtons))
        Group {
            if buttons.isEmpty {
                RCButtonsEmptyView(title: entry.slot.title)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    if showsHeader {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.secondary)
                            Text(entry.slot.title)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 2)
                    }

                    let rows = family == .systemSmall
                        ? Int(ceil(Double(buttons.count) / Double(columnsCount)))
                        : ((family == .systemLarge) ? 4 : 2)
                    let compact = (family == .systemSmall) || (family == .systemMedium)
                    let tight = (family == .systemMedium && showsHeader)
                    let wide = (family == .systemMedium || family == .systemLarge)
                    VStack(spacing: 8) {
                        ForEach(0..<rows, id: \.self) { row in
                            HStack(spacing: 8) {
                                ForEach(0..<columnsCount, id: \.self) { col in
                                    let idx = row * columnsCount + col
                                    if idx < buttons.count {
                                        RCButtonTileView(slotNumber: entry.slot.slot, button: buttons[idx], tileStyle: entry.slot.tileStyle, compact: compact, tight: tight, wide: wide, usesLink: family != .systemSmall)
                                    } else {
                                        Color.clear
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(family == .systemSmall ? 10 : 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .rcWidgetBackground(Color.rcCanvasBackground())
        .widgetURL(buttons.isEmpty
            ? RCWidgetURL.openSettings
            : ((family == .systemSmall && buttons.count == 1)
                ? RCWidgetURL.button(slot: entry.slot.slot, buttonId: buttons[0].id)
                : nil))
    }
}

struct RCButtonsWidgetSlot1: Widget {
    let kind = RCWidgetConstants.buttonsKindPrefix + "1"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RCButtonsProvider(slotNumber: 1)) { entry in
            RCButtonsWidgetView(entry: entry)
        }
        .configurationDisplayName(RCWidgetsSnapshot.galleryName(slot: 1))
        .description("Run triggers, routines, or custom actions with one tap.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .rcWithoutSystemMargins()
    }
}

struct RCButtonsWidgetSlot2: Widget {
    let kind = RCWidgetConstants.buttonsKindPrefix + "2"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RCButtonsProvider(slotNumber: 2)) { entry in
            RCButtonsWidgetView(entry: entry)
        }
        .configurationDisplayName(RCWidgetsSnapshot.galleryName(slot: 2))
        .description("Second customizable RemoteCompanion button grid.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .rcWithoutSystemMargins()
    }
}

struct RCButtonsWidgetSlot3: Widget {
    let kind = RCWidgetConstants.buttonsKindPrefix + "3"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RCButtonsProvider(slotNumber: 3)) { entry in
            RCButtonsWidgetView(entry: entry)
        }
        .configurationDisplayName(RCWidgetsSnapshot.galleryName(slot: 3))
        .description("Third customizable RemoteCompanion button grid.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .rcWithoutSystemMargins()
    }
}

struct RCButtonsWidgetSlot4: Widget {
    let kind = RCWidgetConstants.buttonsKindPrefix + "4"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RCButtonsProvider(slotNumber: 4)) { entry in
            RCButtonsWidgetView(entry: entry)
        }
        .configurationDisplayName(RCWidgetsSnapshot.galleryName(slot: 4))
        .description("Fourth customizable RemoteCompanion button grid.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .rcWithoutSystemMargins()
    }
}
