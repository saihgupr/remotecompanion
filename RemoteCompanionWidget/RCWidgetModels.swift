import Foundation
import SwiftUI
import WidgetKit

enum RCWidgetConstants {
    static let appGroupID = "group.com.saihgupr.remotecompanion"
    static let snapshotFileName = "rc_widgets.json"
    static let assistantKind = "com.saihgupr.remotecompanion.widget.assistant"
    static let buttonsKindPrefix = "com.saihgupr.remotecompanion.widget.buttons."
}

struct RCWidgetsSnapshot: Codable {
    let version: Int
    let assistant: RCAssistantWidgetConfig
    let slots: [RCWidgetSlot]

    static let empty = RCWidgetsSnapshot(
        version: 1,
        assistant: RCAssistantWidgetConfig(showRoutineChips: true, autoSendSilenceSeconds: 1.2, quickRoutines: []),
        slots: (1...4).map {
            RCWidgetSlot(
                slot: $0,
                id: "slot-\($0)",
                title: RCWidgetSlot.defaultTitle($0),
                showHeader: true,
                buttons: []
            )
        }
    )

    static let placeholder = RCWidgetsSnapshot(
        version: 1,
        assistant: RCAssistantWidgetConfig(
            showRoutineChips: true,
            autoSendSilenceSeconds: 1.2,
            quickRoutines: [
                RCQuickRoutine(id: "goodnight", label: "Goodnight", phrase: "goodnight", icon: "moon.fill"),
                RCQuickRoutine(id: "focus", label: "Focus", phrase: "focus", icon: "laptopcomputer"),
            ]
        ),
        slots: [
            RCWidgetSlot(
                slot: 1,
                id: "slot-1",
                title: RCWidgetSlot.defaultTitle(1),
                showHeader: true,
                buttons: [
                    RCWidgetButton(id: "p1", label: "Torch", icon: "flashlight.on.fill", tint: "yellow", targetType: "widget_button"),
                    RCWidgetButton(id: "p2", label: "Mute", icon: "speaker.slash.fill", tint: "red", targetType: "trigger"),
                    RCWidgetButton(id: "p3", label: "DND", icon: "moon.fill", tint: "indigo", targetType: "trigger"),
                    RCWidgetButton(id: "p4", label: "Ask RC", icon: "mic.fill", tint: "blue", targetType: "assistant"),
                ]
            )
        ]
    )

    func slot(number: Int) -> RCWidgetSlot {
        if let found = slots.first(where: { $0.slot == number }) {
            return found
        }
        return RCWidgetSlot(
            slot: number,
            id: "slot-\(number)",
            title: RCWidgetSlot.defaultTitle(number),
            showHeader: true,
            buttons: []
        )
    }

    // A slot with what its values show now and the icons and colors commands gave its buttons, which the
    // tweak keeps in files of their own (RCWidgetStore)
    static func current(slot number: Int) -> RCWidgetSlot {
        var slot = load().slot(number: number)
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: RCWidgetConstants.appGroupID) else { return slot }
        if let data = try? Data(contentsOf: container.appendingPathComponent("rc_widget_looks.json")),
           let looks = try? JSONDecoder().decode([String: [String: String]].self, from: data) {
            for index in slot.buttons.indices {
                let button = slot.buttons[index]
                guard let look = looks[button.id] else { continue }
                // Only while the settings still have the one it stands in for
                if let icon = look["icon"], look["iconFor"] == button.icon { slot.buttons[index].icon = icon }
                if let tint = look["tint"], look["tintFor"] == button.tint { slot.buttons[index].tint = tint }
            }
        }
        guard slot.buttons.contains(where: { $0.hasValue == true }) else { return slot }
        var values: [String: String] = [:]
        if let data = try? Data(contentsOf: container.appendingPathComponent("rc_widget_values.json")) {
            values = (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
        }
        for index in slot.buttons.indices where slot.buttons[index].hasValue == true {
            slot.buttons[index].value = values[slot.buttons[index].id] ?? "…"
        }
        return slot
    }

    // The widget's name on the Add Widget screen: its title, once it has one of its own.
    // The app asks iOS to read it again when a title changes (RCWidgetStore requestListingReload).
    static func galleryName(slot number: Int) -> String {
        let title = load().slot(number: number).title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? RCWidgetSlot.defaultTitle(number) : title
    }

