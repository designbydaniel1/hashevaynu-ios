import SwiftUI

private let brandBlue = Color(red: 0, green: 0x62 / 255, blue: 0xE4 / 255)
private let lightBlue = Color(red: 0x5F / 255, green: 0xA3 / 255, blue: 1)

/// Today's daf, what's playing, the newest shiurim, and the ones saved on the watch.
struct WatchRootView: View {
    @Environment(WatchStore.self) private var store
    @Environment(WatchPlayer.self) private var player
    @State private var path: [Route] = []

    enum Route: Hashable { case nowPlaying, masechta }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if let today = store.feed?.today {
                    Section { TodayDafCard(shiur: today) { play(today) } }
                }
                if let now = player.current {
                    Section {
                        NavigationLink(value: Route.nowPlaying) {
                            Label(now.shortTitle, systemImage: player.isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                                .lineLimit(2)
                        }
                    } header: { Text("Now Playing") }
                }
                if !store.downloaded.isEmpty {
                    Section("On this watch") {
                        ForEach(store.downloaded) { ShiurRow(shiur: $0, play: play) }
                    }
                }
                if let m = store.feed?.masechta {
                    Section {
                        NavigationLink(value: Route.masechta) {
                            Label("All of \(m.title)", systemImage: "book.pages")
                        }
                    }
                }
                Section("Latest") {
                    ForEach(store.feed?.latest ?? []) { ShiurRow(shiur: $0, play: play) }
                }
                if store.feed == nil {
                    Text(store.isLoading ? "Loading shiurim…" : "Couldn’t load shiurim. Check the connection and pull down to try again.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                AutoDownloadSection()
            }
            .navigationTitle("Hashevaynu")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .nowPlaying: NowPlayingView()
                case .masechta: MasechtaView(play: play)
                }
            }
            .refreshable { await store.refresh() }
            .task { await store.refresh() }
            .onOpenURL { url in
                // The Today's Daf complication opens hashevaynu://daf/<track id>, the daf it shows.
                guard url.host == "daf" else { return }
                let id = url.pathComponents.filter { $0 != "/" }.last
                Task {
                    if let id, store.feed?.shiur(id: id) == nil { await store.refresh() }
                    if let s = id.flatMap({ store.feed?.shiur(id: $0) }) ?? store.feed?.today { play(s) }
                }
            }
        }
    }

    private func play(_ s: WatchShiur) {
        player.play(s)
        if path.last != .nowPlaying { path.append(.nowPlaying) }
    }
}

struct TodayDafCard: View {
    let shiur: WatchShiur
    let play: () -> Void

    var body: some View {
        Button(action: play) {
            VStack(alignment: .leading, spacing: 4) {
                Text("TODAY’S DAF · \(shiur.duration.map { "\(Int(($0 / 60).rounded())) MIN" } ?? "")")
                    .font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
                Text(shiur.shortTitle).font(.headline)
                Label("Play", systemImage: "play.fill").font(.footnote.weight(.semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(brandBlue))
    }
}

struct ShiurRow: View {
    @Environment(WatchStore.self) private var store
    let shiur: WatchShiur
    let play: (WatchShiur) -> Void

    var body: some View {
        Button { play(shiur) } label: {
            HStack(spacing: 8) {
                AsyncImage(url: shiur.artwork) { $0.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.3) }
                    .frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text(shiur.shortTitle).font(.footnote.weight(.semibold)).lineLimit(2)
                    Text(meta).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if store.isDownloaded(shiur) {
                    Image(systemName: "arrow.down.circle.fill").foregroundStyle(.green)
                        .accessibilityLabel("On this watch")
                }
            }
        }
        .swipeActions {
            if store.isDownloaded(shiur) {
                Button(role: .destructive) { store.remove(shiur) } label: { Label("Remove", systemImage: "trash") }
            } else {
                Button { store.download(shiur) } label: { Label("Save to watch", systemImage: "arrow.down.circle") }
                    .tint(brandBlue)
            }
        }
    }

    private var meta: String {
        if store.downloading.contains(shiur.id) { return "Saving to watch…" }
        if let p = store.progress(for: shiur), p > 0.02 { return "\(shiur.playlist) · \(Int(p * 100))% in" }
        return shiur.meta
    }
}

struct MasechtaView: View {
    @Environment(WatchStore.self) private var store
    let play: (WatchShiur) -> Void

    var body: some View {
        List(store.feed?.masechta?.shiurim ?? []) { ShiurRow(shiur: $0, play: play) }
            .navigationTitle(store.feed?.masechta?.title ?? "Daf Yomi")
    }
}

struct NowPlayingView: View {
    @Environment(WatchPlayer.self) private var player
    @Environment(WatchStore.self) private var store

    var body: some View {
        VStack(spacing: 6) {
            if let s = player.current {
                HStack(spacing: 8) {
                    AsyncImage(url: s.artwork) { $0.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.3) }
                        .frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(s.shortTitle).font(.footnote.weight(.semibold)).lineLimit(1)
                        Text(s.playlist).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                ProgressView(value: player.duration > 0 ? min(player.currentTime / player.duration, 1) : 0)
                    .tint(lightBlue)
                HStack {
                    Text(time(player.currentTime))
                    Spacer()
                    Text("-" + time(max(0, player.duration - player.currentTime)))
                }
                .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                HStack {
                    Button { player.skip(by: -15) } label: { Image(systemName: "gobackward.15").font(.title2) }
                        .buttonStyle(.plain).accessibilityLabel("Back 15 seconds")
                    Spacer()
                    Button { player.togglePlayPause() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title2)
                            .frame(width: 50, height: 50).background(brandBlue, in: Circle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                    Spacer()
                    Button { player.skip(by: 30) } label: { Image(systemName: "goforward.30").font(.title2) }
                        .buttonStyle(.plain).accessibilityLabel("Forward 30 seconds")
                }
                HStack {
                    Button { player.nextRate() } label: {
                        Text(rateText).font(.footnote.weight(.semibold))
                    }
                    .accessibilityLabel("Speed \(rateText)")
                    if !store.isDownloaded(s) {
                        Button { store.download(s) } label: { Image(systemName: "arrow.down.circle") }
                            .accessibilityLabel("Save to watch")
                    }
                }
                if let error = player.errorMessage {
                    Text(error).font(.caption2).foregroundStyle(.orange).multilineTextAlignment(.center)
                }
            } else {
                Text("Nothing playing").foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .navigationTitle("Playing")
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

/// Auto-download on the watch: today's daf and the newest shiurim saved on their own.
struct AutoDownloadSection: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        Section {
            Toggle("Auto-download", isOn: Binding(
                get: { store.autoEnabled },
                set: { on in
                    store.autoEnabled = on
                    if on { store.autoDownload() } else { store.stopAuto() }
                }))
            if store.autoEnabled {
                Picker("Keep", selection: Binding(
                    get: { store.autoKeep },
                    set: { store.autoKeep = $0; store.autoDownload() })) {
                    ForEach(WatchStore.keepChoices, id: \.self) { n in
                        Text(n == 1 ? "Latest shiur" : "Latest \(n)").tag(n)
                    }
                }
            }
        } header: {
            Text("Settings")
        } footer: {
            Text("Saves today’s daf and the newest shiurim on the watch, so they play without your iPhone. Finished ones are removed.")
        }
    }
}
