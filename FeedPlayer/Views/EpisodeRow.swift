import SwiftUI

struct EpisodeRow: View {
    let episode: Episode
    /// An extra destructive menu item, such as Unsave or Remove download.
    var removal: (label: String, symbol: String, action: () -> Void)? = nil
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @Environment(DownloadStore.self) private var downloads
    @Environment(\.playSource) private var source

    private var isCurrent: Bool { player.current?.id == episode.id }

    var body: some View {
        // Tap the row (or its play button) to play. Saving happens in the player.
        Button { player.play(episode, from: source) } label: { content }
            .buttonStyle(.plain)
            // VoiceOver reads the row as one stop: title, details and progress,
            // with Pause and Mark as Played as actions (the inner play button is hidden).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(episode.title)
            .accessibilityValue(spokenDetails)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(isCurrent && player.isPlaying ? "Now playing" : "Plays this shiur")
            .accessibilityAction(named: isCurrent && player.isPlaying ? "Pause" : "Play") {
                isCurrent ? player.togglePlayPause() : player.play(episode, from: source)
            }
            .accessibilityAction(named: library.progress(for: episode) == 1 ? "Mark as Unplayed" : "Mark as Played") {
                library.markFinished(episode, library.progress(for: episode) != 1)
            }
            .swipeActions(edge: .leading) {
                if let link = episode.link {
                    ShareLink(item: link, subject: Text(episode.title), message: Text(episode.title)) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .tint(.blue)
                }
            }
            .contextMenu {
                Button { player.play(episode, from: source) } label: { Label("Play", systemImage: "play") }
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
                if let removal {
                    Button(role: .destructive, action: removal.action) { Label(removal.label, systemImage: removal.symbol) }
                }
            }
    }

    private var spokenDetails: String {
        var parts = [Shiurim.meta(episode)]
        if downloads.status(episode) == .downloaded { parts.append("Downloaded") }
        if let p = library.progress(for: episode) {
            parts.append(p >= 1 ? "Played" : "\(Int(p * 100)) percent played")
        }
        return parts.joined(separator: ", ")
    }

    private var content: some View {
        HStack(spacing: 12) {
            Artwork(url: episode.imageURL, size: 56, badge: episode.badge, tint: episode.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(episode.title)
                    .font(.headline)
                    .foregroundStyle(isCurrent ? Color.appBlue : .primary)
                    .lineLimit(2)
                // Progress sits on the date line, so it doesn't make the row taller.
                HStack(spacing: 8) {
                    Text(Shiurim.meta(episode))
                        .font(.caption).foregroundStyle(Color.appSecondary)
                    // Downloaded: a small bookmark, the same size as the Played check.
                    if downloads.status(episode) == .downloaded {
                        Image(systemName: "bookmark.fill")
                            .font(.caption2).foregroundStyle(Color.appBlue)
                    }
                    progressBar
                        .motion(Motion.check, value: library.progress(for: episode) == 1)
                }
            }
            Spacer()
            Button {
                isCurrent ? player.togglePlayPause() : player.play(episode, from: source)
            } label: {
                Group {
                    // Loading on a slow connection: a spinner, so the tap clearly registered.
                    if isCurrent && player.isPlaying && player.isBuffering {
                        ProgressView().controlSize(.small).tint(Color.appBlue)
                    } else {
                        SwapIcon(name: isCurrent && player.isPlaying ? "pause.fill" : "play.fill")
                    }
                }
                    .font(.callout)
                    .foregroundStyle(Color.appBlue)
                    .frame(width: 36, height: 36)
                    .background(Color.secondary.opacity(0.12), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }

    @ViewBuilder private var progressBar: some View {
        if let p = library.progress(for: episode) {
            if p >= 1 {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2).foregroundStyle(Color.appBlue)
                    .transition(.successCheck)
            } else {
                InlineProgress(value: p)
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
        CachedImage(url: url) { image in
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
                    Image(systemName: "music.note").foregroundStyle(Color.appSecondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.12))
    }
}

/// A short, thin progress bar that sits on a row's date line (half the old bar's width).
struct InlineProgress: View {
    let value: Double
    var body: some View {
        ProgressView(value: min(max(value, 0), 1))
            .tint(Color.appBlue)
            .frame(width: 60)
            .scaleEffect(x: 1, y: 0.75, anchor: .center)
            .accessibilityHidden(true)
    }
}
