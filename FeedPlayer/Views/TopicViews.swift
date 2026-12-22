import SwiftUI

/// A topic tile: just the name and how many shiurim.
struct TopicTile: View {
    let topic: Topic
    @Environment(PlaylistStore.self) private var playlists

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(topic.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(2)
            Text("\(TopicIndex.count(topic, in: playlists).formatted()) shiurim").font(.caption).foregroundStyle(Color.appSecondary)
        }
        // Fills the row's height, so a one-line tile matches a two-line neighbour.
        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.secondary.opacity(0.15)))
    }
}

/// A grid of topics: two columns, four when the window is wide (three on the open
/// iPhone Duo held upright).
struct TopicGrid: View {
    let topics: [Topic]
    /// When set (Search), tapping a topic calls this instead of opening its page.
    var onSelect: ((Topic) -> Void)? = nil
    @Environment(\.isWide) private var wide
    @Environment(\.isTightWide) private var tight
    var body: some View {
        // A plain Grid, not LazyVGrid: its rows take the tallest tile's height and
        // every tile in the row stretches to match. There are only a couple dozen topics.
        let columns = !wide ? 2 : tight ? 3 : 4
        let rows = stride(from: 0, to: topics.count, by: columns).map { Array(topics[$0..<min($0 + columns, topics.count)]) }
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(rows, id: \.first!.id) { row in
                GridRow {
                    ForEach(row) { t in
                        Group {
                            if let onSelect {
                                Button { onSelect(t) } label: { TopicTile(topic: t) }
                            } else {
                                NavigationLink(value: t) { TopicTile(topic: t) }
                            }
                        }
                        .buttonStyle(.plain)
                        .frame(maxHeight: .infinity)
                    }
                    // Keep a short last row's tiles the same width as the rest.
                    ForEach(row.count..<columns, id: \.self) { _ in Color.clear.gridCellUnsizedAxes([.horizontal, .vertical]) }
                }
            }
        }
    }
}

/// Series tab section: every topic, biggest first.
struct TopicsSection: View {
    @Environment(PlaylistStore.self) private var playlists

    var body: some View {
        let ranked = TopicIndex.ranked(in: playlists)
        if !ranked.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Topics").font(.title3.bold())
                    Text("\(ranked.count)").font(.subheadline).foregroundStyle(Color.appSecondary)
                    Spacer()
                }
                TopicGrid(topics: ranked)
            }
            .padding(.horizontal)
        }
    }
}

/// Value for the All Topics screen, so it is pushed by value like everything else on
/// the stack (a closure link inside the lazy Series list kept popping back to it).
struct AllTopicsRoute: Hashable, Codable {}

struct AllTopicsView: View {
    @Environment(PlaylistStore.self) private var playlists
    var body: some View {
        OpensAtTop {
            VStack(alignment: .leading, spacing: 14) {
                Text("Shiurim grouped by subject, across every playlist").font(.subheadline).foregroundStyle(Color.appSecondary)
                TopicGrid(topics: TopicIndex.ranked(in: playlists))
            }
            .padding()
        }
        .navigationTitle("Topics")
        .withMiniPlayer()
    }
}

/// One topic: its playlists, then every shiur, newest first, with filters by kind.
struct TopicView: View {
    let topic: Topic
    @Environment(PlaylistStore.self) private var playlists
    @State private var filter = "all"

    var body: some View {
        let hits = TopicIndex.hits(topic, in: playlists)
        let kinds = filters(for: hits)
        let shown = filter == "all" ? hits : hits.filter { $0.playlist.category == filter }
        let lists = grouped(shown)
        ScrollViewReader { proxy in
        List {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(hits.count.formatted()) shiurim · \(grouped(hits).count) playlists")
                    .font(.subheadline).foregroundStyle(Color.appSecondary)
                if kinds.count > 2 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(kinds, id: \.0) { id, label in
                                Button(label) { withAnimation(.snappy) { filter = id } }
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14).frame(height: 34)
                                    .background(filter == id ? Color.primary : Color.secondary.opacity(0.12), in: Capsule())
                                    .foregroundStyle(filter == id ? Color.appBackground : .primary)
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 10)
                }
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            .id("top")

            if lists.count > 1 {
                Text("Playlists").font(.title3.bold())
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 18, leading: 16, bottom: 4, trailing: 16))
                Group {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(lists, id: \.0.id) { list, n in
                                NavigationLink(value: list) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        PlaylistTile(series: list, size: 120)
                                        Text(list.shortName.isEmpty ? list.name : list.shortName)
                                            .font(.subheadline.weight(.semibold)).lineLimit(2)
                                        Text(n == list.episodes.count ? "\(n) shiurim" : "\(n) about \(topic.name)")
                                            .font(.caption).foregroundStyle(Color.appSecondary)
                                    }
                                    .frame(width: 120, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 0))
                }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }

            HStack(alignment: .firstTextBaseline) {
                Text("Shiurim").font(.title3.bold())
                Spacer()
                Text("Newest first").font(.subheadline).foregroundStyle(Color.appSecondary)
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 18, leading: 16, bottom: 4, trailing: 16))
            ForEach(shown, id: \.episode.id) { EpisodeRow(episode: $0.episode).listRowBackground(Color.clear) }
        }
        .listStyle(.plain)
        .startsAtTop(proxy)
        // A new filter starts its list from the top too.
        .onChange(of: filter) { withAnimation { proxy.scrollTo("top", anchor: .top) } }
        }
        .navigationTitle(topic.name)
        .withMiniPlayer()
    }

    /// Playlists covering this topic, biggest first, with how many shiurim each has here.
    private func grouped(_ hits: [TopicIndex.Hit]) -> [(Series, Int)] {
        var counts: [String: (Series, Int)] = [:]
        for h in hits { counts[h.playlist.id, default: (h.playlist, 0)].1 += 1 }
        return counts.values.sorted { $0.1 > $1.1 }
    }

    private func filters(for hits: [TopicIndex.Hit]) -> [(String, String)] {
        let names = ["halacha": "Halacha", "machshava": "Machshava", "yomtov": "Yomim Tovim", "gemara": "Gemara"]
        let present = Set(hits.map(\.playlist.category))
        return [("all", "All")] + ["halacha", "machshava", "yomtov", "gemara"].filter(present.contains).map { ($0, names[$0]!) }
    }
}
