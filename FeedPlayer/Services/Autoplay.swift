import SwiftUI

/// Where a shiur was started from, so autoplay knows what comes next.
enum PlaySource: Equatable, Codable {
    /// The main feed (Shiurim tab, search, saved, topics, widgets): next is the
    /// shiur below it in the feed, newest first.
    case feed
    /// A playlist: next is the following shiur in that series, in the order it
    /// was given. Stops at the end, once you are caught up.
    case series(String)
    /// Whichever playlist holds this shiur (today's daf, the daf map).
    case playlist
}

/// Picks the shiur to play when one finishes. Skips ones already finished.
@MainActor
enum Autoplay {
    /// Never stops while there's anything left to hear: the next shiur from the same
    /// place (feed or series); at the end of a series, the newest shiur not yet played.
    static func next(after ep: Episode, from source: PlaySource,
                     feed: FeedStore, playlists: PlaylistStore, library: Library) -> Episode? {
        if let n = nextInPlace(after: ep, from: source, feed: feed, playlists: playlists, library: library) { return n }
        return Shiurim.all(feed: feed, playlists: playlists)
            .first { $0.id != ep.id && !library.finished.contains($0.id) }
    }

    private static func nextInPlace(after ep: Episode, from source: PlaySource,
                                    feed: FeedStore, playlists: PlaylistStore, library: Library) -> Episode? {
        switch source {
        case .feed:
            let all = Shiurim.all(feed: feed, playlists: playlists)
            guard let i = all.firstIndex(where: { $0.id == ep.id }) else { return nil }
            return all[(i + 1)...].first { !library.finished.contains($0.id) }
        case .series(let id):
            guard let list = playlists.playlists.first(where: { $0.id == id }) else {
                return nextInPlace(after: ep, from: .playlist, feed: feed, playlists: playlists, library: library)
            }
            return following(ep, in: list, library: library)
        case .playlist:
            guard let list = playlists.playlists.first(where: { $0.episodes.contains { $0.id == ep.id } }) else {
                return nextInPlace(after: ep, from: .feed, feed: feed, playlists: playlists, library: library)
            }
            return following(ep, in: list, library: library)
        }
    }

    /// The next lesson in the series: the one published after this one.
    private static func following(_ ep: Episode, in list: Series, library: Library) -> Episode? {
        let ordered = list.episodes.sorted { Shiurim.when($0) < Shiurim.when($1) }
        guard let i = ordered.firstIndex(where: { $0.id == ep.id }) else { return nil }
        return ordered[(i + 1)...].first { !library.finished.contains($0.id) }
    }
}

private struct PlaySourceKey: EnvironmentKey { static let defaultValue = PlaySource.feed }
extension EnvironmentValues {
    /// Set by a playlist page so the shiur rows on it play in series order.
    var playSource: PlaySource {
        get { self[PlaySourceKey.self] }
        set { self[PlaySourceKey.self] = newValue }
    }
}
