import SwiftUI

/// The Daf tab: today's daf, then every masechta, newest first.
/// (The daf-by-daf map comes in the next batch.)
struct DafView: View {
    @Environment(PlaylistStore.self) private var playlists
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @Environment(AppNavigation.self) private var nav

    private var masechtos: [Series] { playlists.playlists.filter { $0.category == "daf" } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Rabbi Avi Zakutinsky").font(.subheadline).foregroundStyle(.secondary).padding(.horizontal)
                    if let today = masechtos.first?.episodes.max(by: { Shiurim.when($0) < Shiurim.when($1) }) {
                        todayCard(today).padding(.horizontal).padding(.top, 14)
                    }
                    SectionHeader(title: "Daf map", note: "\(masechtos.count) masechtos")
                    ForEach(masechtos) { m in
                        NavigationLink(value: m) { masechtaRow(m) }.buttonStyle(.plain)
                        Divider().padding(.leading, 72)
                    }
                }
                .padding(.bottom, 24)
            }
            .navigationTitle("Daf Yomi")
            .navigationDestination(for: Series.self) { MasechtaMapView(series: $0) }
            .navigationDestination(isPresented: Binding(get: { nav.demoMap && !masechtos.isEmpty }, set: { nav.demoMap = $0 })) {
                if let m = masechtos.first { MasechtaMapView(series: m) }
            }
            .refreshable { await playlists.refresh() }
            .withMiniPlayer()
        }
    }

    private func todayCard(_ ep: Episode) -> some View {
        let playing = player.current?.id == ep.id && player.isPlaying
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("TODAY’S DAF").font(.caption.weight(.bold)).tracking(1)
                Spacer()
                Text(Shiurim.meta(ep)).font(.caption)
            }
            .opacity(0.85)
            Text(ep.title.replacingOccurrences(of: " (Daf Yomi)", with: "")).font(.title.bold())
            Button { playing ? player.pause() : player.play(ep) } label: {
                Label(playing ? "Pause" : "Play today’s daf", systemImage: playing ? "pause.fill" : "play.fill")
                    .font(.headline).padding(.horizontal, 16).frame(height: 40)
                    .background(.white, in: Capsule()).foregroundStyle(Color.appBlueFill)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.appBlueFill, in: RoundedRectangle(cornerRadius: 22))
    }

    private func masechtaRow(_ m: Series) -> some View {
        let learned = m.episodes.filter { library.progress(for: $0) == 1 }.count
        let total = DafYomi.lastDaf(m.shortName.isEmpty ? m.name : m.shortName).map { $0 - 1 } ?? m.episodes.count
        return HStack(spacing: 12) {
            PlaylistTile(series: m, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(m.shortName.isEmpty ? m.name : m.shortName).font(.headline)
                if learned > 0 {
                    ProgressView(value: Double(learned), total: Double(max(total, 1))).tint(Color.appBlue)
                    Text("\(learned) of \(total) dafim").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("\(total) dafim").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
        }
        .padding(.horizontal).padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
