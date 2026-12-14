import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// Home Screen and Lock Screen widgets: Today's Daf and the latest shiurim.
/// They read the same small data/watch.json the Apple Watch uses.
/// Tapping opens the app and plays the shiur shown (hashevaynu://daf/<track id>,
/// hashevaynu://play/<track id>), so it is never an older one the app had cached.

private let brandBlue = Color(red: 0, green: 0x62 / 255, blue: 0xE4 / 255)

/// Opens the app on this daf: hashevaynu://daf/<track id>, or the newest daf if the widget has none yet.
func dafURL(_ shiur: WatchShiur?) -> URL {
    URL(string: "hashevaynu://daf" + (shiur.map { "/\($0.id)" } ?? ""))!
}

struct ShiurimEntry: TimelineEntry {
    let date: Date
    let today: WatchShiur?
    let latest: [WatchShiur]
    /// Covers, already downloaded: widgets can't load images while they draw.
    let covers: [URL: UIImage]
}

struct ShiurimProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShiurimEntry {
        Self.entry(feed: WatchFeed.cached(), covers: [:])
    }

    /// Shown in the widget gallery and while a widget is first added:
    /// the last feed and covers on disk, else the copy shipped in the app.
    func getSnapshot(in context: Context, completion: @escaping (ShiurimEntry) -> Void) {
        let feed = WatchFeed.cached()
        if context.isPreview, CoverCache.missing(for: feed) {
            Task { completion(await Self.load(feed: feed)) }
        } else {
            completion(Self.entry(feed: feed, covers: CoverCache.stored(for: feed)))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShiurimEntry>) -> Void) {
        Task {
            let feed = await WatchFeed.fetch() ?? WatchFeed.cached()
            let entry = await Self.load(feed: feed)
            // Look again in half an hour (iOS may wait longer to save battery). The app also
            // asks the widgets to reload whenever it sees a new shiur.
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(1800))))
        }
    }

    private static func entry(feed: WatchFeed?, covers: [URL: UIImage]) -> ShiurimEntry {
        ShiurimEntry(date: .now, today: feed?.today, latest: Array(feed?.latest.prefix(4) ?? []), covers: covers)
    }

    private static func load(feed: WatchFeed?) async -> ShiurimEntry {
        entry(feed: feed, covers: await CoverCache.load(for: feed))
    }
}

/// Cover art, downloaded and shrunk once, and kept on disk so the widgets
/// still show covers offline and in the widget gallery.
enum CoverCache {
    private static var folder: URL {
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("covers", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func file(for url: URL) -> URL {
        let name = url.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? url.lastPathComponent
        return folder.appendingPathComponent(name)
    }

    private static func urls(for feed: WatchFeed?) -> Set<URL> {
        var shiurim: [WatchShiur] = Array(feed?.latest.prefix(4) ?? [])
        if let today = feed?.today { shiurim.append(today) }
        return Set(shiurim.compactMap(\.artwork))
    }

    static func missing(for feed: WatchFeed?) -> Bool {
        urls(for: feed).contains { !FileManager.default.fileExists(atPath: file(for: $0).path) }
    }

    static func stored(for feed: WatchFeed?) -> [URL: UIImage] {
        var covers: [URL: UIImage] = [:]
        for url in urls(for: feed) {
            if let image = UIImage(contentsOfFile: file(for: url).path) { covers[url] = image }
        }
        return covers
    }

    static func load(for feed: WatchFeed?) async -> [URL: UIImage] {
        var covers = stored(for: feed)
        let missing = urls(for: feed).filter { covers[$0] == nil }
        await withTaskGroup(of: (URL, UIImage?).self) { group in
            for url in missing {
                group.addTask {
                    guard let (data, _) = try? await URLSession.shared.data(from: url),
                          let image = UIImage(data: data) else { return (url, nil) }
                    // Small enough to stay well inside a widget's memory limit.
                    let thumb = image.preparingThumbnail(of: CGSize(width: 240, height: 240)) ?? image
                    try? thumb.jpegData(compressionQuality: 0.85)?.write(to: file(for: url))
                    return (url, thumb)
                }
            }
            for await (url, image) in group { if let image { covers[url] = image } }
        }
        return covers
    }
}

/// Cover art. On a tinted or clear Home Screen it stays in full color
/// instead of turning into a flat tinted square.
private struct Cover: View {
    let image: UIImage?
    /// nil: as tall as the space it is given, and square.
    var size: CGFloat?
    var body: some View {
        Color.white.opacity(0.2)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    if #available(iOS 18.0, *) {
                        Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
                    } else {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: (size ?? 100) * 0.18))
            // Without a set size, take the full height before the text beside it.
            .layoutPriority(size == nil ? 1 : 0)
    }
}

/// A white pill or circle with brand-blue content. On a tinted or clear Home Screen
/// every color becomes the same tint, so blue on white would vanish: there the
/// pill turns see-through and its content stays visible.
private struct Pill<S: Shape>: ViewModifier {
    @Environment(\.widgetRenderingMode) private var mode
    let shape: S
    func body(content: Content) -> some View {
        if mode == .fullColor {
            content.foregroundStyle(brandBlue).background(.white, in: shape)
        } else {
            content.foregroundStyle(.white).background(.white.opacity(0.22), in: shape)
        }
    }
}

private extension View {
    func pill<S: Shape>(_ shape: S) -> some View { modifier(Pill(shape: shape)) }
}

// MARK: Today's Daf

