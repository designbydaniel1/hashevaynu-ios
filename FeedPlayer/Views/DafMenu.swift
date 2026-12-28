import SafariServices
import SwiftUI

/// A tapped daf's menu, laid out like an iOS menu: names on the left, icons on the right.
struct DafMenu: View {
    let title: String
    /// The daf's text online, when there is one.
    let page: URL?
    /// Nil until the shiur is uploaded.
    let episode: Episode?
    let series: String
    let close: () -> Void

    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @Environment(DownloadStore.self) private var downloads
    @Environment(ToastCenter.self) private var toasts
    @State private var height: CGFloat = 420
    @State private var reading = false

    private var played: Bool { episode.flatMap { library.progress(for: $0) } == 1 }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                header
                group {
                    if let episode { playRow(episode) }
                    if page != nil {
                        if episode != nil { separator }
                        row("View Daf", "book") { reading = true }
                    }
                }
                if let episode { group { keepRows(episode) } }
            }
            .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 12)
            // The sheet is only as tall as what's in it.
            .background {
                GeometryReader { geo in
                    Color.clear
                        .onAppear { height = geo.size.height }
                        .onChange(of: geo.size.height) { _, h in height = h }
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(idealWidth: 340, idealHeight: height)
        .presentationDetents([.height(height), .large])
        .presentationDragIndicator(.visible)
        .fullScreenCover(isPresented: $reading) {
            if let page { SafariPage(url: page).ignoresSafeArea() }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title3.bold())
                Text(status).font(.subheadline).foregroundStyle(Color.appSecondary)
            }
            Spacer()
            Button(action: close) {
                Image(systemName: "xmark").font(.footnote.weight(.bold)).frame(width: 30, height: 30)
                    .background(Color.secondary.opacity(0.15), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.leading, 6)
    }

    /// "Not started yet · 46 min", "Played · Downloaded"
    private var status: String {
        guard let episode else { return "Coming soon" }
        let progress = library.progress(for: episode)
        var parts = [progress.map { $0 >= 1 ? "Played" : "\(Int($0 * 100))% listened" } ?? "Not started yet"]
        if downloads.status(episode) == .downloaded {
            parts.append("Downloaded")
        } else if let d = episode.duration, d > 0 {
            parts.append("\(max(1, Int((d / 60).rounded()))) min")
        }
        return parts.joined(separator: " · ")
    }

    private func playRow(_ ep: Episode) -> some View {
        let playing: Bool = player.current?.id == ep.id && player.isPlaying
        let progress: Double = library.progress(for: ep) ?? 0
        let title: String = playing ? "Pause" : progress >= 1 ? "Play Again" : progress > 0 ? "Resume" : "Play"
        return row(title, playing ? "pause" : "play") {
            if playing { player.pause() }
            else if player.current?.id == ep.id { player.play() }
            else { player.play(ep, from: .series(series)) }
            close()
        }
    }

    /// Download, Bookmark and Played: each turns into its undo once done.
    @ViewBuilder private func keepRows(_ ep: Episode) -> some View {
        switch downloads.status(ep) {
        case .none, .failed:
            row("Download", "arrow.down.circle") { done("Downloading…", "arrow.down.circle") { downloads.start(ep) } }
        case .downloading:
            row("Cancel Download", "stop.circle") { done("Download stopped", "stop.circle") { downloads.cancel(ep) } }
        case .downloaded:
            row("Remove Download", "trash", tint: .red) { done("Download removed", "trash") { downloads.remove(ep) } }
        }
        separator
        if library.isSaved(ep) {
            // Filled and blue, as on the player.
            row("Remove Bookmark", "bookmark.fill", iconTint: .appBlue) {
                done("Removed from Saved", "bookmark.slash") { library.toggleSaved(ep) }
            }
        } else {
            row("Bookmark", "bookmark") { done("Saved for later", "bookmark.fill") { library.toggleSaved(ep) } }
        }
        separator
        row(played ? "Mark as Unplayed" : "Mark as Played", played ? "minus.circle" : "checkmark.circle") {
            let now = !played
            done(now ? "Marked as played" : "Marked as unplayed", now ? "checkmark.circle" : "minus.circle") {
                library.markFinished(ep, now)
            }
        }
    }

    /// Like a menu: do it, say so, and close.
    private func done(_ message: String, _ symbol: String, _ action: () -> Void) {
        action()
        close()
        toasts.show(message, symbol: symbol)
    }

    private func group<C: View>(@ViewBuilder _ rows: () -> C) -> some View {
        VStack(spacing: 0, content: rows)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var separator: some View { Divider().padding(.horizontal, 18) }

    private func row(_ title: String, _ symbol: String, tint: Color = .primary, iconTint: Color? = nil,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: symbol).foregroundStyle(iconTint ?? tint).frame(width: 28)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 18).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A web page inside the app, with Safari's controls.
struct SafariPage: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
