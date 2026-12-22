import SwiftUI

struct EpisodeRow: View {
    let episode: Episode
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @Environment(DownloadStore.self) private var downloads
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.playSource) private var source

    private var isCurrent: Bool { player.current?.id == episode.id }
    /// Set while the row is being swiped, so the swipe isn't also taken as a tap.
    @State private var swiping = false

    // In small typed pieces: as one chain, newer Xcodes gave up type-checking it.
    var body: some View {
        // Tap the row (or its play button) to play; swipe or long-press to save or download.
        spokenRow
            // Swipe right to save, left to download: let go past the mark and it's done
            // (on every screen, as most of them are scroll views, not Lists).
            .rowSwipe(swiping: $swiping, right: saveSwipe, left: downloadSwipe)
            // Long press: Play, Save, Download (each turns into its undo once done).
            .contextMenu { menuItems }
    }

    /// VoiceOver reads the row as one stop: title, details and progress,
    /// with Pause, Mark as Played, Save and Download as actions (the inner play button is hidden).
    private var spokenRow: some View {
        let playing: Bool = isCurrent && player.isPlaying
        let played: Bool = library.progress(for: episode) == 1
        let hint: String = playing ? "Now playing" : "Plays this shiur"
        let playName: String = playing ? "Pause" : "Play"
        let playedName: String = played ? "Mark as Unplayed" : "Mark as Played"
        let saveName: String = library.isSaved(episode) ? "Unsave" : "Save"
        let row = Button { if !swiping { player.play(episode, from: source) } } label: { content }
            .buttonStyle(.plain)
        let labelled = row
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(episode.title)
            .accessibilityValue(spokenDetails)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(hint)
        return labelled
            .accessibilityAction(named: playName) {
                if isCurrent { player.togglePlayPause() } else { player.play(episode, from: source) }
            }
            .accessibilityAction(named: playedName) { library.markFinished(episode, !played) }
            .accessibilityAction(named: saveName) { toggleSaved() }
            .accessibilityAction(named: downloadLabel) { toggleDownload() }
    }

    private var saveSwipe: RowSwipe.Action {
        let saved = library.isSaved(episode)
        let symbol: String = saved ? "bookmark.slash.fill" : "bookmark.fill"
        let tint: Color = saved ? Color.red : Color.appBlue
        return RowSwipe.Action(symbol: symbol, tint: tint, run: toggleSaved)
    }

    private var downloadSwipe: RowSwipe.Action {
        let symbol: String
        let tint: Color
        switch downloads.status(episode) {
        case .downloaded: (symbol, tint) = ("trash.fill", Color.red)
        case .downloading: (symbol, tint) = ("stop.fill", Color.red)
        case .none, .failed: (symbol, tint) = ("arrow.down.circle.fill", Color.green)
        }
        return RowSwipe.Action(symbol: symbol, tint: tint, run: toggleDownload)
    }

    @ViewBuilder private var menuItems: some View {
        Button { player.play(episode, from: source) } label: { Label("Play", systemImage: "play") }
        if library.isSaved(episode) {
            Button(role: .destructive, action: toggleSaved) { Label("Unsave", systemImage: "bookmark.slash") }
        } else {
            Button(action: toggleSaved) { Label("Save", systemImage: "bookmark") }
        }
        switch downloads.status(episode) {
        case .none, .failed:
            Button(action: toggleDownload) { Label("Download", systemImage: "arrow.down.circle") }
        case .downloading:
            Button(action: toggleDownload) { Label("Cancel Download", systemImage: "stop.circle") }
        case .downloaded:
            Button(role: .destructive, action: toggleDownload) { Label("Remove Download", systemImage: "trash") }
        }
    }

    private func toggleSaved() {
        let wasSaved = library.isSaved(episode)
        library.toggleSaved(episode)
        toasts.show(wasSaved ? "Removed from Saved" : "Saved for later", symbol: wasSaved ? "bookmark.slash" : "bookmark.fill")
    }

    /// Download it; if it's downloading, stop; if it's downloaded, remove it.
    private func toggleDownload() {
        switch downloads.status(episode) {
        case .none, .failed:
            downloads.start(episode)
            toasts.show("Downloading…", symbol: "arrow.down.circle")
        case .downloading:
            downloads.cancel(episode)
            toasts.show("Download stopped", symbol: "stop.circle")
        case .downloaded:
            downloads.remove(episode)
            toasts.show("Download removed", symbol: "trash")
        }
    }

    private var downloadLabel: String {
        switch downloads.status(episode) {
        case .none, .failed: "Download"
        case .downloading: "Cancel Download"
        case .downloaded: "Remove Download"
        }
    }

    private var spokenDetails: String {
        var parts = [Shiurim.meta(episode)]
        if downloads.status(episode) == .downloaded { parts.append("Downloaded") }
        if library.isSaved(episode) { parts.append("Saved") }
        if let p = library.progress(for: episode) {
            parts.append(p >= 1 ? "Played" : "\(Int(p * 100)) percent played")
        }
        return parts.joined(separator: ", ")
    }

    private var content: some View {
        HStack(spacing: 12) {
            Artwork(url: episode.imageURL, size: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(episode.title)
                    .font(.headline)
                    .foregroundStyle(isCurrent ? Color.appBlue : .primary)
                    .lineLimit(2)
                // Progress sits on the date line, so it doesn't make the row taller.
                HStack(spacing: 8) {
                    Text(Shiurim.meta(episode))
                        .font(.caption).foregroundStyle(Color.appSecondary)
                    badges
                        .motion(Motion.check, value: library.progress(for: episode) == 1)
                }
            }
            Spacer()
            Button {
                guard !swiping else { return }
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

    /// Downloaded, Saved and Played marks on the date line. (Progress is the ring around play.)
    private var badges: some View {
        HStack(spacing: 5) {
            if downloads.status(episode) == .downloaded {
                Image(systemName: "arrow.down.circle.fill")
            }
            if library.isSaved(episode) {
                Image(systemName: "bookmark.fill")
            }
            if let p = library.progress(for: episode), p >= 1 {
                Image(systemName: "checkmark.circle.fill")
                    .transition(.successCheck)
            }
        }
        .font(.caption2).foregroundStyle(Color.appBlue)
    }
}

struct Artwork: View {
    let url: URL?
    let size: CGFloat

    var body: some View {
        CachedImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            DefaultThumbnail()
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.12))
    }
}

