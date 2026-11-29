import SwiftUI

struct SavedView: View {
    @Environment(Library.self) private var library
    @Environment(FeedStore.self) private var feed

    var body: some View {
        NavigationStack {
            List(library.saved) { EpisodeRow(episode: $0).listRowBackground(Color.clear) }
                .listStyle(.plain)
                .navigationTitle("Saved")
                .refreshable { await feed.refresh() }
                .overlay {
                    if library.saved.isEmpty {
                        ContentUnavailableView("Nothing saved yet",
                            systemImage: "bookmark",
                            description: Text("Tap the bookmark in the player to save a shiur for later."))
                    }
                }
                .withMiniPlayer()
        }
    }
}
