import WidgetKit
import SwiftUI

struct RCButtonsEntry: TimelineEntry {
    let date: Date
    let slot: RCWidgetSlot
}

struct RCButtonsProvider: TimelineProvider {
    let slotNumber: Int

    func placeholder(in context: Context) -> RCButtonsEntry {
        RCButtonsEntry(date: Date(), slot: RCWidgetsSnapshot.current(slot: slotNumber))
    }

    func getSnapshot(in context: Context, completion: @escaping (RCButtonsEntry) -> Void) {
        // Also on the Add Widget screen, so its widgets can be told apart
        completion(RCButtonsEntry(date: Date(), slot: RCWidgetsSnapshot.current(slot: slotNumber)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RCButtonsEntry>) -> Void) {
        let slot = RCWidgetsSnapshot.current(slot: slotNumber)
        completion(Timeline(entries: [RCButtonsEntry(date: Date(), slot: slot)], policy: .never))
    }
}

// A button's icon: a symbol, or one of RC's drawings (RCTriggerIcons), which fills `side`
struct RCButtonIcon: View {
    let name: String
    let size: CGFloat
    let weight: Font.Weight
    let side: CGFloat

    var body: some View {
        if let drawing = RCDrawnIconNamed(name, side / 1.45) {
            Image(uiImage: drawing)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: side, height: side)
        } else {
            Image(systemName: name)
                .font(.system(size: size, weight: weight))
        }
    }
}

// How a button is drawn at the size its grid gives it (as in RCWidgetCanvasView). Worked out for the
// smallest iPhone's widgets, so every iPhone, and the preview in Settings, looks the same.
struct RCTileLayout {
    let compact: Bool
    let tight: Bool
    let wide: Bool
    let iconLeft: Bool
    let showNames: Bool
    let side: CGFloat
    let width: CGFloat
    let height: CGFloat
    let names: Bool     // Show Names, whatever the room
    let leftIcon: Bool  // for a value, which needs less room beside its icon

    init(slot: RCWidgetSlot, family: WidgetFamily, columns: Int, rows: Int, header: Bool) {
        let small = family == .systemSmall, large = family == .systemLarge
        let margin: CGFloat = small ? 10 : 12
        let width = ((small ? 155 : 326) - margin * 2 - 8 * CGFloat(columns - 1)) / CGFloat(columns)
        let height = ((large ? 345 : 155) - margin * 2 - (header ? 24 : 0) - 8 * CGFloat(rows - 1)) / CGFloat(rows)
        compact = !large || height < 66
        tight = height < 54
        wide = width >= 90
        // A low button only has room for the name beside the icon, and a small one for no name
        let low = height < 48
        iconLeft = width >= 120 && (slot.iconLeft || low)
        showNames = slot.showNames && (iconLeft || (!low && width >= 50))
        side = min(width, height)
        self.width = width
        self.height = height
        names = slot.showNames
        leftIcon = width >= 120 && (slot.iconLeft || low)
    }
}

struct RCButtonTileContent: View {
    let button: RCWidgetButton
    let tileStyle: String
    let layout: RCTileLayout

