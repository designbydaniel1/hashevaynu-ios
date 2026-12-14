import Foundation

/// Helpers that combine the podcast feed with the synced SoundCloud playlists.
enum Shiurim {
    /// Every shiur we know about, once each. Playlist copies win, since they carry
    /// the playlist cover and the exact upload time.
    @MainActor
    static func all(feed: FeedStore, playlists: PlaylistStore) -> [Episode] {
        var byId: [String: Episode] = [:]
        for ep in feed.podcast?.episodes ?? [] { byId[ep.id] = ep }
        for list in playlists.playlists {
            for ep in list.episodes {
                var merged = ep
                if let fromFeed = byId[ep.id] {
                    if merged.duration == nil { merged.duration = fromFeed.duration }
                    if merged.summary.isEmpty { merged.summary = fromFeed.summary }
                }
                byId[ep.id] = merged
            }
        }
        return byId.values.sorted { when($0) > when($1) }
    }

    static func when(_ ep: Episode) -> Date { ep.uploaded ?? ep.pubDate ?? .distantPast }

    /// A Daf Yomi shiur: in a daf playlist, or titled "… (Daf Yomi)" (a new daf the
    /// SoundCloud feed has before the playlists are synced).
    @MainActor
    static func isDaf(_ ep: Episode, playlists: PlaylistStore) -> Bool {
        ep.title.localizedCaseInsensitiveContains("(Daf Yomi)")
            || playlists.playlists.contains { $0.category == "daf" && $0.episodes.contains { $0.id == ep.id } }
    }

    /// Today's daf: the newest daf in the feed or the playlists. The playlists are only
    /// synced every few hours, so on their own they can still have yesterday's daf.
    @MainActor
    static func latestDaf(feed: FeedStore, playlists: PlaylistStore) -> Episode? {
        let synced = playlists.playlists.first { $0.category == "daf" }?.episodes.max { when($0) < when($1) }
        let live = feed.podcast?.episodes
            .filter { $0.title.localizedCaseInsensitiveContains("(Daf Yomi)") }
            .max { when($0) < when($1) }
        guard let live, when(live) > (synced.map(when) ?? .distantPast) else { return synced ?? live }
        // Prefer the playlist copy of the same shiur (cover, exact time) if there is one.
        return all(feed: feed, playlists: playlists).first { $0.id == live.id } ?? live
    }

    /// Shiurim from the last 30 days, newest first.
    @MainActor
    static func recent(feed: FeedStore, playlists: PlaylistStore) -> [Episode] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .distantPast
        return all(feed: feed, playlists: playlists).filter { when($0) >= cutoff }
    }

    static func speaker(of ep: Episode) -> String {
        ep.title.range(of: "dov elias|moonlight", options: [.regularExpression, .caseInsensitive]) != nil
            ? "R’ Dov Elias" : "Rabbi Avi Zakutinsky"
    }

    /// "Nov 27 · 28 min"
    static func meta(_ ep: Episode) -> String {
        var parts: [String] = []
        if let d = ep.uploaded ?? ep.pubDate { parts.append(d.formatted(.dateTime.month(.abbreviated).day())) }
        if let dur = ep.duration { parts.append("\(max(1, Int((dur / 60).rounded()))) min") }
        return parts.joined(separator: " · ")
    }
}
