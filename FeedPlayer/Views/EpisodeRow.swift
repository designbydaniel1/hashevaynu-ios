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
                    .tint(Color.appBlue)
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
                    .frame(width: 40, height: 40)
                    // How far in, as a ring around the button (like the Daf map).
                    .background(ProgressRing(value: ringValue))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }

    /// Started but not finished; the shiur playing now moves with the player.
    private var ringValue: Double {
        if isCurrent, player.duration > 0 { return min(player.currentTime / player.duration, 1) }
        let p = library.progress(for: episode) ?? 0
        return p < 1 ? p : 0
    }

    /// Finished: the Played check on the date line. (Progress is the ring around play.)
    @ViewBuilder private var progressBar: some View {
        if let p = library.progress(for: episode), p >= 1 {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption2).foregroundStyle(Color.appBlue)
                .transition(.successCheck)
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
                    Color(hex: tint) ?? Color.appBlueFill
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

/// A play button's ring: a light grey track, and a brand-blue arc that fills
/// clockwise from the top as the shiur is listened to.
struct ProgressRing: View {
    let value: Double
    var lineWidth: CGFloat = 3

    var body: some View {
        let v = min(max(value, 0), 1)
        ZStack {
            Circle().fill(Color.secondary.opacity(0.12))
            Circle().strokeBorder(Color.secondary.opacity(0.2), lineWidth: lineWidth)
            if v > 0 {
                Circle()
                    .inset(by: lineWidth / 2)
                    .trim(from: 0, to: max(v, 0.02))
                    .stroke(Color.appBlue, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.3), value: v)
            }
        }
        .accessibilityHidden(true)
    }
}