    private var compact: Bool { layout.compact }
    private var tight: Bool { layout.tight }
    private var wide: Bool { layout.wide }
    private var iconLeft: Bool { layout.iconLeft }
    private var showNames: Bool { layout.showNames }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: wide ? 16 : 14, style: .continuous)
        Group {
            if let value = button.value {
                valueBody(value)
            } else if !showNames {
                iconOnlyBody
            } else if wide && iconLeft {
                wideLeftBody
            } else if wide {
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

    // A value, with its name small beside or under it, or over it when the icon is at the left (as in
    // RCWidgetTile)
    @ViewBuilder private func valueBody(_ value: String) -> some View {
        if wide && layout.leftIcon {
            HStack(spacing: 8) {
                valueIcon(side: min(36, layout.height - 12))
                VStack(alignment: .leading, spacing: 1) {
                    if layout.names && layout.height >= 40 { valueName(size: 11.5) }
                    valueText(value, size: 16)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
        } else if wide {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    valueIcon(side: min(24, layout.height * 0.42))
                    if layout.names { valueName(size: 11.5) }
                }
                Spacer(minLength: 0)
                valueText(value, size: min(20, layout.height * 0.32))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, layout.height < 54 ? 5 : 7)
        } else {
            VStack(spacing: 2) {
                if layout.height >= 40 { valueIcon(side: min(22, layout.height * 0.4)) }
                valueText(value, size: 14)
                if layout.names && layout.height >= 62 { valueName(size: 10) }
            }
            .padding(.horizontal, 4)
        }
    }

    private func valueIcon(side: CGFloat) -> some View {
        well(size: side, iconSize: side * 0.52, side: side * 0.68)
    }

    private func valueText(_ value: String, size: CGFloat) -> some View {
        Text(value)
            .font(Font.system(size: size, weight: .semibold).monospacedDigit())
            .foregroundColor(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private func valueName(size: CGFloat) -> some View {
        Text(button.label)
            .font(.system(size: size, weight: .medium))
            .foregroundColor(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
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
            RCButtonIcon(name: button.icon, size: iconSize, weight: .medium, side: tight ? 20 : (compact ? 24 : 28))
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
                RCButtonIcon(name: button.icon, size: iconSize, weight: .semibold, side: tight ? 15 : (compact ? 18 : 20))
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

    // Without a background the icon takes its place, a little larger
    private func well(size: CGFloat, iconSize: CGFloat, side: CGFloat) -> some View {
        ZStack {
            if tileStyle == "badge" {
                Circle()
                    .fill(Color.rcTint(button.tint))
                RCButtonIcon(name: button.icon, size: iconSize, weight: .semibold, side: side)
                    .foregroundColor(Color.rcBadgeGlyph(button.tint))
            } else if tileStyle == "plain" || !wide {
                RCButtonIcon(name: button.icon, size: iconSize * 1.35, weight: .semibold, side: side * 1.35)
                    .foregroundColor(Color.rcGlyphTint(button.tint))
            } else {
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(Color.rcWellBackground())
                RCButtonIcon(name: button.icon, size: iconSize, weight: .semibold, side: side)
                    .foregroundColor(Color.rcGlyphTint(button.tint))
            }
        }
        // Above the name, a plain icon lines up with it
        .frame(width: size, height: size, alignment: tileStyle == "plain" && !iconLeft && showNames ? .leading : .center)
    }

    // In the middle of the tile. Neutral icons have no background on small widgets, as with their names.
    private var iconOnlyBody: some View {
        let full: CGFloat = tight ? 36 : (compact ? 44 : 48)
        let size = min(full, layout.side - 8)
        return well(size: size, iconSize: (tight ? 20 : (compact ? 24 : 27)) * size / full, side: (tight ? 24 : (compact ? 29 : 32)) * size / full)
            .accessibilityElement()
            .accessibilityLabel(Text(button.label))
    }

    // The icon beside the name, which leaves room for a larger one
    private var wideLeftBody: some View {
        let full: CGFloat = tight ? 32 : (compact ? 36 : 40)
        let size = min(full, layout.side - 8)
        return HStack(spacing: 8) {
            well(size: size, iconSize: (tight ? 17 : (compact ? 19 : 21)) * size / full, side: (tight ? 21 : (compact ? 24 : 27)) * size / full)
            Text(button.label)
                .font(.system(size: tight ? 12.5 : (compact ? 13.5 : 14), weight: .semibold))
                .foregroundColor(.primary)
                .lineLimit(button.label.contains(" ") && layout.side >= 40 ? 2 : 1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, tight ? 8 : 10)
    }

    private var wideBody: some View {
        let wellSize: CGFloat = tight ? 20 : (compact ? 24 : 30)
        let iconSize: CGFloat = tight ? 11 : (compact ? 12.5 : 15)
        let labelSize: CGFloat = tight ? 12.5 : (compact ? 13.5 : 14)
        let padV: CGFloat = tight ? 5 : (compact ? 7 : 8)
        let padH: CGFloat = tight ? 8 : (compact ? 10 : 12)
        return VStack(alignment: .leading, spacing: 0) {
            well(size: wellSize, iconSize: iconSize, side: tight ? 13 : (compact ? 16 : 20))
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

// A pressed link fades with its icon and name. Where the tap effect shows the press, it doesn't.
struct RCSteadyLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

struct RCButtonTileView: View {
    let slotNumber: Int
    let button: RCWidgetButton
    let tileStyle: String
    let layout: RCTileLayout
    let usesLink: Bool
    let tapEffect: Bool

    var body: some View {
        if usesLink && tapEffect {
            link.buttonStyle(RCSteadyLinkStyle())
        } else if usesLink {
            link
        } else {
            RCButtonTileContent(button: button, tileStyle: tileStyle, layout: layout)
        }
    }

    private var link: some View {
        Link(destination: RCWidgetURL.button(slot: slotNumber, buttonId: button.id)) {
            RCButtonTileContent(button: button, tileStyle: tileStyle, layout: layout)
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
            Text(title)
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

    private var size: Int {
        family == .systemSmall ? 0 : (family == .systemMedium ? 1 : 2)
    }

    private var columnsCount: Int { entry.slot.columns[size] }

    // A small widget whose rows were never set has as many as it needs, up to two
    private func rowsCount(for count: Int) -> Int {
        let rows = entry.slot.rows[size]
        return rows > 0 ? rows : min(2, max(1, (count + columnsCount - 1) / columnsCount))
    }

    private var showsHeader: Bool {
        if family == .systemSmall { return false }
        return entry.slot.showHeader && !entry.slot.title.isEmpty
    }

    var body: some View {
        let buttons = Array(entry.slot.buttons.prefix(columnsCount * rowsCount(for: Int(Int16.max))))
        Group {
            if buttons.isEmpty {
                RCButtonsEmptyView(title: RCWidgetsSnapshot.galleryName(slot: entry.slot.slot))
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

                    let rows = rowsCount(for: buttons.count)
                    let layout = RCTileLayout(slot: entry.slot, family: family, columns: columnsCount, rows: rows, header: showsHeader)
                    VStack(spacing: 8) {
                        ForEach(0..<rows, id: \.self) { row in
                            HStack(spacing: 8) {
                                ForEach(0..<columnsCount, id: \.self) { col in
                                    let idx = row * columnsCount + col
                                    if idx < buttons.count {
                                        RCButtonTileView(slotNumber: entry.slot.slot, button: buttons[idx], tileStyle: entry.slot.tileStyle, layout: layout, usesLink: family != .systemSmall, tapEffect: entry.slot.tapEffect)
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

// iOS needs every widget declared when the app is built. The ones not added in Settings > Widgets stay
// hidden (RCWidgetsSnapshot.families). As many as RCWidgetSlotCount, and listed in RCWidgetBundle.
protocol RCButtonsSlotWidget: Widget {
    static var number: Int { get }
}

extension RCButtonsSlotWidget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: RCWidgetConstants.buttonsKindPrefix + String(Self.number), provider: RCButtonsProvider(slotNumber: Self.number)) { entry in
            RCButtonsWidgetView(entry: entry)
        }
        .configurationDisplayName(RCWidgetsSnapshot.galleryName(slot: Self.number))
        .description("Run triggers, routines, or custom actions with one tap. Set up in RC › Settings › Widgets.")
        .supportedFamilies(RCWidgetsSnapshot.families(slot: Self.number))
        .rcWithoutSystemMargins()
    }
}

struct RCButtonsWidgetSlot1: RCButtonsSlotWidget { static let number = 1 }
struct RCButtonsWidgetSlot2: RCButtonsSlotWidget { static let number = 2 }
struct RCButtonsWidgetSlot3: RCButtonsSlotWidget { static let number = 3 }
struct RCButtonsWidgetSlot4: RCButtonsSlotWidget { static let number = 4 }
struct RCButtonsWidgetSlot5: RCButtonsSlotWidget { static let number = 5 }
struct RCButtonsWidgetSlot6: RCButtonsSlotWidget { static let number = 6 }
struct RCButtonsWidgetSlot7: RCButtonsSlotWidget { static let number = 7 }
struct RCButtonsWidgetSlot8: RCButtonsSlotWidget { static let number = 8 }
struct RCButtonsWidgetSlot9: RCButtonsSlotWidget { static let number = 9 }
struct RCButtonsWidgetSlot10: RCButtonsSlotWidget { static let number = 10 }
struct RCButtonsWidgetSlot11: RCButtonsSlotWidget { static let number = 11 }
struct RCButtonsWidgetSlot12: RCButtonsSlotWidget { static let number = 12 }
struct RCButtonsWidgetSlot13: RCButtonsSlotWidget { static let number = 13 }
struct RCButtonsWidgetSlot14: RCButtonsSlotWidget { static let number = 14 }
struct RCButtonsWidgetSlot15: RCButtonsSlotWidget { static let number = 15 }
struct RCButtonsWidgetSlot16: RCButtonsSlotWidget { static let number = 16 }
struct RCButtonsWidgetSlot17: RCButtonsSlotWidget { static let number = 17 }
struct RCButtonsWidgetSlot18: RCButtonsSlotWidget { static let number = 18 }
struct RCButtonsWidgetSlot19: RCButtonsSlotWidget { static let number = 19 }
struct RCButtonsWidgetSlot20: RCButtonsSlotWidget { static let number = 20 }