    // Sizes a button widget comes in. None until it's added in Settings > Widgets, which keeps it off
    // the Add Widget screen. While none are added, the first one shows there, empty, to say where.
    static func families(slot number: Int) -> [WidgetFamily] {
        if !isShown(slot: number) { return [] }
        // Extra large is the one of one row, which only the tweak offers (RCRowWidget)
        if #available(iOS 15.0, *), UIDevice.current.userInterfaceIdiom == .phone { return [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge] }
        return [.systemSmall, .systemMedium, .systemLarge]
    }

    // Unknown counts as added: a widget on the Home Screen must not go away because the file can't be read
    private static func isShown(slot number: Int) -> Bool {
        guard let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: RCWidgetConstants.appGroupID) else { return true }
        let fileURL = containerURL.appendingPathComponent(RCWidgetConstants.snapshotFileName)
        guard let data = try? Data(contentsOf: fileURL) else { return number == 1 || FileManager.default.fileExists(atPath: fileURL.path) }
        guard let decoded = try? JSONDecoder().decode(RCWidgetsSnapshot.self, from: data) else { return true }
        return decoded.slot(number: number).added || (number == 1 && !decoded.slots.contains { $0.added })
    }

    static func load() -> RCWidgetsSnapshot {
        guard let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: RCWidgetConstants.appGroupID) else {
            return .empty
        }
        let fileURL = containerURL.appendingPathComponent(RCWidgetConstants.snapshotFileName)
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(RCWidgetsSnapshot.self, from: data) else {
            return .empty
        }
        return decoded
    }
}

struct RCAssistantWidgetConfig: Codable {
    let showRoutineChips: Bool
    let autoSendSilenceSeconds: Double
    let quickRoutines: [RCQuickRoutine]
}

struct RCQuickRoutine: Codable, Identifiable {
    let id: String
    let label: String
    let phrase: String
    let icon: String
}

struct RCWidgetSlot: Codable, Identifiable {
    let slot: Int
    let id: String
    let title: String
    let showHeader: Bool
    let tileStyle: String
    let tapEffect: Bool
    let iconLeft: Bool
    let showNames: Bool
    let columns: [Int] // small, medium, large and one row
    let rows: [Int]    // 0: as many as needed
    let manual: [Bool] // the buttons have their own cells: manual positions, or larger buttons
    let added: Bool
    var buttons: [RCWidgetButton]

    enum CodingKeys: String, CodingKey {
        case slot, id, title, showHeader, tileStyle, tapEffect, iconLeft, showNames, columns, rows, manual, added, buttons
    }

    init(slot: Int, id: String, title: String, showHeader: Bool, tileStyle: String = "neutral", tapEffect: Bool = true, iconLeft: Bool = false, showNames: Bool = true, columns: [Int] = [2, 2, 2, 4], rows: [Int] = [0, 2, 4, 1], manual: [Bool] = [false, false, false, false], added: Bool = false, buttons: [RCWidgetButton]) {
        self.slot = slot
        self.id = id
        self.title = title
        self.showHeader = showHeader
        self.tileStyle = RCWidgetSlot.knownStyle(tileStyle)
        self.tapEffect = tapEffect
        self.iconLeft = iconLeft
        self.showNames = showNames
        self.columns = columns
        self.rows = rows
        self.manual = manual
        self.added = added
        self.buttons = buttons
    }

    static func knownStyle(_ style: String) -> String {
        ["badge", "plain"].contains(style.lowercased()) ? style.lowercased() : "neutral"
    }

