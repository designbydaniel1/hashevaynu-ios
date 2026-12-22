import SwiftUI

struct SeriesListView: View {
    @Environment(FeedStore.self) private var feed
    @Environment(PlaylistStore.self) private var playlists
    @Environment(AppNavigation.self) private var nav
    @Environment(\.isWide) private var wide
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var nav = nav
        NavigationStack(path: $nav.seriesPath) {
            ScrollView {
                if playlists.sections.isEmpty {
                    // Until the first playlist sync arrives: group the feed by title.
                    fallback
                } else {
                    LazyVStack(alignment: .leading, spacing: 26) {
                        SectionRow(title: "Featured", items: featured, large: true)
                        // Daf Yomi masechtos live on the Daf tab.
                        ForEach(playlists.sections.filter { $0.id != "daf" }) { section in
                            if section.id == "halacha", let halachos = playlists.playlists.first(where: \.isAssortedHalachos) {
                                spotlight(halachos)
                            }
                            if let gemara = besideYomTov, section.id == "gemara" {
                                // Drawn on Yomim Tovim's line, below.
                                if gemara.id != section.id { SectionRow(title: section.title, items: section.playlists) }
                            } else if let gemara = besideYomTov, section.id == "yomtov" {
                                HStack(alignment: .top, spacing: 0) {
                                    SectionRow(title: section.title, items: section.playlists)
                                    // Only as wide as its covers, so Yomim Tovim gets the rest.
                                    SectionRow(title: gemara.title, items: gemara.playlists)
                                        .frame(width: CGFloat(min(gemara.playlists.count, 2)) * 152 + 20)
                                }
                            } else {
                                SectionRow(title: section.title, items: section.playlists)
                            }
                        }
                        SpeakersRow(playlists: playlists.playlists)
                        TopicsSection()
                    }
                    .padding(.vertical, 8)
                }
            }
            .appRefreshable()
            .navigationTitle("Series")
            .navigationDestination(for: Series.self) { SeriesDetailView(series: $0).id($0) }
            .navigationDestination(for: SeriesSection.self) { SeriesSectionView(section: $0).id($0) }
            .navigationDestination(for: Topic.self) { TopicView(topic: $0).id($0) }
            .navigationDestination(for: AllTopicsRoute.self) { _ in AllTopicsView() }
            .navigationDestination(for: Speaker.self) { SpeakerView(speaker: $0).id($0) }
            .withMiniPlayer()
        }
        .refreshHeader()
    }

    /// Wide windows (iPad): Gemara shares Yomim Tovim's line, when both are there.
    private var besideYomTov: PlaylistSection? {
        guard wide, !typeSize.isAccessibilitySize, playlists.sections.contains(where: { $0.id == "yomtov" }) else { return nil }
        return playlists.sections.first { $0.id == "gemara" }
    }

    /// The Halacha Q&A card. On wide windows (iPad) today's daf sits beside it, the same size.
    @ViewBuilder private func spotlight(_ halachos: Series) -> some View {
        if wide, !typeSize.isAccessibilitySize, let daf = Shiurim.latestDaf(feed: feed, playlists: playlists) {
            HStack(spacing: 16) {
                AssortedHalachosCard(series: halachos, fill: true)
                LatestShiurCard(episode: daf, fill: true, eyebrow: "LATEST DAF", source: .playlist)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal)
        } else {
            AssortedHalachosCard(series: halachos).padding(.horizontal)
        }
    }

    /// The 5 most recently published playlists, not counting Daf Yomi.
    private var featured: [Series] {
        Array(playlists.playlists.filter { $0.category != "daf" }.pinnedThenNewest().prefix(5))
    }

    private var fallback: some View {
        let series = SeriesCatalog.build(from: feed.podcast?.episodes ?? [])
        return LazyVStack(spacing: 0) {
            ForEach(series) { s in
                NavigationLink(value: s) {
                    HStack(spacing: 14) {
                        PlaylistTile(series: s, size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name).font(.headline)
                            Text("\(s.episodes.count) shiurim").font(.caption).foregroundStyle(Color.appSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Color.appSecondary)
                    }
                    .padding(.horizontal).padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay { if series.isEmpty && feed.isLoading { ProgressView() } }
    }
}

/// Identifies a whole section for its "See all" screen.
struct SeriesSection: Hashable {
    let title: String
    let items: [Series]
}

/// A section header with a horizontal row of playlist tiles.
private struct SectionRow: View {
    let title: String
    let items: [Series]
    var large = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.title3.bold())
                Text("\(items.count)").font(.subheadline).foregroundStyle(Color.appSecondary)
                Spacer()
                if items.count > 3 && !large {
                    NavigationLink("See all", value: SeriesSection(title: title, items: items))
                        .font(.subheadline.weight(.semibold))
                }
            }
            .padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(items) { s in
                        NavigationLink(value: s) { PlaylistCard(series: s, width: large ? 220 : 140) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

/// Speakers with their photos; each opens their own page.
private struct SpeakersRow: View {
    let playlists: [Series]

    private func topics(_ sp: Speaker) -> String {
        switch sp.id {
        case "avi": return "Daf Yomi, Semicha, Halacha"
        case "yehuda": return "Founding Director"
        default: return "moonLight of Emuna, Chassidus"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("By speaker").font(.title3.bold()).padding(.horizontal).padding(.bottom, 6)
            ForEach(Speaker.all) { sp in
                NavigationLink(value: sp) {
                    HStack(spacing: 12) {
                        CachedImage(url: sp.photo) { $0.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.2) }
                            .frame(width: 44, height: 44)
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(sp.name).font(.body.weight(.semibold))
                            Text(topics(sp)).font(.caption).foregroundStyle(Color.appSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Color.appSecondary)
                    }
                    .padding(.horizontal).padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider().padding(.leading, 72)
            }
        }
    }
}

/// All playlists in one section, as a two-column grid.
struct SeriesSectionView: View {
    let section: SeriesSection
    var body: some View {
        OpensAtTop {
            // Top-aligned, so a two-line title never shifts its neighbour's cover down.
            // Covers about 150-200 pt wide: two across on iPhone, more on wider screens
            // (a fixed two made each cover half the iPad's width).
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 12, alignment: .top)], spacing: 16) {
                ForEach(section.items) { s in
                    NavigationLink(value: s) { PlaylistCard(series: s, width: nil) }.buttonStyle(.plain)
                }
            }
            .padding()
        }
        .navigationTitle(section.title)
        // Search button and (before iOS 26) the mini player, like every other page.
        .withMiniPlayer()
    }
}

