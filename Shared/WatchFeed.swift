import Foundation

/// data/watch.json: today's daf, the current masechta and the newest shiurim.
/// A small file made for the watch from the full playlists (scripts/make_watch_feed.py).
struct WatchFeed: Codable {
    var updated: String?
    var today: WatchShiur?
    var masechta: WatchMasechta?
    var latest: [WatchShiur]

    static let url = URL(string: "https://raw.githubusercontent.com/designbydaniel1/hashevaynu-ios/main/data/watch.json")!

    private static var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("watch.json")
    }

    /// The last copy downloaded, so the watch shows something offline.
    static func cached() -> WatchFeed? {
        // Else the copy shipped in the app.
        guard let data = (try? Data(contentsOf: cacheURL))
                ?? Bundle.main.url(forResource: "watch", withExtension: "json").flatMap({ try? Data(contentsOf: $0) })
        else { return nil }
        return try? JSONDecoder().decode(WatchFeed.self, from: data)
    }

    /// data/watch.json from GitHub, else the same thing built from the public
    /// SoundCloud feed the app reads (GitHub only serves the file while the repo is public).
    static func fetch() async -> WatchFeed? {
        if let (data, response) = try? await URLSession.shared.data(from: url),
           (response as? HTTPURLResponse)?.statusCode == 200,
           let feed = try? JSONDecoder().decode(WatchFeed.self, from: data) {
            try? data.write(to: cacheURL)
            return feed
        }
        guard let feed = await fromSoundCloud(), let data = try? JSONEncoder().encode(feed) else { return nil }
        try? data.write(to: cacheURL)
        return feed
    }

    static let soundCloudURL = URL(string: "https://feeds.soundcloud.com/users/soundcloud:users:749441560/sounds.rss")!

    private static func fromSoundCloud() async -> WatchFeed? {
        guard let (data, response) = try? await URLSession.shared.data(from: soundCloudURL),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let podcast = try? FeedParser.parse(data) else { return nil }
        // Playlist names from the last good copy, where it knows the shiur.
        let known = cached().map { feed in
            Dictionary(([feed.today].compactMap { $0 } + feed.latest + (feed.masechta?.shiurim ?? []))
                .map { ($0.id, $0.playlist) }, uniquingKeysWith: { a, _ in a })
        } ?? [:]
        let iso = ISO8601DateFormatter()
        let shiurim: [WatchShiur] = podcast.episodes
            .sorted { ($0.pubDate ?? .distantPast) > ($1.pubDate ?? .distantPast) }
            .prefix(40)
            .map { ep in
                // guid "tag:soundcloud,2010:tracks/2451085251" -> "2451085251"
                let id = ep.guid.components(separatedBy: "/").last ?? ep.guid
                let isDaf = ep.title.contains("(Daf Yomi)")
                // "Eirachin 19a-19b (Daf Yomi)" -> "Eirachin"
                let masechta = ep.title.replacingOccurrences(of: " (Daf Yomi)", with: "")
                    .split(separator: " ").dropLast().joined(separator: " ")
                return WatchShiur(
                    id: id, title: ep.title,
                    playlist: known[id] ?? (isDaf && !masechta.isEmpty ? masechta : "Hashevaynu"),
                    uploaded: ep.pubDate.map { iso.string(from: $0) },
                    duration: ep.duration, audio: ep.audioURL, artwork: ep.imageURL)
            }
        guard !shiurim.isEmpty else { return nil }
        let daf = shiurim.filter { $0.title.contains("(Daf Yomi)") }
        let masechta = daf.first.map { today in
            WatchMasechta(title: today.playlist, artwork: today.artwork,
                          shiurim: daf.filter { $0.playlist == today.playlist })
        }
        return WatchFeed(updated: iso.string(from: .now), today: daf.first, masechta: masechta, latest: shiurim)
    }
}

struct WatchMasechta: Codable, Hashable {
    var title: String
    var artwork: URL?
    var shiurim: [WatchShiur]
}

struct WatchShiur: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var playlist: String
    var uploaded: String?
    var duration: Double?
    var audio: URL
    var artwork: URL?

    /// "Eirachin 19a-19b" instead of "Eirachin 19a-19b (Daf Yomi)".
    var shortTitle: String { title.replacingOccurrences(of: " (Daf Yomi)", with: "") }

    /// "19a", the daf for a complication.
    var daf: String {
        let words = shortTitle.split(separator: " ")
        guard let last = words.last else { return "" }
        return String(last.split(separator: "-").first ?? last)
    }

    var date: Date? { uploaded.flatMap { ISO8601DateFormatter().date(from: $0) } }

    /// "Today · 38 min"
    var meta: String {
        var parts: [String] = []
        if let d = date {
            parts.append(Calendar.current.isDateInToday(d) ? "Today" : d.formatted(.dateTime.month(.abbreviated).day()))
        }
        if let duration { parts.append("\(max(1, Int((duration / 60).rounded()))) min") }
        return parts.joined(separator: " · ")
    }
}
