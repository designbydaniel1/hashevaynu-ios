import Foundation

/// data/watch.json: today's daf, the current masechta and the newest shiurim.
/// A small file made for the watch from the full playlists (scripts/make_watch_feed.py).
struct WatchFeed: Codable {
    var updated: String?
    var today: WatchShiur?
    var masechta: WatchMasechta?
    var latest: [WatchShiur]

    static let url = URL(string: "https://raw.githubusercontent.com/designbydaniel1/hashevaynu-data/main/watch.json")!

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

    /// The newest shiurim. Reads two things at once: watch.json from the public
    /// hashevaynu-data repo (playlist names and covers, but only as new as the last
    /// sync, every few hours) and the public SoundCloud feed (new uploads the moment
    /// they're up). Shiurim come from the feed, named from watch.json where it knows them,
    /// so widgets and the watch don't wait for the next sync to show a new shiur.
    static func fetch() async -> WatchFeed? {
        async let syncedCopy = fromRepo()
        async let liveCopy = soundCloudPodcast()
        let (synced, podcast) = await (syncedCopy, liveCopy)
        let base = synced ?? cached()
        guard let feed = podcast.flatMap({ live(from: $0, names: base) }).map({ merged(live: $0, synced: base) }) ?? synced,
              let data = try? JSONEncoder().encode(feed) else { return nil }
        try? data.write(to: cacheURL)
        return feed
    }

    private static func fromRepo() async -> WatchFeed? {
        guard let (data, response) = try? await URLSession.shared.data(for: .fresh(url)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(WatchFeed.self, from: data)
    }

    static let soundCloudURL = URL(string: "https://feeds.soundcloud.com/users/soundcloud:users:749441560/sounds.rss")!

    private static func soundCloudPodcast() async -> Podcast? {
        // .fresh: SoundCloud lets the feed be kept for an hour, which is why widgets fell behind.
        guard let (data, response) = try? await URLSession.shared.data(for: .fresh(soundCloudURL)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? FeedParser.parse(data)
    }

    /// A shiur this feed knows, by SoundCloud track id.
    func shiur(id: String) -> WatchShiur? { known[id] }

    /// Every shiur a feed knows, by id.
    private var known: [String: WatchShiur] {
        Dictionary(([today].compactMap { $0 } + latest + (masechta?.shiurim ?? [])).map { ($0.id, $0) },
                   uniquingKeysWith: { a, _ in a })
    }

    /// The SoundCloud feed in watch.json's shape. Playlist names and covers come from
    /// `names` (the synced copy) where it knows the shiur.
    private static func live(from podcast: Podcast, names: WatchFeed?) -> WatchFeed? {
        let known = names?.known ?? [:]
        let iso = ISO8601DateFormatter()
        let shiurim: [WatchShiur] = podcast.episodes
            .sorted { ($0.pubDate ?? .distantPast) > ($1.pubDate ?? .distantPast) }
            .prefix(40)
            .map { ep in
                // guid "tag:soundcloud,2010:tracks/2451085251" -> "2451085251"
                let id = ep.guid.components(separatedBy: "/").last ?? ep.guid
                if let synced = known[id] { return synced }
                let isDaf = ep.title.contains("(Daf Yomi)")
                // "Eirachin 19a-19b (Daf Yomi)" -> "Eirachin"
                let masechta = ep.title.replacingOccurrences(of: " (Daf Yomi)", with: "")
                    .split(separator: " ").dropLast().joined(separator: " ")
                // A new daf uses its masechta's cover, as the playlists do.
                let cover = isDaf && names?.masechta?.title == masechta ? names?.masechta?.artwork : nil
                return WatchShiur(
                    id: id, title: ep.title,
                    playlist: isDaf && !masechta.isEmpty ? masechta : "Hashevaynu",
                    uploaded: ep.pubDate.map { iso.string(from: $0) },
                    duration: ep.duration, audio: ep.audioURL, artwork: cover ?? ep.imageURL)
            }
        guard !shiurim.isEmpty else { return nil }
        let daf = shiurim.filter { $0.title.contains("(Daf Yomi)") }
        let masechta = daf.first.map { today in
            WatchMasechta(title: today.playlist, artwork: today.artwork,
                          shiurim: daf.filter { $0.playlist == today.playlist })
        }
        return WatchFeed(updated: iso.string(from: .now), today: daf.first, masechta: masechta, latest: shiurim)
    }

    /// The live list of newest shiurim, keeping the synced masechta (its full list and cover)
    /// with any newer dafim from the feed added on top.
    private static func merged(live: WatchFeed, synced: WatchFeed?) -> WatchFeed {
        guard let synced else { return live }
        var result = live
        let liveToday = live.today, syncedToday = synced.today
        if let s = syncedToday, (liveToday?.date ?? .distantPast) <= (s.date ?? .distantPast) {
            // The sync is as new as the feed (or newer): its daf and masechta as they are.
            result.today = s
            result.masechta = synced.masechta
        } else if let today = liveToday, var m = synced.masechta, m.title == today.playlist {
            // Same masechta, a newer daf: put the feed's new dafim on top of the synced list.
            let have = Set(m.shiurim.map(\.id))
            let newer = (live.masechta?.shiurim ?? []).filter { !have.contains($0.id) }
            m.shiurim = newer + m.shiurim
            result.masechta = m
        }
        return result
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
