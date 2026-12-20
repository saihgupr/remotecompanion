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
    let compact: Bool

    var body: some View {
        let tint = Color.rcTint(button.tint)
        VStack(spacing: compact ? 4 : 6) {
            Image(systemName: button.icon)
                .font(.system(size: compact ? 18 : 20, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: compact ? 28 : 34, height: compact ? 28 : 34)
            Text(button.label)
                .font(.system(size: compact ? 11 : 11.5, weight: .medium))
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 4)
        .padding(.vertical, compact ? 4 : 6)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(tint.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(tint.opacity(0.22), lineWidth: 0.75)
                )
        )
    }
}

struct RCButtonTileView: View {
    let slotNumber: Int
    let button: RCWidgetButton
    let compact: Bool
    let usesLink: Bool

    var body: some View {
        if usesLink {
            Link(destination: RCWidgetURL.button(slot: slotNumber, buttonId: button.id)) {
                RCButtonTileContent(button: button, compact: compact)
            }
        } else {
            RCButtonTileContent(button: button, compact: compact)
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
        case .systemMedium: return 8
        case .systemLarge: return 16
        default: return 8
        }
    }

    private var columnsCount: Int {
        switch family {
        case .systemSmall: return 2
        default: return 4
        }
    }

    private var showsHeader: Bool {
        if family == .systemSmall { return false }
        return entry.slot.showHeader && !entry.slot.title.isEmpty
    }

    var body: some View {
        let buttons = Array(entry.slot.buttons.prefix(maxButtons))
        ZStack {
            Color(UIColor.secondarySystemGroupedBackground)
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

                    let compact = (family == .systemSmall) || (family == .systemMedium && buttons.count > 4) || (family == .systemLarge && buttons.count > 12)
                    let rows = Int(ceil(Double(buttons.count) / Double(columnsCount)))
                    VStack(spacing: 8) {
                        ForEach(0..<rows, id: \.self) { row in
                            HStack(spacing: 8) {
                                ForEach(0..<columnsCount, id: \.self) { col in
                                    let idx = row * columnsCount + col
                                    if idx < buttons.count {
                                        RCButtonTileView(slotNumber: entry.slot.slot, button: buttons[idx], compact: compact, usesLink: family != .systemSmall)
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
        .configurationDisplayName("RC Buttons")
        .description("Run triggers, routines, or custom actions with one tap.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct RCButtonsWidgetSlot2: Widget {
    let kind = RCWidgetConstants.buttonsKindPrefix + "2"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RCButtonsProvider(slotNumber: 2)) { entry in
            RCButtonsWidgetView(entry: entry)
        }
        .configurationDisplayName("RC Buttons 2")
        .description("Second customizable RemoteCompanion button grid.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct RCButtonsWidgetSlot3: Widget {
    let kind = RCWidgetConstants.buttonsKindPrefix + "3"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RCButtonsProvider(slotNumber: 3)) { entry in
            RCButtonsWidgetView(entry: entry)
        }
        .configurationDisplayName("RC Buttons 3")
        .description("Third customizable RemoteCompanion button grid.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct RCButtonsWidgetSlot4: Widget {
    let kind = RCWidgetConstants.buttonsKindPrefix + "4"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RCButtonsProvider(slotNumber: 4)) { entry in
            RCButtonsWidgetView(entry: entry)
        }
        .configurationDisplayName("RC Buttons 4")
        .description("Fourth customizable RemoteCompanion button grid.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
