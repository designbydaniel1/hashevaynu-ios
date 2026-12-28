import SwiftUI

/// The Shiurim tab: announcement, the newest shiur, continue listening,
/// playlists and the last 30 days of shiurim.
struct HomeView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isWide) private var wide
    @Environment(FeedStore.self) private var feed
    @Environment(PlaylistStore.self) private var playlists
    @Environment(AnnouncementStore.self) private var announcements
    @Environment(Library.self) private var library
    @Environment(AppNavigation.self) private var nav

    var body: some View {
        let recent = Shiurim.recent(feed: feed, playlists: playlists)
        @Bindable var nav = nav
        NavigationStack(path: $nav.homePath) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    subtitle
                    ForEach(announcements.forHome) { a in
                        AnnouncementTile(announcement: a, dismissible: true).padding(.horizontal).padding(.top, 14)
                    }
                    if wide {
                        wideHero(recent)
                    } else if let latest = recent.first {
                        LatestShiurCard(episode: latest).padding(.horizontal).padding(.top, 14)
                    }
                    continueListening(recent)
                    playlistRow
                    latestList(recent)
                }
                .padding(.bottom, 24)
            }
            .appRefreshable()
            // Get the likeliest next plays ready, so they start fast on a slow connection.
            .task(id: recent.first?.id) {
                if let latest = recent.first { AppServices.player.prewarm(latest) }
                if let resume = startedEpisodes.first { AppServices.player.prewarm(resume) }
            }
            .navigationTitle("Hashevaynu")
            .navigationDestination(for: Series.self) { SeriesDetailView(series: $0).id($0) }
            .overlay {
                if recent.isEmpty && feed.isLoading { ProgressView() }
            }
            .withMiniPlayer()
        }
        .refreshHeader()
    }

    private var subtitle: some View {
        let total = playlists.playlists.reduce(0) { $0 + $1.episodes.count }
        return Text(playlists.playlists.isEmpty ? "Shiurim from Hashevaynu"
                    : "\(playlists.playlists.count) playlists · \(total.formatted()) shiurim")
            .font(.subheadline).foregroundStyle(Color.appSecondary)
            .padding(.horizontal)
    }

    /// Started and not finished, the one listened to last first.
    private var startedEpisodes: [Episode] {
        let order = Dictionary(library.recent.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        return Array(Shiurim.all(feed: feed, playlists: playlists)
            .filter { (library.progress(for: $0) ?? 0) > 0 && (library.progress(for: $0) ?? 0) < 1 }
            .sorted { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) }
            .prefix(10))
    }

    /// The series beside Latest Shiur on wide windows: the first pinned one, else the
    /// newest, never Daf Yomi (it has its own tab).
    private var spotlight: Series? {
        let lists = playlists.playlists.filter { $0.category != "daf" }
        return lists.first(where: \.pinned) ?? lists.pinnedThenNewest().first
    }

    /// Wide windows: the newest shiur and a pinned or featured series, the same size.
    private func wideHero(_ recent: [Episode]) -> some View {
        HStack(spacing: 20) {
            if let latest = recent.first {
                LatestShiurCard(episode: latest, fill: true)
            }
            if let series = spotlight {
                SpotlightSeriesCard(series: series)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal)
        .padding(.top, 14)
    }

    @ViewBuilder private func continueListening(_ recent: [Episode]) -> some View {
        let started = startedEpisodes
        if !started.isEmpty {
            SectionHeader(title: "Continue listening")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(started)) { ContinueCard(episode: $0) }
                }
                .padding(.horizontal)
            }
        }
    }

    @ViewBuilder private var playlistRow: some View {
        let items = Array(playlists.playlists.pinnedThenNewest().prefix(10))
        if !items.isEmpty {
            SectionHeader(title: "Playlists", action: "See all \(playlists.playlists.count)") { nav.tab = .series }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(items) { s in
                        NavigationLink(value: s) {
                            VStack(alignment: .leading, spacing: 6) {
                                PlaylistTile(series: s, size: 132)
                                Text(s.shortName.isEmpty ? s.name : s.shortName)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(s.subtitle).font(.caption).foregroundStyle(Color.appSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(width: typeSize.isAccessibilitySize ? 180 : 132, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    @ViewBuilder private func latestList(_ recent: [Episode]) -> some View {
        if !recent.isEmpty {
            SectionHeader(title: "Latest shiurim", note: "Last 30 days")
            if wide {
                // Two columns on wide windows.
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 32), GridItem(.flexible())], spacing: 0) {
                    ForEach(recent) { ep in
                        VStack(spacing: 0) {
                            EpisodeRow(episode: ep)
                            Divider().padding(.leading, 68)
                        }
                    }
                }
                .padding(.horizontal)
            } else {
                // The same spacing as the List rows on the other tabs (playlists,
                // topics, Saved): 20 pt on the sides and the list's taller rows.
                ForEach(recent) { ep in
                    EpisodeRow(episode: ep)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 7)
                    Divider().padding(.leading, 88)
                }
            }
        }
    }
}

/// "Continue listening", "Playlists  See all"
struct SectionHeader: View {
    let title: String
    var note: String? = nil
    var action: String? = nil
    var onAction: (() -> Void)? = nil

    init(title: String, note: String? = nil, action: String? = nil, onAction: (() -> Void)? = nil) {
        self.title = title; self.note = note; self.action = action; self.onAction = onAction
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.bold())
            Spacer()
            if let note { Text(note).font(.subheadline).foregroundStyle(Color.appSecondary) }
            if let action, let onAction {
                Button(action, action: onAction).font(.subheadline.weight(.semibold)).foregroundStyle(Color.appBlue)
            }
        }
        .padding(.horizontal)
        .padding(.top, 26)
        .padding(.bottom, 10)
    }
}

