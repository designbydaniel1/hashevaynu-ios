import SwiftUI

/// Hashevaynu on Apple TV: today's daf, the newest shiurim and every playlist,
/// played full screen with the Siri Remote.
@main
struct HashevaynuTVApp: App {
    @State private var playlists = PlaylistStore()
    @State private var library: Library
    @State private var player: TVPlayer

    init() {
        let library = Library()
        _library = State(initialValue: library)
        _player = State(initialValue: TVPlayer(library: library))
    }

    var body: some Scene {
        WindowGroup {
            TVRootView()
                .environment(playlists)
                .environment(library)
                .environment(player)
                .task { await playlists.refresh() }
        }
    }
}
