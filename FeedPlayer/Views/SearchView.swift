import SwiftUI

/// Search: opens with the keyboard up. The scope switch and browse tiles sit
/// at the top; the search field and close button sit just above the keyboard.
struct SearchView: View {
    @Environment(FeedStore.self) private var feed
    @Environment(PlaylistStore.self) private var playlists
    @Environment(AppNavigation.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var scope = Scope.all
    @FocusState private var focused: Bool
    @Environment(\.isWide) private var wide

    enum Scope: String, CaseIterable { case all = "All", shiurim = "Shiurim", playlists = "Playlists" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Picker("Search in", selection: $scope) {
                        ForEach(Scope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal).padding(.bottom, 14)
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        browse
                        Text("Topics").font(.title3.bold()).padding(.horizontal).padding(.top, 22).padding(.bottom, 10)
                        TopicGrid(topics: TopicIndex.ranked(in: playlists)).padding(.horizontal)
                    } else { results }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { searchBar }
            .navigationDestination(for: Series.self) { SeriesDetailView(series: $0) }
            .navigationDestination(for: Topic.self) { TopicView(topic: $0) }
            .toolbar(.hidden, for: .navigationBar)
            .appBackground()
            .onAppear { focused = true }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.appSecondary)
                TextField("Shiurim, dafim, playlists", text: $query)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.appSecondary) }
                        .accessibilityLabel("Clear text")
                }
            }
            .padding(.horizontal, 16).frame(height: 52)
            .glass(in: Capsule())
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 52, height: 52)
            }
            .foregroundStyle(.primary)
            .glass(in: Circle())
            .accessibilityLabel("Close search")
        }
        .padding(.horizontal, 14).padding(.bottom, 8)
    }

    private struct Tile: Identifiable { let id: String; let title: String; let color: Color; let symbol: String }
    private var tiles: [Tile] {
        [Tile(id: "daf", title: "Daf Yomi", color: .appBlue, symbol: "book"),
         Tile(id: "halacha", title: "Halacha", color: Color(hex: "#0F6B5C")!, symbol: "text.page"),
         Tile(id: "machshava", title: "Machshava & Mussar", color: Color(hex: "#4C3A8C")!, symbol: "lightbulb"),
         Tile(id: "yomtov", title: "Yomim Tovim", color: Color(hex: "#B4531A")!, symbol: "flame"),
         Tile(id: "gemara", title: "Gemara", color: Color(hex: "#1F5F8B")!, symbol: "books.vertical"),
         Tile(id: "speakers", title: "Speakers", color: Color(hex: "#475569")!, symbol: "mic")]
    }

    private var browse: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: wide ? 3 : 2), spacing: 12) {
            ForEach(tiles) { t in
                Button { open(t.id) } label: {
                    ZStack(alignment: .bottomLeading) {
                        t.color
                        Image(systemName: t.symbol).font(.system(size: 44, weight: .light))
                            .foregroundStyle(.white.opacity(0.35))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(12)
                        Text(t.title).font(.headline).foregroundStyle(.white).padding(14)
                    }
                    .frame(height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal)
    }

    private func open(_ id: String) {
        dismiss()
        switch id {
        case "daf": nav.tab = .daf
        default: nav.tab = .series
        }
    }

    @ViewBuilder private var results: some View {
        let q = query.lowercased()
        let lists = playlists.playlists.filter { $0.name.lowercased().contains(q) }
        let shiurim = Shiurim.all(feed: feed, playlists: playlists).filter { $0.title.lowercased().contains(q) }
        let topics = TopicIndex.ranked(in: playlists).filter { $0.name.lowercased().contains(q) }
        if scope != .shiurim && !topics.isEmpty {
            Text("TOPICS").font(.footnote.weight(.bold)).foregroundStyle(Color.appSecondary).padding(.horizontal)
            ForEach(topics) { t in
                NavigationLink(value: t) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.name).font(.headline)
                            Text("Topic · \(TopicIndex.count(t, in: playlists).formatted()) shiurim").font(.caption).foregroundStyle(Color.appSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal).padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 10)
        }
        if scope != .shiurim && !lists.isEmpty {
            Text("PLAYLISTS").font(.footnote.weight(.bold)).foregroundStyle(Color.appSecondary).padding(.horizontal)
            ForEach(lists.prefix(12)) { s in
                NavigationLink(value: s) {
                    HStack(spacing: 12) {
                        PlaylistTile(series: s, size: 48)
                        VStack(alignment: .leading) {
                            Text(s.name).font(.headline).lineLimit(2)
                            Text(s.subtitle).font(.caption).foregroundStyle(Color.appSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal).padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        if scope != .playlists && !shiurim.isEmpty {
            Text("SHIURIM").font(.footnote.weight(.bold)).foregroundStyle(Color.appSecondary).padding(.horizontal).padding(.top, 14)
            ForEach(shiurim.prefix(40)) { EpisodeRow(episode: $0).padding(.horizontal) }
        }
        if lists.isEmpty && shiurim.isEmpty && topics.isEmpty {
            ContentUnavailableView.search(text: query).padding(.top, 40)
        }
    }
}
