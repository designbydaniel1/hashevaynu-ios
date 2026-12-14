import SwiftUI

/// Saved shiurim, and shiurim downloaded to play offline.
struct SavedView: View {
    @Environment(Library.self) private var library
    @Environment(DownloadStore.self) private var downloads
    @Environment(FeedStore.self) private var feed
    @State private var showing = Kind.saved
    @Environment(\.isWide) private var wide

    enum Kind: String, CaseIterable { case saved = "Saved", downloaded = "Downloaded" }

    var body: some View {
        let items = showing == .saved ? library.saved : downloads.downloaded
        NavigationStack {
            Group {
                if wide {
                    wideGrid(items)
                } else {
                List {
                    Picker("Show", selection: $showing) {
                        ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                    if items.isEmpty {
                        emptyState
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }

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
                .appRefreshable()
                }
            }
            .navigationTitle("Saved")
            .withMiniPlayer()
        }
        .refreshHeader()
    }

    /// Shown under the switch, not over the whole page: in landscape the page is
    /// too short to center it without covering the switch.
    @ViewBuilder private var emptyState: some View {
        Group {
            if showing == .saved {
                ContentUnavailableView("Nothing saved yet", systemImage: "bookmark",
                    description: Text("Tap the bookmark in the player to save a shiur for later.").foregroundColor(Color.appSecondary))
            } else {
                ContentUnavailableView("No downloads yet", systemImage: "arrow.down.circle",
                    description: Text("Tap the download button in the player to listen without a connection.").foregroundColor(Color.appSecondary))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }

    /// Wide windows: the switch sits at the top and the list splits into two columns.
    private func wideGrid(_ items: [Episode]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Show", selection: $showing) {
                    ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 360)
                if items.isEmpty { emptyState }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 32), GridItem(.flexible())], spacing: 0) {
                    ForEach(items) { ep in
                        VStack(spacing: 0) {
                            EpisodeRow(episode: ep, removal: showing == .downloaded
                                ? (label: "Remove download", symbol: "trash", action: { downloads.remove(ep) })
                                : (label: "Unsave", symbol: "bookmark.slash", action: { library.toggleSaved(ep) }))
                            Divider().padding(.leading, 68)
                        }
                    }
                }
            }
            .padding(.horizontal)
        }
        .appRefreshable()
    }
}
