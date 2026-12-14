import SwiftUI
import WidgetKit

/// Today's daf on the watch face and in the Smart Stack. Tapping opens the app and plays it.
struct DafEntry: TimelineEntry {
    let date: Date
    let today: WatchShiur?
    let masechta: String?
}

struct DafProvider: TimelineProvider {
    func placeholder(in context: Context) -> DafEntry {
        DafEntry(date: .now, today: nil, masechta: "Daf Yomi")
    }

    func getSnapshot(in context: Context, completion: @escaping (DafEntry) -> Void) {
        let feed = WatchFeed.cached()
        completion(DafEntry(date: .now, today: feed?.today, masechta: feed?.masechta?.title))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DafEntry>) -> Void) {
        Task {
            let feed = await WatchFeed.fetch() ?? WatchFeed.cached()
            let entry = DafEntry(date: .now, today: feed?.today, masechta: feed?.masechta?.title)
            // New dapim usually go up in the morning; look again every hour.
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(3600))))
        }
    }
}

struct DafWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DafEntry

    var body: some View {
        content
            // The daf shown, by id, so the watch app plays this one and not an older cached one.
            .widgetURL(URL(string: "hashevaynu://daf" + (entry.today.map { "/\($0.id)" } ?? "")))
            .containerBackground(for: .widget) { Color(red: 0.04, green: 0.16, blue: 0.33) }
    }

    @ViewBuilder private var content: some View {
        let title = entry.today?.shortTitle ?? "Daf Yomi"
        let daf = entry.today?.daf ?? ""
        switch family {
        case .accessoryCircular:
            VStack(spacing: 0) {
                Text("DAF").font(.system(size: 9, weight: .bold))
                Text(daf.isEmpty ? "–" : daf).font(.system(size: 15, weight: .bold)).minimumScaleFactor(0.6)
            }
            .widgetAccentable()
        case .accessoryCorner:
            Text(daf.isEmpty ? "Daf" : daf).font(.system(size: 14, weight: .bold))
                .widgetLabel { Text(entry.masechta ?? "Daf Yomi") }
        case .accessoryInline:
            Text("Daf: \(title)")
        default:
            VStack(alignment: .leading, spacing: 2) {
                Text("TODAY’S DAF").font(.system(size: 11, weight: .semibold)).widgetAccentable()
                Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                Text(entry.today?.meta ?? "Hashevaynu").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

@main
struct TodayDafWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayDaf", provider: DafProvider()) { DafWidgetView(entry: $0) }
            .configurationDisplayName("Today’s Daf")
            .description("Today’s Daf Yomi shiur. Tap to play.")
            .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryCorner, .accessoryInline])
    }
}
