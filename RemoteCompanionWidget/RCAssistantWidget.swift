import WidgetKit
import SwiftUI

struct RCAssistantEntry: TimelineEntry {
    let date: Date
    let config: RCAssistantWidgetConfig
}

struct RCAssistantProvider: TimelineProvider {
    func placeholder(in context: Context) -> RCAssistantEntry {
        RCAssistantEntry(date: Date(), config: RCWidgetsSnapshot.placeholder.assistant)
    }

    func getSnapshot(in context: Context, completion: @escaping (RCAssistantEntry) -> Void) {
        let snapshot = context.isPreview ? RCWidgetsSnapshot.placeholder : RCWidgetsSnapshot.load()
        completion(RCAssistantEntry(date: Date(), config: snapshot.assistant))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RCAssistantEntry>) -> Void) {
        let snapshot = RCWidgetsSnapshot.load()
        completion(Timeline(entries: [RCAssistantEntry(date: Date(), config: snapshot.assistant)], policy: .never))
    }
}

struct RCAssistantWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RCAssistantEntry

    var body: some View {
        switch family {
        case .systemSmall:
            smallBody
        case .systemMedium:
            mediumBody
        default:
            if #available(iOS 16.0, *) {
                lockScreenBody
            } else {
                smallBody
            }
        }
    }

    private var backgroundGradient: some View {
        LinearGradient(
            gradient: Gradient(colors: [
                Color(red: 0.08, green: 0.11, blue: 0.20),
                Color(red: 0.05, green: 0.06, blue: 0.12),
            ]),
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var smallBody: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color(red: 0.48, green: 0.68, blue: 1.0))
                    Text("RC Assistant")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                // Small widgets only support one widgetURL natively; the SpringBoard tweak handles Talk vs Type taps.
                HStack(spacing: 6) {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Talk")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: 0.26, green: 0.50, blue: 1.0))
                )

                HStack(spacing: 6) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 13, weight: .medium))
                    Text("Type")
                        .font(.system(size: 13.5, weight: .medium))
                    Spacer()
                }
                .foregroundColor(.white.opacity(0.92))
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.13))
                )
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .rcWidgetBackground(backgroundGradient)
        .widgetURL(RCWidgetURL.assistant(mode: "talk"))
    }

    private var mediumBody: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color(red: 0.48, green: 0.68, blue: 1.0))
                    Text("RC Assistant")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                }

                HStack(spacing: 10) {
                    Link(destination: RCWidgetURL.assistant(mode: "type")) {
                        HStack(spacing: 8) {
                            Image(systemName: "keyboard")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white.opacity(0.65))
                            Text("Ask RemoteCompanion…")
                                .font(.system(size: 14, weight: .regular))
                                .foregroundColor(.white.opacity(0.62))
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            Capsule()
                                .fill(Color.white.opacity(0.12))
                                .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.75))
                        )
                    }

                    Link(destination: RCWidgetURL.assistant(mode: "talk")) {
                        ZStack {
                            Circle()
                                .fill(Color(red: 0.26, green: 0.50, blue: 1.0))
                                .frame(width: 44, height: 44)
                            Image(systemName: "mic.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                        }
                    }
                }

                if entry.config.showRoutineChips && !entry.config.quickRoutines.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(Array(entry.config.quickRoutines.prefix(3))) { routine in
                            Link(destination: RCWidgetURL.routine(phrase: routine.phrase)) {
                                HStack(spacing: 4) {
                                    Image(systemName: routine.icon)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(Color(red: 0.55, green: 0.73, blue: 1.0))
                                    Text(routine.label)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(.white.opacity(0.9))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule()
                                        .fill(Color.white.opacity(0.10))
                                )
                            }
                        }
                        Spacer(minLength: 0)
                    }
                } else {
                    Text("Tap mic to speak or bar to type a command.")
                        .font(.system(size: 11.5))
                        .foregroundColor(.white.opacity(0.5))
                        .lineLimit(1)
                }
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .rcWidgetBackground(backgroundGradient)
    }

    @available(iOS 16.0, *)
    @ViewBuilder
    private var lockScreenBody: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "mic.fill")
                    .font(.system(size: 22, weight: .semibold))
            }
            .rcWidgetBackground(Color.clear)
            .widgetURL(RCWidgetURL.assistant(mode: "talk"))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                    Text("RC Assistant")
                        .font(.system(size: 12, weight: .semibold))
                }
                HStack(spacing: 8) {
                    Link(destination: RCWidgetURL.assistant(mode: "talk")) {
                        Label("Talk", systemImage: "mic.fill")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    Link(destination: RCWidgetURL.assistant(mode: "type")) {
                        Label("Type", systemImage: "keyboard")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .rcWidgetBackground(Color.clear)
        case .accessoryInline:
            Label("Ask RC", systemImage: "mic.fill")
                .widgetURL(RCWidgetURL.assistant(mode: "talk"))
        default:
            smallBody
        }
    }
}

struct RCAssistantWidget: Widget {
    let kind = RCWidgetConstants.assistantKind

    private var families: [WidgetFamily] {
        var list: [WidgetFamily] = [.systemSmall, .systemMedium]
        if #available(iOS 16.0, *) {
            list.append(contentsOf: [.accessoryCircular, .accessoryRectangular, .accessoryInline])
        }
        return list
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RCAssistantProvider()) { entry in
            RCAssistantWidgetView(entry: entry)
        }
        .configurationDisplayName("RC Assistant")
        .description("Talk or type to RemoteCompanion right from your Home Screen or Lock Screen.")
        .supportedFamilies(families)
        .rcWithoutSystemMargins()
    }
}
