import Foundation
import Observation

/// Loads the real SoundCloud playlists that the sync job writes to data/playlists.json
/// and copies to the public hashevaynu-data repository (this one is private).
/// Topics set with SoundCloud tags ("topic: Shabbos", "notopic: Shabbos") for one shiur,
/// its own and its playlist's together. See Topics.swift.
struct TopicTags {
    var add: [String] = []
    var remove: [String] = []
}

struct PlaylistSection: Identifiable {
    let id: String
    let title: String
    let playlists: [Series]
}

@MainActor @Observable
final class PlaylistStore {
    static let url = URL(string: "https://raw.githubusercontent.com/designbydaniel1/hashevaynu-data/main/playlists.json")!

    private(set) var playlists: [Series] = []
    /// Sections for the Series tab, in order, each with its playlists.
    private(set) var sections: [PlaylistSection] = []
    /// Topic tags from SoundCloud, by shiur id.
    private(set) var topicTags: [String: TopicTags] = [:]
    /// Goes up each time new playlists arrive, so worked-out lists (topics) know to start over.
    private(set) var revision = 0

    private let cacheURL = FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("playlists.json")

    init() {
        // The last download, else the copy shipped in the app, so the Series tab
        // shows the real playlists even when the download fails.
        if let data = try? Data(contentsOf: cacheURL) { apply(Self.decode(data)) }
        if playlists.isEmpty, let url = Bundle.main.url(forResource: "playlists", withExtension: "json"),
           let data = try? Data(contentsOf: url) { apply(Self.decode(data)) }
    }

    func refresh() async {
        // Skip the phone's saved copy, so a pull to refresh gets the newest sync.
        let request = URLRequest(url: Self.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return }
        let decoded = Self.decode(data)
        guard !decoded.playlists.isEmpty else { return }
        apply(decoded)
        try? data.write(to: cacheURL)
    }

    private func apply(_ d: (playlists: [Series], categories: [(String, String)], tags: [String: TopicTags])) {
        playlists = d.playlists
        topicTags = d.tags
        revision += 1
        sections = d.categories.compactMap { id, title in
            let items = d.playlists.filter { $0.category == id }
            return items.isEmpty ? nil : PlaylistSection(id: id, title: title, playlists: items)
        }
    }

    // MARK: JSON shape written by scripts/sync_playlists.py

    private struct File: Decodable { let categories: [Category]?; let playlists: [Playlist] }
    private struct Category: Decodable { let id: String, title: String }
    private struct Playlist: Decodable {
        let id: String, title: String, link: URL?, artwork: URL?, trackCount: Int?
        let category: String?, short: String?, badge: String?, color: String?, created: String?
        let pinned: Bool?
        let topics: [String]?, notTopics: [String]?
        let tracks: [Track]
    }
    private struct Track: Decodable {
        let id: String, title: String, link: URL?, date: String?, uploaded: String?, duration: Double?, audio: URL?, artwork: URL?
        let description: String?
        let topics: [String]?, notTopics: [String]?
    }

    private static let dateFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func decode(_ data: Data) -> (playlists: [Series], categories: [(String, String)], tags: [String: TopicTags]) {
        guard let file = try? JSONDecoder().decode(File.self, from: data) else { return ([], [], [:]) }
        let categories = (file.categories ?? []).map { ($0.id, $0.title) }
        var tags: [String: TopicTags] = [:]
        for p in file.playlists {
            for t in p.tracks {
                let add = (p.topics ?? []) + (t.topics ?? []), remove = (p.notTopics ?? []) + (t.notTopics ?? [])
                guard !add.isEmpty || !remove.isEmpty else { continue }
                let id = "tag:soundcloud,2010:tracks/\(t.id)"
                tags[id, default: TopicTags()].add += add
                tags[id, default: TopicTags()].remove += remove
            }
        }
        let playlists: [Series] = file.playlists.compactMap { p in
            let episodes = p.tracks.compactMap { t -> Episode? in
                guard let audio = t.audio else { return nil }
                return Episode(
                    // Same id format as the RSS feed, so saved shiurim and resume positions match.
                    guid: "tag:soundcloud,2010:tracks/\(t.id)",
                    title: t.title, summary: t.description ?? "",
                    pubDate: t.date.flatMap(dateFormat.date(from:)),
                    duration: t.duration, audioURL: audio,
                    imageURL: t.artwork ?? p.artwork, link: t.link.flatMap { $0.isSecureWebLink ? $0 : nil },
                    badge: p.badge, tint: p.color,
                    uploaded: t.uploaded.flatMap { ISO8601DateFormatter().date(from: $0) })
            }
            guard !episodes.isEmpty else { return nil }
            let count = p.trackCount ?? episodes.count
            return Series(name: p.title, subtitle: "\(count) shiurim", symbol: "music.note.list",
                          episodes: episodes, artworkURL: p.artwork,
                          category: p.category ?? "more", badge: p.badge ?? "", tint: p.color,
                          shortName: p.short ?? p.title, created: p.created ?? "",
                          playlistID: p.id, link: p.link.flatMap { $0.isSecureWebLink ? $0 : nil }, pinned: p.pinned ?? false)
        }
        return (playlists, categories.isEmpty ? [("more", "Playlists")] : categories, tags)
    }
}
