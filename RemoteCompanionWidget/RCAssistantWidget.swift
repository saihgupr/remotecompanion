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

// The RC Assistant's mark from the Web UI's navbar: two comets around a core
struct RCAssistantMark: View {
    let side: CGFloat

    var body: some View {
        let unit = side / 120
        ZStack {
            ring(radius: 42, width: 8.4, track: 0.15, comet: 0.24, unit: unit, startDegrees: -90)
            ring(radius: 25.5, width: 8.8, track: 0.13, comet: 0.20, unit: unit, startDegrees: 90)
            Circle()
                .fill(Color.primary)
                .frame(width: 22.4 * unit, height: 22.4 * unit)
        }
        .frame(width: side, height: side)
    }

    private func ring(radius: CGFloat, width: CGFloat, track: Double, comet: Double, unit: CGFloat, startDegrees: Double) -> some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(track), lineWidth: width * unit)
            Circle()
                .trim(from: 0, to: comet)
                .stroke(Color.primary, style: StrokeStyle(lineWidth: width * unit, lineCap: .round))
                .rotationEffect(.degrees(startDegrees))
        }
        .frame(width: radius * 2 * unit, height: radius * 2 * unit)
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

    private var smallBody: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    RCAssistantMark(side: 15)
                    Text("RC Assistant")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.accentColor)
                }

                Spacer(minLength: 0)

                // Small widgets only support one widgetURL natively; the SpringBoard tweak handles Talk, Type and Chat taps.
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
                        .fill(Color.accentColor)
                )

                HStack(spacing: 6) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 13, weight: .medium))
                    Text("Type")
                        .font(.system(size: 13.5, weight: .medium))
                    Spacer()
                }
                .foregroundColor(.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.rcTileBackground())
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.rcTileBorder(), lineWidth: 0.75)
                        )
                )
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .rcWidgetBackground(Color.rcCanvasBackground())
        .widgetURL(RCWidgetURL.assistant(mode: "talk"))
    }

    private var mediumBody: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    RCAssistantMark(side: 15)
                    Text("RC Assistant")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer()
                }

                HStack(spacing: 10) {
                    Link(destination: RCWidgetURL.assistant(mode: "type")) {
                        HStack(spacing: 8) {
                            Image(systemName: "keyboard")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                            Text("Ask RemoteCompanion…")
                                .font(.system(size: 14, weight: .regular))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            Capsule()
                                .fill(Color.rcTileBackground())
                                .overlay(Capsule().stroke(Color.rcTileBorder(), lineWidth: 0.75))
                        )
                    }

                    Link(destination: RCWidgetURL.assistant(mode: "chat")) {
                        ZStack {
                            Circle()
                                .fill(Color.rcTileBackground())
                                .overlay(Circle().stroke(Color.rcTileBorder(), lineWidth: 0.75))
                                .frame(width: 44, height: 44)
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)
                        }
                    }

                    Link(destination: RCWidgetURL.assistant(mode: "talk")) {
                        ZStack {
                            Circle()
                                .fill(Color.accentColor)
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
                                        .foregroundColor(Color.accentColor)
                                    Text(routine.label)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule()
                                        .fill(Color.rcWellBackground())
                                )
                            }
                        }
                        Spacer(minLength: 0)
                    }
                } else {
                    Text("Speak, type, or chat with RC Assistant.")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .rcWidgetBackground(Color.rcCanvasBackground())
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
                    RCAssistantMark(side: 13)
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
                    Link(destination: RCWidgetURL.assistant(mode: "chat")) {
                        Label("Chat", systemImage: "bubble.left.and.bubble.right.fill")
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
        .description("Talk, type, or chat with RemoteCompanion right from your Home Screen or Lock Screen.")
        .supportedFamilies(families)
        .rcWithoutSystemMargins()
    }
}
