import Foundation
import SwiftUI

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
                title: $0 == 1 ? "Quick Actions" : "Buttons \($0)",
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
                title: "Quick Actions",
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
            title: number == 1 ? "Quick Actions" : "Buttons \(number)",
            showHeader: true,
            buttons: []
        )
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
    let buttons: [RCWidgetButton]
}

struct RCWidgetButton: Codable, Identifiable {
    let id: String
    let label: String
    let icon: String
    let tint: String
    let targetType: String
}

enum RCWidgetURL {
    static let openSettings = URL(string: "remotecompanion://widgets")!

    static func assistant(mode: String) -> URL {
        var components = URLComponents()
        components.scheme = "remotecompanion"
        components.host = "assistant"
        components.queryItems = [URLQueryItem(name: "mode", value: mode == "type" ? "type" : "talk")]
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
    static func rcTint(_ name: String) -> Color {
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
}
