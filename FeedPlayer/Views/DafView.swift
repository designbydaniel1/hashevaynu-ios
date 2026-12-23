import SwiftUI

/// The Daf tab: today's daf, then every masechta, newest first.
/// (The daf-by-daf map comes in the next batch.)
struct DafView: View {
    @Environment(PlaylistStore.self) private var playlists
    @Environment(FeedStore.self) private var feed
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @Environment(AppNavigation.self) private var nav
    @Environment(\.isWide) private var wide
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Each masechta with any newer dafim from the feed (see Shiurim.withFeed).
    private var masechtos: [Series] {
        playlists.playlists.filter { $0.category == "daf" }.map { Shiurim.withFeed($0, feed: feed) }
    }
    /// The newest daf, from the feed if it has one the synced playlists don't yet.
    private var today: Episode? { Shiurim.latestDaf(feed: feed, playlists: playlists) }

    var body: some View {
        @Bindable var nav = nav
        NavigationStack(path: $nav.dafPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Rabbi Avi Zakutinsky").font(.subheadline).foregroundStyle(Color.appSecondary).padding(.horizontal)
                    if let today {
                        if wide, let current = masechtos.first {
                            // Wide windows: today's daf beside this masechta's progress.
                            HStack(alignment: .top, spacing: 20) {
                                todayCard(today, fill: true)
                                progressCard(current)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal).padding(.top, 14)
                        } else {
                            todayCard(today).padding(.horizontal).padding(.top, 14)
                        }
                    }
                    SectionHeader(title: "Daf map", note: "\(masechtos.count) masechtos")
                    if wide {
                        // As many columns as fit with each row at least 300 pt: 3 on iPad
                        // landscape, 2 on iPad portrait and iPhone landscape. A fixed 3 cut
                        // the "12 of 32 dafim" line and its bar short on the narrower ones.
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 16)], spacing: 0) {
                            ForEach(masechtos) { m in
                                VStack(spacing: 0) {
                                    NavigationLink(value: m) { masechtaRow(m) }.buttonStyle(.plain)
                                    Divider().padding(.leading, 72)
                                }
                            }
                        }
                    } else {
                        ForEach(masechtos) { m in
                            NavigationLink(value: m) { masechtaRow(m) }.buttonStyle(.plain)
                            Divider().padding(.leading, 72)
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .appRefreshable()
            .task(id: today?.id) {
                if let today { player.prewarm(today) }
            }
            .navigationTitle("Daf Yomi")
            .navigationDestination(for: Series.self) { MasechtaMapView(series: $0).id($0) }
            .navigationDestination(isPresented: Binding(get: { nav.demoMap && !masechtos.isEmpty }, set: { nav.demoMap = $0 })) {
                if let m = masechtos.first { MasechtaMapView(series: m) }
            }
            .withMiniPlayer()
        }
        .refreshHeader()
    }

    private func todayCard(_ ep: Episode, fill: Bool = false) -> some View {
        let playing = player.current?.id == ep.id && player.isPlaying
        // The largest text sizes stack the header, so "TODAY'S DAF" isn't split.
        let header = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
        return VStack(alignment: .leading, spacing: 12) {
            header {
                Text("TODAY’S DAF").font(.caption.weight(.bold)).tracking(1)
                if !typeSize.isAccessibilitySize { Spacer() }
                Text(Shiurim.meta(ep)).font(.caption)
            }
            Text(ep.title.replacingOccurrences(of: " (Daf Yomi)", with: "")).font(.title.bold())
            Button { playing ? player.pause() : player.play(ep, from: .playlist) } label: {
                Label(playing ? "Pause" : "Play today’s daf", systemImage: playing ? "pause.fill" : "play.fill")
                    .font(.headline).padding(.horizontal, 16).padding(.vertical, 6).frame(minHeight: 40)
                    .background(.white, in: RoundedRectangle(cornerRadius: 20)).foregroundStyle(Color.appBlueFill)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .topLeading)
        .background(Color.appBlueFill, in: RoundedRectangle(cornerRadius: 22))
    }

    private func counts(_ m: Series) -> (learned: Int, total: Int) {
        let learned = m.episodes.filter { library.progress(for: $0) == 1 }.count
        let total = DafYomi.lastDaf(m.shortName.isEmpty ? m.name : m.shortName).map { $0 - 1 } ?? m.episodes.count
        return (learned, total)
    }

    /// The current masechta's progress ring, beside today's daf on wide windows.
    private func progressCard(_ m: Series) -> some View {
        let (learned, total) = counts(m)
        let pct = total > 0 ? Double(learned) / Double(total) : 0
        return NavigationLink(value: m) {
            HStack(spacing: 18) {
                ZStack {
                    Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 9)
                    Circle().trim(from: 0, to: pct)
                        .stroke(Color.appBlueFill, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Int((pct * 100).rounded()))%").font(.title3.bold())
                }
                .frame(width: 92, height: 92)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("CURRENT MASECHTA").font(.caption.weight(.bold)).tracking(0.8)
                        .foregroundStyle(colorScheme == .dark ? Color.appEyebrow : Color.appSecondary)
                    Text(m.shortName.isEmpty ? m.name : m.shortName).font(.headline)
                    Text("\(learned) of \(total) dafim learned").font(.subheadline).foregroundStyle(Color.appSecondary)
                    Text("Open daf map").font(.subheadline.weight(.semibold)).foregroundStyle(Color.appBlue)
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 22))
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func masechtaRow(_ m: Series) -> some View {
        let (learned, total) = counts(m)
        return HStack(spacing: 12) {
            // Same corners as the shiur covers in the feed.
            PlaylistTile(series: m, size: 48, cornerRadius: 48 * 0.12)
            VStack(alignment: .leading, spacing: 4) {
                Text(m.shortName.isEmpty ? m.name : m.shortName).font(.headline)
                if learned > 0 {
                    // Progress on the same line as "12 of 32 dafim", half the old bar's length.
                    HStack(spacing: 8) {
                        Text("\(learned) of \(total) dafim").font(.caption).foregroundStyle(Color.appSecondary)
                        ProgressView(value: Double(learned), total: Double(max(total, 1)))
                            .tint(Color.appBlue)
                            .frame(width: 110)
                            .accessibilityHidden(true)
                    }
                } else {
                    Text("\(total) dafim").font(.caption).foregroundStyle(Color.appSecondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Color.appSecondary)
        }
        .padding(.horizontal).padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
