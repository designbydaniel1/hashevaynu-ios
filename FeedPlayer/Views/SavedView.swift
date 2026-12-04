import SwiftUI

/// Saved shiurim, and shiurim downloaded to play offline.
struct SavedView: View {
    @Environment(Library.self) private var library
    @Environment(DownloadStore.self) private var downloads
    @Environment(FeedStore.self) private var feed
    @State private var showing = Kind.saved

    enum Kind: String, CaseIterable { case saved = "Saved", downloaded = "Downloaded" }

    var body: some View {
        let items = showing == .saved ? library.saved : downloads.downloaded
        NavigationStack {
            List {
                Picker("Show", selection: $showing) {
                    ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                ForEach(items) { ep in
                    EpisodeRow(episode: ep)
                        .listRowBackground(Color.clear)
                        .swipeActions(edge: .trailing) {
                            if showing == .downloaded {
                                Button(role: .destructive) { downloads.remove(ep) } label: { Label("Remove", systemImage: "trash") }
                            } else {
                                Button(role: .destructive) { library.toggleSaved(ep) } label: { Label("Unsave", systemImage: "bookmark.slash") }
                            }
                        }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Saved")
            .refreshable { await feed.refresh() }
            .overlay {
                if items.isEmpty {
                    if showing == .saved {
                        ContentUnavailableView("Nothing saved yet", systemImage: "bookmark",
                            description: Text("Tap the bookmark in the player to save a shiur for later.").foregroundColor(Color.appSecondary))
                    } else {
                        ContentUnavailableView("No downloads yet", systemImage: "arrow.down.circle",
                            description: Text("Tap the download button in the player to listen without a connection.").foregroundColor(Color.appSecondary))
                    }
                }
            }
            .withMiniPlayer()
        }
    }
}
