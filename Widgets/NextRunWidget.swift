import SwiftUI
import WidgetKit

/// The runner's next workout on the Home Screen or Lock Screen; a tap starts it.
struct NextRunWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: NextRunSnapshot.widgetKind, provider: Provider()) { entry in
            NextRunWidgetView(snapshot: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(QuickStartLink.url)
        }
        .configurationDisplayName(Text("widget_label"))
        .description(Text("widget_description"))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        let date: Date
        let snapshot: NextRunSnapshot?
    }

    /// The app reloads the widget whenever the next run changes, so one entry with no refresh
    /// schedule is all it needs.
    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: nil) }

        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
            completion(Entry(date: .now, snapshot: NextRunSnapshot.load()))
        }

        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            completion(Timeline(entries: [Entry(date: .now, snapshot: NextRunSnapshot.load())], policy: .never))
        }
    }
}

struct NextRunWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: NextRunSnapshot?

    private let orange = Color(red: 1.00, green: 0.42, blue: 0.21)

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(snapshot?.title ?? "Starting Line", systemImage: "figure.run")
                    .font(.headline).lineLimit(1)
                if let detail = snapshot?.detail { Text(detail).font(.caption).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            HStack(spacing: 16) {
                details
                Spacer(minLength: 0)
                // The whole widget opens the run; this says so at a glance.
                ZStack {
                    Circle().fill(orange)
                    Image(systemName: snapshot?.detail == nil ? "list.bullet" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 76, height: 76)
                .accessibilityHidden(true)
            }
        default:
            details
        }
    }

    private var details: some View {
        Group {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "figure.run").font(.title2).foregroundStyle(orange)
                Spacer(minLength: 0)
                // Before the app has run there's no snapshot: the app's name, which reads the same
                // in every language, stands in.
                Text(snapshot?.title ?? "Starting Line")
                    .font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                if let detail = snapshot?.detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                if family == .systemMedium, let streak = snapshot?.streak {
                    Text(streak).font(.caption).foregroundStyle(.secondary)
                }
                if let action = snapshot?.action {
                    Text(action)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(orange))
                        .foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}