    static func defaultTitle(_ number: Int) -> String {
        number == 1 ? "RC Buttons" : "RC Buttons \(number)"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        slot = try container.decode(Int.self, forKey: .slot)
        id = try container.decode(String.self, forKey: .id)
        let savedTitle = try container.decode(String.self, forKey: .title)
        // The default titles before RC Buttons (as in RCWidgetStore)
        let formerDefault = slot == 1 ? "Quick Actions" : "Buttons \(slot)"
        title = savedTitle == formerDefault ? RCWidgetSlot.defaultTitle(slot) : savedTitle
        showHeader = try container.decode(Bool.self, forKey: .showHeader)
        tileStyle = RCWidgetSlot.knownStyle(try container.decodeIfPresent(String.self, forKey: .tileStyle) ?? "neutral")
        tapEffect = try container.decodeIfPresent(Bool.self, forKey: .tapEffect) ?? true
        iconLeft = try container.decodeIfPresent(Bool.self, forKey: .iconLeft) ?? false
        showNames = try container.decodeIfPresent(Bool.self, forKey: .showNames) ?? true
        let savedColumns = try container.decodeIfPresent([Int].self, forKey: .columns) ?? []
        // A file from before the one row size has three of each
        columns = savedColumns.count == 3 && savedColumns.allSatisfy { $0 > 0 } ? savedColumns + [4] : savedColumns.count == 4 && savedColumns.allSatisfy { $0 > 0 } ? savedColumns : [2, 2, 2, 4]
        let savedRows = try container.decodeIfPresent([Int].self, forKey: .rows) ?? []
        rows = savedRows.count == 3 && savedRows.dropFirst().allSatisfy { $0 > 0 } ? savedRows + [1] : savedRows.count == 4 && savedRows.dropFirst().allSatisfy { $0 > 0 } ? savedRows : [0, 2, 4, 1]
        let savedManual = (try? container.decodeIfPresent([Bool].self, forKey: .manual)) ?? []
        manual = savedManual.count == 3 ? savedManual + [false] : savedManual.count == 4 ? savedManual : [false, false, false, false]
        buttons = try container.decode([RCWidgetButton].self, forKey: .buttons)
        // A file from before widgets were added one by one: the ones that were set up
        added = try container.decodeIfPresent(Bool.self, forKey: .added)
            ?? (!buttons.isEmpty || title != RCWidgetSlot.defaultTitle(slot))
    }
}

struct RCWidgetButton: Codable, Identifiable {
    let id: String
    let label: String
    var icon: String
    var tint: String
    let targetType: String
    var hasValue: Bool? = nil
    var hideName: Bool? = nil
    var tileStyle: String? = nil // else the widget's
    var iconScale: Int? = nil // percent
    var iconFit: Bool? = nil  // as large as there is room for, whatever its size
    var iconScales: [Int]? = nil // both for each size, see at(size:)
    var iconFits: [Bool]? = nil
    var iconStyle: String? = nil // "corner" or "none", else the normal one
    var cells: [[Int]]? = nil // for each size: column, row, columns, rows. Empty where it isn't shown.
    var value: String? = nil // from the values file

    // As it's drawn at this size
    func at(size: Int) -> RCWidgetButton {
        var button = self
        if let scales = iconScales, scales.indices.contains(size) { button.iconScale = scales[size] }
        if let fits = iconFits, fits.indices.contains(size) { button.iconFit = fits[size] }
        return button
    }
}

// The places a button covers on the grid
struct RCWidgetCell {
    let column: Int
    let row: Int
    let columns: Int
    let rows: Int
}

enum RCWidgetURL {
    static let openSettings = URL(string: "remotecompanion://widgets")!

    static func assistant(mode: String) -> URL {
        var components = URLComponents()
        components.scheme = "remotecompanion"
        components.host = "assistant"
        let value = (mode == "type" || mode == "chat") ? mode : "talk"
        components.queryItems = [URLQueryItem(name: "mode", value: value)]
        return components.url ?? URL(string: "remotecompanion://assistant?mode=talk")!
    }

    static func routine(phrase: String) -> URL {
        var components = URLComponents()
        components.scheme = "remotecompanion"
        components.host = "widget"
        components.path = "/routine"
        components.queryItems = [URLQueryItem(name: "phrase", value: phrase)]
        return components.url ?? assistant(mode: "talk")
    }

    static func button(slot: Int, buttonId: String) -> URL {
        var components = URLComponents()
        components.scheme = "remotecompanion"
        components.host = "widget"
        components.path = "/run"
        components.queryItems = [
            URLQueryItem(name: "slot", value: String(slot)),
            URLQueryItem(name: "btn", value: buttonId),
        ]
        return components.url ?? openSettings
    }
}

