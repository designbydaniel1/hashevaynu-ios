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

    /// A masechta's playlist plus its dafim already in the podcast feed but not yet in
    /// the playlist (the playlist sync runs every couple of hours, the feed sooner), so
    /// the Daf tab and the map show today's daf as soon as the Shiurim tab does.
    @MainActor
    static func withFeed(_ masechta: Series, feed: FeedStore) -> Series {
        let name = (masechta.shortName.isEmpty ? masechta.name : masechta.shortName).lowercased()
        let have = Set(masechta.episodes.map(\.id))
        let haveDafim = Set(masechta.episodes.compactMap { DafYomi.daf(in: $0.title) })
        let extra = (feed.podcast?.episodes ?? []).filter { ep in
            let t = ep.title.lowercased()
            guard t.hasPrefix(name), t.contains("daf yomi"), !have.contains(ep.id) else { return false }
            // The same daf under another id (feed vs SoundCloud): keep the playlist's.
            return DafYomi.daf(in: ep.title).map { !haveDafim.contains($0) } ?? false
        }
        guard !extra.isEmpty else { return masechta }
        var merged = masechta
        merged.episodes = (extra + masechta.episodes).sorted { when($0) > when($1) }
        return merged
    }

    /// "Nov 27 · 28 min", with the year for shiurim from before this year ("Dec 25, 2025").
    static func meta(_ ep: Episode) -> String {
        var parts: [String] = []
        if let d = ep.uploaded ?? ep.pubDate {
            let thisYear = Calendar.current.isDate(d, equalTo: .now, toGranularity: .year)
            parts.append(thisYear ? d.formatted(.dateTime.month(.abbreviated).day())
                                  : d.formatted(.dateTime.month(.abbreviated).day().year()))
        }
        if let dur = ep.duration { parts.append("\(max(1, Int((dur / 60).rounded()))) min") }
        return parts.joined(separator: " · ")
    }
}
