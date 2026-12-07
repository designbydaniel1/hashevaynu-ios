import SwiftUI

private let brandBlue = Color(red: 0, green: 0x62 / 255, blue: 0xE4 / 255)

private func when(_ ep: Episode) -> Date { ep.uploaded ?? ep.pubDate ?? .distantPast }

private func meta(_ ep: Episode) -> String {
    var parts: [String] = []
    if let d = ep.uploaded ?? ep.pubDate { parts.append(d.formatted(.dateTime.month(.abbreviated).day())) }
    if let dur = ep.duration { parts.append("\(max(1, Int((dur / 60).rounded()))) min") }
    return parts.joined(separator: " · ")
}

/// Today's daf, the newest shiurim, then each section of playlists.
struct TVRootView: View {
    @Environment(PlaylistStore.self) private var playlists
    @Environment(TVPlayer.self) private var player
    @State private var showPlayer = false

    private var latest: [Episode] {
        var seen = Set<String>()
        return playlists.playlists.flatMap(\.episodes)
            .sorted { when($0) > when($1) }
            .filter { seen.insert($0.id).inserted }
            .prefix(20).map { $0 }
    }

    private var todayDaf: Episode? {
        playlists.playlists.first { $0.category == "daf" }?.episodes.max { when($0) < when($1) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 50) {
                    if let today = todayDaf { hero(today) }
                    if !latest.isEmpty {
                        shelf("Latest shiurim") {
                            ForEach(latest) { ep in
                                Button { play(ep) } label: { EpisodeCard(episode: ep) }
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                    ForEach(playlists.sections) { section in
                        shelf(section.title) {
                            ForEach(section.playlists) { p in
                                NavigationLink(value: p) { PlaylistCard(series: p) }
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                    if playlists.playlists.isEmpty {
                        ProgressView("Loading shiurim…").frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 40)
            }
            .navigationDestination(for: Series.self) { TVPlaylistView(series: $0, play: play) }
        }
        .fullScreenCover(isPresented: $showPlayer) { TVNowPlayingView() }
    }

    private func play(_ ep: Episode) {
        player.play(ep)
        showPlayer = true
    }

    private func hero(_ ep: Episode) -> some View {
        HStack(spacing: 50) {
            AsyncImage(url: ep.imageURL) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.1) }
                .frame(width: 360, height: 360).clipShape(RoundedRectangle(cornerRadius: 24))
            VStack(alignment: .leading, spacing: 16) {
                Text("TODAY’S DAF").font(.headline).foregroundStyle(.secondary)
                Text(ep.title.replacingOccurrences(of: " (Daf Yomi)", with: "")).font(.system(size: 64, weight: .bold))
                Text("Rabbi Avi Zakutinsky · \(meta(ep))").font(.title3).foregroundStyle(.secondary)
                Button { play(ep) } label: {
                    Label(player.current?.id == ep.id ? "Resume" : "Play today’s daf", systemImage: "play.fill")
                        .padding(.horizontal, 20)
                }
                .padding(.top, 10)
            }
        }
        .padding(.horizontal, 80)
    }

    private func shelf<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(title).font(.title2.bold()).padding(.horizontal, 80)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 40) { content() }
                    .padding(.horizontal, 80).padding(.vertical, 30)
            }
            .scrollClipDisabled()
        }
    }
}

struct EpisodeCard: View {
    let episode: Episode
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AsyncImage(url: episode.imageURL) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.1) }
                .frame(width: 300, height: 300).clipShape(RoundedRectangle(cornerRadius: 16))
                .hoverEffect(.highlight)
            Text(episode.title).font(.callout.weight(.semibold)).lineLimit(2).frame(width: 300, alignment: .leading)
            Text(meta(episode)).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct PlaylistCard: View {
    let series: Series
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AsyncImage(url: series.artworkURL) { $0.resizable().scaledToFill() } placeholder: {
                ZStack {
                    Color(hex: series.tint) ?? brandBlue
                    Text(series.badge).font(.title.bold()).foregroundStyle(.white).padding()
                }
            }
            .frame(width: 300, height: 300).clipShape(RoundedRectangle(cornerRadius: 16))
            .hoverEffect(.highlight)
            Text(series.shortName.isEmpty ? series.name : series.shortName)
                .font(.callout.weight(.semibold)).lineLimit(2).frame(width: 300, alignment: .leading)
            Text(series.subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// One playlist: every shiur, newest first.
struct TVPlaylistView: View {
    @Environment(Library.self) private var library
    let series: Series
    let play: (Episode) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 60) {
            VStack(alignment: .leading, spacing: 20) {
                PlaylistCard(series: series)
            }
            List(series.episodes.sorted { when($0) > when($1) }) { ep in
                Button { play(ep) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(ep.title).font(.headline)
                            Text(meta(ep)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let p = library.progress(for: ep), p > 0.02 {
                            ProgressView(value: p).frame(width: 120)
                        }
                    }
                }
            }
        }
        .padding(60)
    }
}

/// Full screen player. Play/Pause on the remote works anywhere on this screen.
struct TVNowPlayingView: View {
    @Environment(TVPlayer.self) private var player

    var body: some View {
        ZStack {
            if let url = player.current?.imageURL {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.black }
                    .blur(radius: 60).opacity(0.5).ignoresSafeArea()
            }
            HStack(spacing: 80) {
                AsyncImage(url: player.current?.imageURL) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.1) }
                    .frame(width: 520, height: 520).clipShape(RoundedRectangle(cornerRadius: 28))
                VStack(alignment: .leading, spacing: 24) {
                    Text(player.current?.title ?? "").font(.system(size: 52, weight: .bold)).lineLimit(3)
                    Text("Hashevaynu").font(.title3).foregroundStyle(.secondary)
                    ProgressView(value: player.duration > 0 ? min(player.currentTime / player.duration, 1) : 0)
                    HStack {
                        Text(time(player.currentTime))
                        Spacer()
                        Text("-" + time(max(0, player.duration - player.currentTime)))
                    }
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    HStack(spacing: 30) {
                        Button { player.skip(by: -15) } label: { Image(systemName: "gobackward.15") }
                            .accessibilityLabel("Back 15 seconds")
                        Button { player.togglePlayPause() } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        }
                        .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                        Button { player.skip(by: 30) } label: { Image(systemName: "goforward.30") }
                            .accessibilityLabel("Forward 30 seconds")
                        Button { player.nextRate() } label: { Text(rateText) }
                            .accessibilityLabel("Speed \(rateText)")
                    }
                    .font(.title2)
                }
                .frame(maxWidth: 900, alignment: .leading)
            }
            .padding(80)
        }
        .onPlayPauseCommand { player.togglePlayPause() }
    }

    private var rateText: String {
        let r = player.rate
        return r == r.rounded() ? "\(Int(r))×" : "\(r.formatted(.number.precision(.fractionLength(0...2))))×"
    }

    private func time(_ t: Double) -> String {
        let s = Int(t.isFinite ? t : 0)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

private extension Color {
    /// "#1D4E89" → Color, for playlists without artwork.
    init?(hex: String?) {
        guard var h = hex?.trimmingCharacters(in: .whitespaces), !h.isEmpty else { return nil }
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        self.init(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
