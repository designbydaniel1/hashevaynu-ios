import Foundation

/// The app's shared stores, made once. The phone screens and the CarPlay screens
/// use the same player, library and playlists, so what plays in the car is
/// what the phone shows, and the other way round.
@MainActor
enum AppServices {
    static let library = Library()
    static let player: AudioPlayer = {
        let p = AudioPlayer(library: library)
        p.nextEpisode = { ep, source in
            Autoplay.next(after: ep, from: source, feed: feed, playlists: playlists, library: library)
        }
        return p
    }()
    static let feed = FeedStore()
    static let playlists = PlaylistStore()
    static let videos = VideoStore()
    static let downloads = DownloadStore()
    static let announcements = AnnouncementStore()
}