struct TodayDafView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShiurimEntry

    var body: some View {
        content
            .widgetURL(dafURL(entry.today))
            .containerBackground(for: .widget) {
                if family.isAccessory { Color.clear } else { brandBlue }
            }
    }

    private var title: String { entry.today?.shortTitle ?? "Daf Yomi" }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text("DAF").font(.system(size: 9, weight: .bold))
                    Text(entry.today?.daf ?? "–").font(.system(size: 15, weight: .bold)).minimumScaleFactor(0.6)
                }
                .padding(4)
            }
        case .accessoryInline:
            Text("Daf: \(title)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("TODAY’S DAF").font(.system(size: 11, weight: .semibold))
                Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                Text(entry.today?.meta ?? "Hashevaynu").font(.caption2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            HStack(spacing: 14) {
                Cover(image: entry.today?.artwork.flatMap { entry.covers[$0] })
                dafText
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            dafText.foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var dafText: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("TODAY’S DAF").font(.caption2.weight(.bold)).opacity(0.85)
            Text(title).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.8)
            Spacer(minLength: 2)
            Label(entry.today?.meta ?? "Play", systemImage: "play.fill")
                .font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .pill(Capsule())
        }
    }
}

struct TodayDafWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayDaf", provider: ShiurimProvider()) { TodayDafView(entry: $0) }
            .configurationDisplayName("Today’s Daf")
            .description("Today’s Daf Yomi shiur. Tap to play.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

// MARK: Latest shiurim

struct LatestView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShiurimEntry

    var body: some View {
        let rows = Array(entry.latest.prefix(family == .systemLarge ? 4 : 2))
        VStack(alignment: .leading, spacing: family == .systemLarge ? 12 : 8) {
            Text("Latest shiurim").font(.caption.weight(.bold)).foregroundStyle(brandBlue)
            if rows.isEmpty {
                Text("Open Hashevaynu to load shiurim.").font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(rows) { s in
                Link(destination: URL(string: "hashevaynu://play/\(s.id)")!) {
                    HStack(spacing: 10) {
                        Cover(image: s.artwork.flatMap { entry.covers[$0] }, size: family == .systemLarge ? 52 : 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.shortTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text("\(s.playlist) · \(s.meta)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "play.circle.fill").font(.title3).foregroundStyle(brandBlue)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.colorScheme, .light)
        .containerBackground(for: .widget) { Color(red: 0xF8 / 255, green: 0xF6 / 255, blue: 0xF1 / 255) }
    }
}

struct LatestWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Latest", provider: ShiurimProvider()) { LatestView(entry: $0) }
            .configurationDisplayName("Latest shiurim")
            .description("The newest shiurim from Hashevaynu.")
            .supportedFamilies([.systemLarge])
    }
}

// MARK: Player (square and wide, like a podcast app's widget)

private let playerBackground = Color(red: 0x13 / 255, green: 0x23 / 255, blue: 0x3F / 255)

struct PlayerView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShiurimEntry

    private var shiur: WatchShiur? { entry.latest.first ?? entry.today }

    var body: some View {
        Group {
            if let s = shiur {
                if family == .systemMedium { medium(s) } else { small(s) }
            } else {
                Text("Open Hashevaynu to load shiurim.").font(.footnote)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(shiur.flatMap { URL(string: "hashevaynu://play/\($0.id)") })
        .containerBackground(for: .widget) { playerBackground }
    }

    private func playButton(_ s: WatchShiur, size: CGFloat) -> some View {
        Button(intent: PlayShiurIntent(trackID: s.id)) {
            Image(systemName: "play.fill").font(.system(size: size * 0.4, weight: .bold))
                .frame(width: size, height: size)
                .pill(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play \(s.shortTitle)")
    }

    private func small(_ s: WatchShiur) -> some View {
        // Sized to fit the smallest small widget (iPhone SE: about 120 points inside the margins).
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                Cover(image: s.artwork.flatMap { entry.covers[$0] }, size: 54)
                Spacer(minLength: 0)
                playButton(s, size: 34)
            }
            Spacer(minLength: 2)
            Text("LATEST").font(.system(size: 10, weight: .bold)).foregroundStyle(Color(red: 0x5F / 255, green: 0xA3 / 255, blue: 1))
            Text(s.shortTitle).font(.footnote.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.85)
            Text(s.meta).font(.caption2).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
        }
    }

    private func medium(_ s: WatchShiur) -> some View {
        HStack(spacing: 14) {
            // As tall as the widget allows, so it fits every iPhone and iPad.
            Cover(image: s.artwork.flatMap { entry.covers[$0] })
            VStack(alignment: .leading, spacing: 3) {
                Text("LATEST SHIUR").font(.system(size: 10, weight: .bold)).foregroundStyle(Color(red: 0x5F / 255, green: 0xA3 / 255, blue: 1))
                Text(s.shortTitle).font(.headline).lineLimit(2)
                Text("\(s.playlist) · \(s.meta)").font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                Spacer(minLength: 4)
                HStack(spacing: 8) {
                    Button(intent: PlayShiurIntent(trackID: s.id)) {
                        Label("Play", systemImage: "play.fill").font(.caption.weight(.bold))
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .pill(Capsule())
                    }
                    .buttonStyle(.plain)
                    if let today = entry.today, today.id != s.id {
                        Link(destination: dafURL(today)) {
                            Text("Daf: \(today.daf)").font(.caption.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(.white.opacity(0.18), in: Capsule())
                        }
                    }
                }
            }
        }
    }
}

struct PlayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Player", provider: ShiurimProvider()) { PlayerView(entry: $0) }
            .configurationDisplayName("Hashevaynu")
            .description("The newest shiur, with a play button.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct HashevaynuWidgets: WidgetBundle {
    var body: some Widget {
        PlayerWidget()
        TodayDafWidget()
        LatestWidget()
    }
}

private extension WidgetFamily {
    var isAccessory: Bool { [.accessoryCircular, .accessoryRectangular, .accessoryInline].contains(self) }
}
