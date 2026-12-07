import Foundation

/// The app's shared stores, made once. The phone screens and the CarPlay screens
/// use the same player, library and playlists, so what plays in the car is
/// what the phone shows, and the other way round.
@MainActor
enum AppServices {
    static let library = Library()
    static let player = AudioPlayer(library: library)
    static let feed = FeedStore()
    static let playlists = PlaylistStore()
    static let downloads = DownloadStore()
}