private struct PlaylistCard: View {
    let series: Series
    var width: CGFloat? = 140

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PlaylistTile(series: series, size: width)
            Text(series.shortName.isEmpty ? series.name : series.shortName)
                .font(.subheadline.weight(.semibold)).lineLimit(2)
            Text(series.subtitle).font(.caption).foregroundStyle(Color.appSecondary)
        }
        .frame(width: width, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Playlist artwork, or the default Hashevaynu thumbnail.
struct PlaylistTile: View {
    let series: Series
    var size: CGFloat?
    /// Defaults to the shiur covers' corners (12% of the size), up to 16 pt on big covers,
    /// so small tiles in lists aren't rounder than the shiurim beside them.
    var cornerRadius: CGFloat? = nil

    var body: some View {
        // A square that the artwork fills, so a non-square image can never stretch
        // the tile or spill out of it.
        Color.clear
            .frame(width: size, height: size)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                CachedImage(url: series.artworkURL) { $0.resizable().scaledToFill() } placeholder: { DefaultThumbnail() }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? size.map { min($0 * 0.12, 16) } ?? 16))
    }
}

/// A playlist page: cover, name and count, Play latest, then its shiurim.
struct SeriesDetailView: View {
    let series: Series
    @Environment(AudioPlayer.self) private var player
    @State private var oldestFirst = false
    @Environment(\.isWide) private var wide
    /// The open iPhone Duo held upright: a smaller cover and one column of shiurim,
    /// so rows keep a usable width beside the cover.
    @Environment(\.isTightWide) private var tight
    /// iPhone in landscape is wide but short: the cover column doesn't fit its height
    /// and two columns of rows beside it are too narrow to show titles. It keeps the
    /// one-list layout, which suits a short, wide screen.
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // By date, as the menu says (the playlist's own order is not always newest first).
        let newest = series.episodes.sorted { Shiurim.when($0) > Shiurim.when($1) }
        let eps = oldestFirst ? Array(newest.reversed()) : newest
        Group {
            if wide && heightClass != .compact {
                // Wide windows: cover and Play stay on the left, shiurim on the right
                // (one column on the open Duo held upright).
                HStack(alignment: .top, spacing: tight ? 24 : 32) {
                    VStack(alignment: .leading, spacing: 10) {
                        PlaylistTile(series: series, size: tight ? 200 : 260)
                            .shadow(color: .black.opacity(0.15), radius: 10, y: 6)
                        Text(series.name).font(.title2.bold())
                        if series.isAssortedHalachos {
                            halachosDetails
                            halachosButtons(eps).padding(.top, 4)
                        } else {
                            Text(series.subtitle).font(.subheadline).foregroundStyle(Color.appSecondary)
                            playButton(eps).padding(.top, 4)
                        }
                    }
                    .frame(width: tight ? 200 : 260, alignment: .leading)
                    .padding(.top, 20)
                    ScrollViewReader { proxy in
                    ScrollView {
                        Color.clear.frame(height: 0).id("top")
                        // Columns at least 320 pt wide, so titles get room: one on iPad portrait
                        // and the open Duo, two on iPad landscape (a fixed two cut titles short).
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 28)], spacing: 0) {
                            ForEach(eps) { ep in
                                VStack(spacing: 0) {
                                    EpisodeRow(episode: ep)
                                    Divider().padding(.leading, 68)
                                }
                            }
                        }
                        .padding(.vertical, 12)
                    }
                    .startsAtTop(proxy)
                    }
                }
                .padding(.horizontal)
                .appBackground()
            } else {
            ScrollViewReader { proxy in
            List {
                // The largest text sizes put the cover above the name, so the name and
                // Play button get the full width.
                VStack(alignment: .leading, spacing: 14) {
                (typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 16))) {
                    PlaylistTile(series: series, size: 120)
                        .shadow(color: .black.opacity(0.15), radius: 10, y: 6)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(series.name).font(.title3.bold()).lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                        if series.isAssortedHalachos {
                            halachosDetails
                        } else {
                            Text(series.subtitle).font(.subheadline).foregroundStyle(Color.appSecondary)
                            playButton(eps).padding(.top, 4)
                        }
                    }
                }
                // Full width, under the cover and name, so both pills fit on any iPhone.
                if series.isAssortedHalachos { halachosButtons(eps) }
                }
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .id("top")

                ForEach(eps) { EpisodeRow(episode: $0).listRowBackground(Color.clear) }
            }
            .listStyle(.plain)
            // Always open at the cover, wherever the page was opened from.
            .startsAtTop(proxy)
            }
            }
        }
        .navigationTitle(series.shortName.isEmpty ? series.name : series.shortName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Picker("Order", selection: $oldestFirst) {
                    Text("Newest first").tag(false)
                    Text("Oldest first").tag(true)
                }
            } label: { Image(systemName: "arrow.up.arrow.down") }
            .accessibilityLabel("Order")
        }
        // Shiurim started on this page play on through the series.
        .environment(\.playSource, .series(series.id))
        .withMiniPlayer()
    }

    @ViewBuilder private var halachosDetails: some View {
        Text("Rabbi Avi Zakutinsky · \(series.shiurCount)").font(.subheadline).foregroundStyle(Color.appSecondary)
        Text("Have a halacha question? Email Rav Avi directly.")
            .font(.footnote).foregroundStyle(Color.appSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Play and Ask, the same width side by side (stacked at the largest text sizes).
    private func halachosButtons(_ eps: [Episode]) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            if let first = eps.first {
                let playing = player.current?.id == first.id && player.isPlaying
                Button { playing ? player.pause() : player.play(first, from: .series(series.id)) } label: {
                    Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.appBlueFill, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
            Link(destination: Links.askHalacha) {
                Label {
                    Text("Ask").foregroundStyle(.primary)
                } icon: {
                    Image(systemName: "envelope.fill").foregroundStyle(Color.appBlue)
                }
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.appSurface, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1))
                .contentShape(Capsule())
            }
            // In a List row, a plain style keeps each button's tap its own.
            .buttonStyle(.plain)
            .accessibilityHint("Writes an email to Rabbi Avi")
        }
    }

    @ViewBuilder private func playButton(_ eps: [Episode]) -> some View {
        if let first = eps.first {
            // Like Play today's daf: turns into Pause while that shiur plays.
            let playing = player.current?.id == first.id && player.isPlaying
            Button { playing ? player.pause() : player.play(first, from: .series(series.id)) } label: {
                Label(playing ? "Pause" : oldestFirst ? "Play from the start" : "Play latest",
                      systemImage: playing ? "pause.fill" : "play.fill")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 14).padding(.vertical, 6).frame(minHeight: 44)
                    .background(Color.appBlueFill, in: RoundedRectangle(cornerRadius: 22))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
    }
}

extension Color {
    /// "#1D4E89" -> Color
    init?(hex: String?) {
        guard let hex, hex.hasPrefix("#"), hex.count == 7, let v = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
}