/// The newest upload from any playlist, Daf or otherwise.
struct LatestShiurCard: View {
    let episode: Episode
    /// Stretch to the height of the card beside it (the wide home layout).
    var fill = false
    @Environment(AudioPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let playing = player.current?.id == episode.id && player.isPlaying
        // The largest text sizes stack each row, so no word is split or cut short.
        let row = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout())
        VStack(alignment: .leading, spacing: 12) {
            row {
                Text("LATEST SHIUR").font(.caption.weight(.bold)).tracking(1)
                if !typeSize.isAccessibilitySize { Spacer() }
                Text(Shiurim.meta(episode)).font(.caption)
            }
            HStack(spacing: 14) {
                if !typeSize.isAccessibilitySize {
                    Artwork(url: episode.imageURL, size: 64)
                        .padding(2)
                        .background(.white.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                }
                Text(episode.title).font(.title3.bold()).lineLimit(typeSize.isAccessibilitySize ? nil : 3)
            }
            row {
                Text(Shiurim.speaker(of: episode)).font(.subheadline)
                if !typeSize.isAccessibilitySize { Spacer() }
                Button {
                    playing ? player.pause() : player.play(episode)
                } label: {
                    Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill")
                        .font(.headline)
                        .padding(.horizontal, 16).padding(.vertical, 6).frame(minHeight: 40)
                        .background(.white, in: Capsule())
                        .foregroundStyle(Color.appBlueFill)
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .topLeading)
        .background(Color.appBlueFill, in: RoundedRectangle(cornerRadius: 18))
    }
}

/// A pinned or featured series beside Latest Shiur on wide windows, with its newest shiur.
private struct SpotlightSeriesCard: View {
    let series: Series
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let big = typeSize.isAccessibilitySize
        let row = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout())
        let latest = series.episodes.max { Shiurim.when($0) < Shiurim.when($1) }
        VStack(alignment: .leading, spacing: 12) {
            row {
                Text(series.pinned ? "PINNED SERIES" : "FEATURED SERIES")
                    .font(.caption.weight(.bold)).tracking(1).foregroundStyle(Color.appEyebrow)
                if !big { Spacer() }
                Text(series.shiurCount).font(.caption).foregroundStyle(Color.appSecondary)
            }
            HStack(spacing: 14) {
                if !big { PlaylistTile(series: series, size: 64, cornerRadius: 64 * 0.12).padding(2) }
                Text(series.shortName.isEmpty ? series.name : series.shortName)
                    .font(.title3.bold()).lineLimit(big ? nil : 3)
            }
            Spacer(minLength: 0)
            row {
                if let latest {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(latest.title).font(.subheadline).lineLimit(1)
                        Text(Shiurim.meta(latest)).font(.caption).foregroundStyle(Color.appSecondary)
                    }
                }
                if !big { Spacer() }
                NavigationLink(value: series) {
                    Label("View", systemImage: "arrow.right")
                        .font(.headline)
                        .padding(.horizontal, 16).padding(.vertical, 6).frame(minHeight: 40)
                        .background(Color.appBlueFill, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View \(series.name)")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 18))
    }
}

/// A half-finished shiur on the home screen: cover, title, progress, play.
struct ContinueCard: View {
    let episode: Episode
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Widens with the user's text size so titles aren't cut short.
    @ScaledMetric(relativeTo: .subheadline) private var width: CGFloat = 270
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library

    private var isCurrent: Bool { player.current?.id == episode.id }

    private var progress: Double {
        if isCurrent, player.duration > 0 { return min(player.currentTime / player.duration, 1) }
        return library.progress(for: episode) ?? 0
    }

    /// "Dec 3 · 17 min left" (short enough for the card), else "Dec 3 · 38 min".
    private var details: String {
        let total = isCurrent && player.duration > 0 ? player.duration : (episode.duration ?? 0)
        guard total > 0, progress > 0, progress < 1 else { return Shiurim.meta(episode) }
        let left = max(1, Int((total * (1 - progress) / 60).rounded()))
        let day = (episode.uploaded ?? episode.pubDate).map { $0.formatted(.dateTime.month(.abbreviated).day()) + " · " } ?? ""
        return day + "\(left) min left"
    }

    var body: some View {
        HStack(spacing: 12) {
            Artwork(url: episode.imageURL, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(episode.title).font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                Text(details).font(.caption).foregroundStyle(Color.appSecondary).lineLimit(1)
            }
            Button { isCurrent ? player.togglePlayPause() : player.play(episode) } label: {
                Group {
                    if isCurrent && player.isPlaying && player.isBuffering {
                        ProgressView().controlSize(.small).tint(Color.appBlue)
                    } else {
                        SwapIcon(name: isCurrent && player.isPlaying ? "pause.fill" : "play.fill")
                    }
                }
                    .font(.callout)
                    .foregroundStyle(Color.appBlue)
                    .frame(width: 44, height: 44)
                    // The same ring as the shiur rows, a touch heavier on the card.
                    .background(ProgressRing(value: progress, lineWidth: 3.5))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCurrent && player.isPlaying ? "Pause \(episode.title)" : "Resume \(episode.title)")
        }
        .padding(12)
        .frame(width: min(width, 360))
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
        // Tapping anywhere on the card carries on listening (never pauses; the button does).
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture { isCurrent ? player.play() : player.play(episode) }
    }
}
