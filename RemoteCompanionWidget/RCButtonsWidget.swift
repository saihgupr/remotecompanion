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
    let roomForName: Bool
    let side: CGFloat
    let width: CGFloat
    let height: CGFloat
    let names: Bool     // Show Names, whatever the room
    let leftIcon: Bool  // for a value, which needs less room beside its icon

    init(slot: RCWidgetSlot, family: WidgetFamily, row: Bool, columns: Int, rows: Int, header: Bool, cell: RCWidgetCell) {
        let small = family == .systemSmall, large = family == .systemLarge
        let margin: CGFloat = row ? 6 : (small ? 10 : 12)
        let width = ((small ? 155 : 326) - margin * 2 + 8) / CGFloat(columns) * CGFloat(cell.columns) - 8
        let height = ((row ? 60 : (large ? 345 : 155)) - margin * 2 - (header ? 24 : 0) + 8) / CGFloat(rows) * CGFloat(cell.rows) - 8
        compact = !large || height < 66
        tight = height < 54
        wide = width >= 90
        // A low button only has room for the name beside the icon, and a small one for no name
        let low = height < 48
        iconLeft = width >= 120 && (slot.iconLeft || low)
        roomForName = iconLeft || (!low && width >= 50)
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
    // Its own Show Name, or else the widget's Show Names
    private var named: Bool { button.hideName.map { !$0 } ?? layout.names }
    private var showNames: Bool { layout.roomForName && named }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: wide ? 16 : 14, style: .continuous)
        Group {
            if let value = button.value {
                valueBody(value, name: named)
            } else if button.iconStyle != nil {
                // Its name, even if names are hidden: it would be empty
                valueBody(button.label, name: false)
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
        .overlay(cornerIcon, alignment: .topTrailing)
        .background(
            shape
                .fill(Color.rcTileBackground())
                .overlay(
                    shape.strokeBorder(Color.rcTileBorder(), lineWidth: 0.75)
                )
        )
        .contentShape(shape)
    }

    private var corner: Bool { button.iconStyle == "corner" }

    // The button's Icon Size, as far as there's room: base is the icon at 100%, which never gets smaller
    // for that. All the room when it fits the button, unless it's in the corner (as iconZoom in RCWidgetTile).
    private func zoom(_ base: CGFloat, room: CGFloat) -> CGFloat {
        if button.iconFit == true && button.iconStyle == nil { return max(room / base, 1) }
        let scale = CGFloat(button.iconScale ?? 100) / 100
        return max(min(scale, room / base), min(scale, 1))
    }

    private var cornerSide: CGFloat {
        let base: CGFloat = wide ? 11 : 10
        return base * zoom(base, room: layout.side * 0.4)
    }

    // The part of a line it takes, or half of what's above and below
    private var cornerRoom: CGFloat { cornerSide + (wide ? 3 : 6) }

    private func nameHeight(_ size: CGFloat) -> CGFloat { size * 1.2 * CGFloat(labelLines) }

    @ViewBuilder private var cornerIcon: some View {
        if corner {
            let side = cornerSide
            RCButtonIcon(name: button.icon, size: side * 0.85, weight: .semibold, side: side)
                .foregroundColor(Color.rcGlyphTint(button.tint))
                .frame(width: side, height: side)
                .padding(.top, wide ? 6 : 5)
                .padding(.trailing, wide ? 7 : 6)
        }
    }

    // A value, with its name small beside or under it, or over it when the icon is at the left or not
    // there (as in RCWidgetTile). A button without its normal icon has its name as the value.
    @ViewBuilder private func valueBody(_ value: String, name: Bool) -> some View {
        let hidden = button.iconStyle != nil, isName = button.value == nil
        if wide && (layout.leftIcon || hidden) {
            let base = min(36, layout.height - 12), named = name && layout.height >= 40
            let side = base * zoom(base, room: min(layout.height - 12, layout.width * 0.5))
            let clear: CGFloat = corner ? cornerRoom : 0 // the first line stays clear of an icon in the corner
            HStack(spacing: 8) {
                if !hidden { valueIcon(side: side) }
                VStack(alignment: .leading, spacing: 1) {
                    if named { valueName(size: 11.5).padding(.trailing, clear) }
                    valueText(value, size: isName ? 14 : 16, width: layout.width - 20 - (hidden ? 0 : side + 8) - (named ? 0 : clear), height: layout.height - 8 - (named ? 15 : 0))
                        .padding(.trailing, named ? 0 : clear)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
        } else if wide {
            let base = min(24, layout.height * 0.42), padV: CGFloat = layout.height < 54 ? 5 : 7
            let side = base * zoom(base, room: min(layout.width - 20, layout.height - padV * 2 - 2 - min(20, layout.height * 0.32) * 1.2))
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    valueIcon(side: side)
                    if name { valueName(size: 11.5) }
                }
                Spacer(minLength: 0)
                valueText(value, size: min(20, layout.height * 0.32), width: layout.width - 20, height: layout.height - padV * 2 - side)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, padV)
        } else {
            let base = min(22, layout.height * 0.4), shown = !hidden && layout.height >= 40, named = name && layout.height >= 62
            let side = base * zoom(base, room: min(layout.width - 8, layout.height - 25 - (named ? 14 : 0)))
            VStack(spacing: 2) {
                if shown { valueIcon(side: side) }
                valueText(value, size: isName ? 12 : 14, width: layout.width - 8, height: layout.height - (corner ? cornerRoom * 2 : 6) - (shown ? side + 2 : 0) - (named ? 14 : 0))
                if named { valueName(size: 10) }
            }
            .padding(.horizontal, 4)
        }
    }

    private func valueIcon(side: CGFloat) -> some View {
        well(size: side, iconSize: side * 0.52, side: side * 0.68)
    }

    // One that's too long for a line takes those there's room for, a little smaller
    private func valueText(_ value: String, size: CGFloat, width: CGFloat, height: CGFloat) -> some View {
        let (points, lines) = valueFit(value, size: size, width: width, height: height)
        return Text(value)
            .font(Font.system(size: points, weight: .semibold).monospacedDigit())
            .foregroundColor(.primary)
            .multilineTextAlignment(wide ? .leading : .center)
            .lineLimit(lines)
            .minimumScaleFactor(0.6)
    }

    // The size and lines of a value: smaller until all of it fits, as long as it can be read
    private func valueFit(_ value: String, size: CGFloat, width: CGFloat, height: CGFloat) -> (CGFloat, Int) {
        let text = value as NSString
        let oneLine: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)]
        var fit: (CGFloat, Int) = (size, 1)
        if !value.contains(" ") || text.size(withAttributes: oneLine).width <= width { return fit }
        for points in stride(from: min(size.rounded(.down), wide ? 14 : 12), through: 10, by: -1) {
            let font = UIFont.monospacedDigitSystemFont(ofSize: points, weight: .semibold)
            let lines = min(4, Int(height / font.lineHeight))
            if lines < 2 { continue }
            fit = (points, lines)
            let needed = text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil).height
            if needed <= CGFloat(lines) * font.lineHeight + 1 { break }
        }
        return fit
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
        let labelSize: CGFloat = tight ? 10 : (compact ? 10.5 : 11.5)
        let base: CGFloat = tight ? 20 : (compact ? 24 : 28)
        let scale = zoom(base, room: min((layout.width - 8) / 1.25, layout.height - nameHeight(labelSize) - (tight ? 9 : (compact ? 10 : 15))))
        let iconSize = (tight ? 17 : (compact ? 20 : 22)) * scale
        return VStack(spacing: tight ? 3 : (compact ? 4 : 5)) {
            RCButtonIcon(name: button.icon, size: iconSize, weight: .medium, side: base * scale)
                .foregroundColor(Color.rcGlyphTint(button.tint))
                .frame(height: base * scale)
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
        let labelSize: CGFloat = tight ? 10 : (compact ? 10.5 : 11.5)
        let base: CGFloat = tight ? 22 : (compact ? 27 : 30)
        let scale = zoom(base, room: min(layout.width - 14, layout.height - nameHeight(labelSize) - (tight ? 13 : (compact ? 12 : 21))))
        let discSize = base * scale
        let iconSize = (tight ? 11.5 : (compact ? 13.5 : 15)) * scale
        let padV: CGFloat = tight ? 5 : (compact ? 4.5 : 8)
        let padH: CGFloat = tight ? 6.5 : (compact ? 7 : 8)
        return VStack(spacing: tight || compact ? 3 : 5) {
            ZStack {
                Circle()
                    .fill(Color.rcTint(button.tint))
                    .frame(width: discSize, height: discSize)
                RCButtonIcon(name: button.icon, size: iconSize, weight: .semibold, side: (tight ? 15 : (compact ? 18 : 20)) * scale)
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
        let base = min(full, layout.side - 8)
        let size = base * zoom(base, room: layout.side - 8)
        return well(size: size, iconSize: (tight ? 20 : (compact ? 24 : 27)) * size / full, side: (tight ? 24 : (compact ? 29 : 32)) * size / full)
            .accessibilityElement()
            .accessibilityLabel(Text(button.label))
    }

    // The icon beside the name, which leaves room for a larger one
    private var wideLeftBody: some View {
        let full: CGFloat = tight ? 32 : (compact ? 36 : 40)
        let base = min(full, layout.side - 8)
        let size = base * zoom(base, room: min(layout.side - 8, layout.width * 0.55))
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
        let base: CGFloat = tight ? 20 : (compact ? 24 : 30)
        let scale = zoom(base, room: min(layout.width - 24, layout.height - (tight ? 28 : (compact ? 33 : 35))))
        let wellSize = base * scale
        let iconSize = (tight ? 11 : (compact ? 12.5 : 15)) * scale
        let labelSize: CGFloat = tight ? 12.5 : (compact ? 13.5 : 14)
        let padV: CGFloat = tight ? 5 : (compact ? 7 : 8)
        let padH: CGFloat = tight ? 8 : (compact ? 10 : 12)
        return VStack(alignment: .leading, spacing: 0) {
            well(size: wellSize, iconSize: iconSize, side: (tight ? 13 : (compact ? 16 : 20)) * scale)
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
    let row: Bool

    var body: some View {
        VStack(spacing: row ? 2 : 8) {
            if !row {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: 38, height: 38)
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.accentColor)
                }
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
        .padding(row ? 6 : 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct RCButtonsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RCButtonsEntry

    // Extra large, a size of the iPad, is one icon high on iPhone (RCRowWidget)
    private var row: Bool {
        if #available(iOS 15.0, *) { return family == .systemExtraLarge }
        return false
    }

    private var size: Int {
        row ? 3 : (family == .systemSmall ? 0 : (family == .systemMedium ? 1 : 2))
    }

    private var columnsCount: Int { entry.slot.columns[size] }

    // A small widget whose rows were never set has as many as it needs, up to two
    private func rowsCount(for count: Int) -> Int {
        let rows = entry.slot.rows[size]
        if rows > 0 { return rows }
        return entry.slot.manual[size] ? 2 : min(2, max(1, (count + columnsCount - 1) / columnsCount))
    }

    // The buttons shown, each with its cell: its own, or else one after the other (as cellsInSlot in RCWidgetStore)
    private var placed: [(button: RCWidgetButton, cell: RCWidgetCell)] {
        let columns = columnsCount, rows = rowsCount(for: Int(Int16.max))
        if entry.slot.manual[size] {
            return entry.slot.buttons.compactMap { button in
                guard let cells = button.cells, cells.count > size, cells[size].count == 4 else { return nil }
                let cell = cells[size]
                guard cell[0] >= 0, cell[1] >= 0, cell[2] > 0, cell[3] > 0, cell[0] + cell[2] <= columns, cell[1] + cell[3] <= rows else { return nil }
                return (button, RCWidgetCell(column: cell[0], row: cell[1], columns: cell[2], rows: cell[3]))
            }
        }
        return entry.slot.buttons.prefix(columns * rows).enumerated().map { index, button in
            (button, RCWidgetCell(column: index % columns, row: index / columns, columns: 1, rows: 1))
        }
    }

    private var showsHeader: Bool {
        if family == .systemSmall || row { return false }
        return entry.slot.showHeader && !entry.slot.title.isEmpty
    }

    var body: some View {
        let buttons = placed
        Group {
            if buttons.isEmpty {
                RCButtonsEmptyView(title: RCWidgetsSnapshot.galleryName(slot: entry.slot.slot), row: row)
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

                    let columns = columnsCount, rows = rowsCount(for: buttons.count)
                    GeometryReader { area in
                        // From one place to the next
                        let across = (area.size.width + 8) / CGFloat(columns), down = (area.size.height + 8) / CGFloat(rows)
                        ForEach(0..<buttons.count, id: \.self) { index in
                            let (button, cell) = buttons[index]
                            let layout = RCTileLayout(slot: entry.slot, family: family, row: row, columns: columns, rows: rows, header: showsHeader, cell: cell)
                            RCButtonTileView(slotNumber: entry.slot.slot, button: button.at(size: size), tileStyle: button.tileStyle ?? entry.slot.tileStyle, layout: layout, usesLink: family != .systemSmall, tapEffect: entry.slot.tapEffect)
                                .frame(width: max(0, across * CGFloat(cell.columns) - 8), height: max(0, down * CGFloat(cell.rows) - 8))
                                .offset(x: across * CGFloat(cell.column), y: down * CGFloat(cell.row))
                        }
                    }
                }
                .padding(row ? 6 : (family == .systemSmall ? 10 : 12))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .rcWidgetBackground(Color.rcCanvasBackground())
        .widgetURL(buttons.isEmpty
            ? RCWidgetURL.openSettings
            : ((family == .systemSmall && buttons.count == 1)
                ? RCWidgetURL.button(slot: entry.slot.slot, buttonId: buttons[0].button.id)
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
