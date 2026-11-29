import SwiftUI

struct EpisodeRow: View {
    let episode: Episode
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @Environment(DownloadStore.self) private var downloads

    private var isCurrent: Bool { player.current?.id == episode.id }

    var body: some View {
        // Tap the row (or its play button) to play. Saving happens in the player.
        Button { player.play(episode) } label: { content }
            .buttonStyle(.plain)
            .swipeActions(edge: .leading) {
                if let link = episode.link {
                    ShareLink(item: link, subject: Text(episode.title), message: Text(episode.title)) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .tint(.blue)
                }
            }
            .contextMenu {
                Button { player.play(episode) } label: { Label("Play", systemImage: "play") }
                if let link = episode.link {
                    ShareLink(item: link, subject: Text(episode.title), message: Text(episode.title)) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                }
                let done = library.progress(for: episode) == 1
                Button { library.markFinished(episode, !done) } label: {
                    done ? Label("Mark as Unplayed", systemImage: "circle")
                         : Label("Mark as Played", systemImage: "checkmark.circle")
                }
            }
    }

    private var content: some View {
        HStack(spacing: 12) {
            Artwork(url: episode.imageURL, size: 56, badge: episode.badge, tint: episode.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(episode.title)
                    .font(.headline)
                    .foregroundStyle(isCurrent ? Color.appBlue : .primary)
                    .lineLimit(2)
                Text(Shiurim.meta(episode) + (downloads.status(episode) == .downloaded ? " · Downloaded" : ""))
                .font(.caption).foregroundStyle(.secondary)
                progressBar
                    .motion(Motion.check, value: library.progress(for: episode) == 1)
            }
            Spacer()
            Button {
                isCurrent ? player.togglePlayPause() : player.play(episode)
            } label: {
                SwapIcon(name: isCurrent && player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.callout)
                    .foregroundStyle(Color.appBlue)
                    .frame(width: 36, height: 36)
                    .background(Color.secondary.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCurrent && player.isPlaying ? "Pause" : "Play")
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }

    @ViewBuilder private var progressBar: some View {
        if let p = library.progress(for: episode) {
            if p >= 1 {
                Label("Played", systemImage: "checkmark.circle.fill")
                    .font(.caption2).foregroundStyle(.secondary)
                    .transition(.successCheck)
            } else {
                ProgressView(value: p).tint(Color.appBlue).frame(maxWidth: 120)
            }
        }
    }
}

struct Artwork: View {
    let url: URL?
    let size: CGFloat
    /// Designed tile shown when there is no artwork.
    var badge: String? = nil
    var tint: String? = nil

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            if let badge, url == nil {
                ZStack {
                    Color(hex: tint) ?? Color.appBlue
                    Text(badge).font(.system(size: size * 0.32, weight: .heavy)).foregroundStyle(.white)
                }
            } else {
                ZStack {
                    Color.secondary.opacity(0.2)
                    Image(systemName: "music.note").foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.12))
    }
}