/// The Hashevaynu mark on brand blue: any shiur or series with no cover, and while one loads.
struct DefaultThumbnail: View {
    var body: some View {
        Image("DefaultThumb").resizable().scaledToFill()
            .accessibilityHidden(true)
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

/// A row that slides sideways: past the mark, letting go runs that side's action,
/// with a tap of haptic feedback when the mark is crossed.
struct RowSwipe: ViewModifier {
    struct Action {
        let symbol: String
        let tint: Color
        let run: () -> Void
    }

    @Binding var swiping: Bool
    /// Shown when the row is dragged right, and left.
    let right: Action
    let left: Action

    @State private var offset: CGFloat = 0
    /// Decided at the start of each drag, so vertical scrolling is left alone.
    @State private var horizontal: Bool?
    /// Goes back to false when the finger lifts, or iOS cancels the drag.
    @GestureState private var dragging = false
    private let mark: CGFloat = 90
    /// The row moves this far for each point the finger moves.
    private let drag: CGFloat = 0.6

    private var armed: Bool { abs(offset) >= mark }

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .background { reveal.accessibilityHidden(true) }
            .simultaneousGesture(
                DragGesture(minimumDistance: 20)
                    .updating($dragging) { _, state, _ in state = true }
                    .onChanged { v in
                        swiping = true
                        if horizontal == nil {
                            horizontal = abs(v.translation.width) > abs(v.translation.height) * 1.5
                        }
                        guard horizontal == true else { return }
                        // Trails the finger, and slows down more past the mark.
                        let x = v.translation.width * drag
                        offset = abs(x) <= mark ? x : (x > 0 ? 1 : -1) * (mark + (abs(x) - mark) * 0.35)
                    }
                    .onEnded { _ in
                        if horizontal == true, armed { (offset > 0 ? right : left).run() }
                    }
            )
            .onChange(of: dragging) { _, now in
                guard !now else { return }
                horizontal = nil
                withAnimation(.spring(response: 0.55, dampingFraction: 0.9)) { offset = 0 }
            }
            // Taps count again shortly after the finger lifts, once the swipe's own has passed.
            .task(id: dragging) {
                guard !dragging, swiping else { return }
                try? await Task.sleep(for: .milliseconds(250))
                if !Task.isCancelled { swiping = false }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: armed) { _, now in now }
    }

    @ViewBuilder private var reveal: some View {
        if offset != 0 {
            let action = offset > 0 ? right : left
            let progress = min(abs(offset) / mark, 1)
            RoundedRectangle(cornerRadius: 14)
                .fill(action.tint.opacity(armed ? 1 : 0.35 + 0.45 * progress))
                .overlay(alignment: offset > 0 ? .leading : .trailing) {
                    Image(systemName: action.symbol)
                        .font(.title3.weight(.semibold)).foregroundStyle(.white)
                        .scaleEffect(armed ? 1.15 : 0.8 + 0.2 * progress)
                        .frame(width: max(abs(offset), 44))
                }
        }
    }
}

extension View {
    func rowSwipe(swiping: Binding<Bool>, right: RowSwipe.Action, left: RowSwipe.Action) -> some View {
        modifier(RowSwipe(swiping: swiping, right: right, left: left))
    }
}
