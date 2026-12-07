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

    static func fetch() async -> WatchFeed? {
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let feed = try? JSONDecoder().decode(WatchFeed.self, from: data) else { return nil }
        try? data.write(to: cacheURL)
        return feed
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