extension Color {
    /// Red, green and blue of a "#rrggbb"; nil for a color with a name.
    private static func rcCustom(_ name: String) -> (red: Double, green: Double, blue: Double)? {
        guard name.count == 7, name.hasPrefix("#"), let rgb = UInt32(name.dropFirst(), radix: 16) else { return nil }
        return (Double((rgb >> 16) & 255) / 255, Double((rgb >> 8) & 255) / 255, Double(rgb & 255) / 255)
    }

    static func rcTint(_ name: String) -> Color {
        if let custom = rcCustom(name) { return Color(.sRGB, red: custom.red, green: custom.green, blue: custom.blue, opacity: 1) }
        switch name.lowercased() {
        case "indigo": return Color(UIColor.systemIndigo)
        case "purple": return Color(UIColor.systemPurple)
        case "pink": return Color(UIColor.systemPink)
        case "red": return Color(UIColor.systemRed)
        case "orange": return Color(UIColor.systemOrange)
        case "yellow": return Color(UIColor.systemYellow)
        case "green": return Color(UIColor.systemGreen)
        case "mint":
            if #available(iOS 15.0, *) { return Color(UIColor.systemMint) }
            return Color(red: 0.0, green: 0.78, blue: 0.75)
        case "teal": return Color(UIColor.systemTeal)
        case "cyan":
            if #available(iOS 15.0, *) { return Color(UIColor.systemCyan) }
            return Color(red: 0.20, green: 0.68, blue: 0.90)
        case "gray": return Color(UIColor.systemGray)
        default: return Color(UIColor.systemBlue)
        }
    }

    static func rcCanvasBackground() -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .light
                ? UIColor(white: 0.94, alpha: 1.0)
                : UIColor(white: 0.09, alpha: 1.0)
        })
    }

    static func rcTileBackground() -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .light
                ? UIColor(white: 1.00, alpha: 1.0)
                : UIColor(white: 0.12, alpha: 1.0)
        })
    }

    static func rcTileBorder() -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .light
                ? UIColor(white: 0.0, alpha: 0.065)
                : UIColor(white: 1.0, alpha: 0.085)
        })
    }

    /// Soft rounded-square well behind glyphs in wide tiles.
    static func rcWellBackground() -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .light
                ? UIColor(white: 0.0, alpha: 0.06)
                : UIColor(white: 1.0, alpha: 0.09)
        })
    }

    /// Slightly deepens yellow on Light mode so bare glyphs stay legible on white tiles.
    static func rcGlyphTint(_ name: String) -> Color {
        if name.lowercased() == "yellow" {
            return Color(UIColor { traits in
                traits.userInterfaceStyle == .light
                    ? UIColor(red: 0.78, green: 0.59, blue: 0.0, alpha: 1.0)
                    : UIColor.systemYellow
            })
        }
        return rcTint(name)
    }

    /// High-contrast glyph ink inside a solid circular tint badge.
    static func rcBadgeGlyph(_ name: String) -> Color {
        if let custom = rcCustom(name) {
            let light = custom.red * 0.299 + custom.green * 0.587 + custom.blue * 0.114 > 0.65
            return light ? Color(red: 0.11, green: 0.11, blue: 0.12) : .white
        }
        switch name.lowercased() {
        case "yellow":
            return Color(red: 0.11, green: 0.11, blue: 0.12)
        case "mint", "cyan":
            return Color(UIColor { traits in
                traits.userInterfaceStyle == .light
                    ? UIColor.white
                    : UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1.0)
            })
        default:
            return Color.white
        }
    }
}

// iOS 17 draws a widget's background itself and adds its own margins around the content. A widget
// built with the iOS 17 SDK or later has to use both, or its content is squeezed and cut off.
// Earlier releases (and earlier SDKs) keep the background behind the content.
extension View {
    @ViewBuilder
    func rcWidgetBackground<Background: View>(_ background: Background) -> some View {
        #if canImport(SwiftUI, _version: 5.0)
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) { background }
        } else {
            ZStack { background; self }
        }
        #else
        ZStack { background; self }
        #endif
    }
}

extension WidgetConfiguration {
    // The layouts have margins of their own, and small widget taps are matched to them
    func rcWithoutSystemMargins() -> some WidgetConfiguration {
        #if canImport(SwiftUI, _version: 5.0)
        if #available(iOS 17.0, *) {
            return contentMarginsDisabled()
        } else {
            return self
        }
        #else
        return self
        #endif
    }
}
