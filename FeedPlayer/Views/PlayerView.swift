import SwiftUI

/// The full player, shown as a native bottom sheet. Swipe down or tap the
/// chevron to minimize it back into the mini player.
struct PlayerView: View {
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @Environment(ToastCenter.self) private var toasts
    @Environment(FeedStore.self) private var feed
    @Environment(PlaylistStore.self) private var playlists
    @Environment(VideoStore.self) private var videos
    @Environment(\.dismiss) private var dismiss
    private let rates: [Float] = [0.75, 1.0, 1.25, 1.5, 2.0]
    /// Transport icons grow with the user's text size, up to a limit that still fits.
    @ScaledMetric(relativeTo: .title) private var controlIcon: CGFloat = 30
    @ScaledMetric(relativeTo: .title) private var playButton: CGFloat = 80
    @State private var backTaps = 0
    @State private var forwardTaps = 0
    /// Listen, read or watch: the listener's last choice. A shiur without a video (or
    /// anything to read) plays as audio, and the choice is kept for the next one.
    @AppStorage("player.mode") private var mode = Mode.listen
    /// Audio was started from the lock screen or headphones during a video: stay with it.
    @State private var audioElsewhere = false
    /// The daf is filling the screen.
    @State private var fullScreen = false
    /// Full screen was opened from the video, so closing it goes back there.
    @State private var videoBehindFullScreen = false
    @Environment(\.scenePhase) private var scenePhase
    /// Watching the video instead of listening. Never both: the audio stops while this is on.
    @State private var watching = false
    /// Where the video has got to, so the audio can carry on from there.
    @State private var videoTime: TimeInterval = 0
    /// Whether the video is running (not paused by the viewer), so the audio does the same.
    @State private var videoPlaying = true
    /// The daf's text size, one of `DafTextView.sizes`.
    @AppStorage("daf.textSize") private var dafTextSize = 2
    @AppStorage("daf.layout") private var dafLayout = DafReader.Layout.text

    private enum Mode: String { case listen, read, video }

    var body: some View {
        if let ep = player.current {
            let daf = Shiurim.isDaf(ep, playlists: playlists) ? DafText.reference(in: ep.title) : nil
            let video = videos.videoID(for: ep)
            let reading = mode == .read && (daf != nil || !withNotes(ep).notes.isEmpty)
            GeometryReader { g in
                if watching, let video {
                    watchingView(ep, video: video, daf: daf, size: g.size)
                } else if reading, g.size.width > g.size.height, g.size.width >= 600 {
                    // Reading in landscape: the controls beside the text, which gets the full height.
                    VStack(spacing: 8) {
                        header(ep, daf: daf, video: video, width: g.size.width)
                        HStack(spacing: 24) {
                            VStack(spacing: 14) {
                                titles(ep, align: .center)
                                scrubber
                                transport
                            }
                            .frame(width: min(320, g.size.width * 0.4))
                            .frame(maxHeight: .infinity)
                            readingPane(ep, daf: daf)
                        }
                    }
                } else if reading {
                    // Reading the daf or the description: the text gets the room, over a slim playback bar.
                    VStack(spacing: 12) {
                        header(ep, daf: daf, video: video, width: g.size.width)
                        readingPane(ep, daf: daf)
                        readingBar
                    }
                // Landscape (iPhone sideways, or a wide iPad sheet): artwork on the left, controls on the right.
                } else if g.size.width > g.size.height && g.size.width >= 600 {
                    VStack(spacing: 0) {
                        header(ep, daf: daf, video: video, width: g.size.width)
                        HStack(spacing: 40) {
                            artwork(ep, size: max(120, min(g.size.height - 120, 340)))
                            VStack(spacing: 18) {
                                titles(ep, align: .leading)
                                scrubber
                                transport
                                actions(ep)
                            }
                            .frame(maxWidth: 520)
                        }
                        .frame(maxHeight: .infinity)
                    }
                } else {
                    VStack(spacing: 0) {
                        header(ep, daf: daf, video: video, width: g.size.width)
                        Spacer(minLength: 12)
                        artwork(ep, size: min(300, g.size.width - 48))
                        Spacer(minLength: 12)
                        titles(ep, align: .center)
                        Spacer(minLength: 12)
                        scrubber
                        Spacer(minLength: 12)
                        transport
                        Spacer(minLength: 12)
                        actions(ep)
                        Spacer(minLength: 12)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .appBackground()
            // Like Apple's own players: past this size the controls ran off the screen.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .presentationDragIndicator(.visible)
            // Screenshot mode: `-demoDaf YES` opens the player on the daf's text,
            // `-demoVideo YES` on the video, `-demoNotes YES` on the description.
            .onAppear {
                let demo = UserDefaults.standard
                if demo.bool(forKey: "demoNotes") || demo.bool(forKey: "demoDaf") { mode = .read }
                if demo.bool(forKey: "demoVideo") { mode = .video }
                resumeVideo()
            }
            // The audio was started some other way (lock screen, headphones, another shiur).
            .onChange(of: player.isPlaying) { _, playing in
                if playing, watching { watching = false; audioElsewhere = true }
            }
            .onChange(of: ep.id) {
                watching = false
                audioElsewhere = false
                // After the other changes from the new shiur have landed.
                Task { resumeVideo() }
            }
            // The list of videos can arrive after the player opens.
            .onChange(of: video) { old, new in if old == nil, new != nil { resumeVideo() } }
            .onDisappear { if watching, !fullScreen { listen() } }
            .fullScreenCover(isPresented: $fullScreen, onDismiss: {
                if videoBehindFullScreen { watch() }
                videoBehindFullScreen = false
            }) {
                if let daf { FullScreenDaf(reference: daf, textSize: dafTextSize) }
            }
        }
    }

    // MARK: Video

    /// Opens on the video when that was the last choice. Only while the app is in front,
    /// so audio that carries on in the background is never stopped.
    private func resumeVideo() {
        guard mode == .video, !audioElsewhere, !fullScreen, scenePhase == .active,
              let ep = player.current, videos.videoID(for: ep) != nil else { return }
        watch()
    }

    private func select(_ new: Mode) {
        audioElsewhere = false
        if new == .video {
            mode = .video
            watch()
        } else {
            listen()
            withAnimation(.snappy) { mode = new }
        }
    }

    /// Full screen has no video on it (YouTube doesn't allow playing out of sight),
    /// so a video carries on as audio from the same place.
    private func openFullScreen() {
        videoBehindFullScreen = watching
        listen()
        fullScreen = true
    }

    /// Stops the audio and opens the video at the same place.
    private func watch() {
        guard !watching else { return }
        player.pause()
        // Finished: from the beginning, as the audio does.
        let atEnd = player.duration > 0 && player.currentTime >= player.duration - 30
        videoTime = atEnd ? 0 : player.currentTime
        videoPlaying = true
        watching = true
    }

    /// Back to the audio from where the video got to. It carries on playing, unless
    /// the video was paused.
    private func listen() {
        guard watching else { return }
        watching = false
        if videoTime > 0 { player.seek(to: videoTime) }
        if videoPlaying { player.play() } else { player.pause() }   // pausing saves the place
    }

    /// The video on top and the daf under it. No audio controls: the video has its own.
    @ViewBuilder
    private func watchingView(_ ep: Episode, video: String, daf: DafText.Reference?, size: CGSize) -> some View {
        let wide = size.width > size.height && size.width >= 600
        // Beside the daf, or across the whole screen above it (the page has 24 points each side).
        let videoWidth = wide ? min((size.width - 20) * 0.55, (size.height - 130) * 16 / 9)
                              : min(size.width + 48, size.height * 0.45 * 16 / 9)
        VStack(spacing: 12) {
            header(ep, daf: daf, video: video, width: size.width)
            // One layout for both ways round, so turning the phone doesn't restart the video.
            let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 20)) : AnyLayout(VStackLayout(spacing: 12))
            layout {
                YouTubePlayer(id: video, start: videoTime,
                              onTime: { videoTime = $0 },
                              onPlaying: { videoPlaying = $0 },
                              onError: {
                                  // Screenshot mode: YouTube turns away the build machine, so keep the page up.
                                  if UserDefaults.standard.bool(forKey: "demoVideo") { return }
                                  listen()
                                  videos.markBroken(video)
                                  toasts.show("This video isn’t available. Audio only.", symbol: "video.slash")
                              })
                    .id(video)
                    .frame(width: videoWidth, height: videoWidth * 9 / 16)
                    // Edge to edge in portrait: YouTube asks for a player at least 200 points tall.
                    .padding(.horizontal, wide ? 0 : -24)
                readingPane(ep, daf: daf)
            }
        }
    }

    /// The daf, or the shiur's description.
    @ViewBuilder
    private func readingPane(_ ep: Episode, daf: DafText.Reference?) -> some View {
        if let daf {
            // Full screen has its own copy.
            DafReader(reference: daf, textSize: dafTextSize)
        } else {
            NotesPane(episode: withNotes(ep), size: dafTextSize)
        }
    }

    /// A shiur played from a playlist or Saved may not carry its description; the feed may.
    private func withNotes(_ ep: Episode) -> Episode {
        guard ep.notes.isEmpty, let live = feed.podcast?.episodes.first(where: { $0.id == ep.id }) else { return ep }
        var copy = ep
        copy.summary = live.summary
        return copy
    }

    private func artwork(_ ep: Episode, size: CGFloat) -> some View {
        Artwork(url: ep.imageURL, size: size)
            .shadow(color: .black.opacity(0.2), radius: 20, y: 12)
            .scaleEffect(player.isPlaying ? 1 : 0.9)
            .animation(.spring(duration: 0.35, bounce: 0.3), value: player.isPlaying)
    }

    private func titles(_ ep: Episode, align: TextAlignment) -> some View {
        VStack(alignment: align == .leading ? .leading : .center, spacing: 4) {
            Text(ep.title).font(.title3.bold()).multilineTextAlignment(align).lineLimit(3)
            Text([Shiurim.speaker(of: ep), Shiurim.meta(ep).components(separatedBy: " · ").first ?? ""]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(Color.appSecondary)
        }
        .frame(maxWidth: .infinity, alignment: align == .leading ? .leading : .center)
    }

    /// Play, the scrubber and skip back, in one row under the text.
    private var readingBar: some View {
        HStack(spacing: 12) {
            Button { player.togglePlayPause() } label: {
                SwapIcon(name: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 52, height: 52)
                    .background(Color.appBlueFill, in: Circle())
                    .foregroundStyle(.white)
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            scrubber
            Button { player.skip(by: -15); backTaps += 1 } label: {
                Image(systemName: "gobackward.15").font(.title2)
            }
            .buttonStyle(ShrinkOnPress())
            .sensoryFeedback(.impact(weight: .light), trigger: backTaps)
            .accessibilityLabel("Skip back 15 seconds")
        }
        .foregroundStyle(.primary)
        .padding(10)
        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 28))
    }

    private var scrubber: some View {
        @Bindable var player = player
        return VStack(spacing: 4) {
            Slider(value: $player.currentTime, in: 0...max(player.duration, 1),
                   onEditingChanged: { player.setScrubbing($0) })
                .tint(Color.appBlue)
                .accessibilityLabel("Playback position")
                .accessibilityValue("\(player.currentTime.spoken) of \(player.duration.spoken)")
            HStack {
                Text(player.currentTime.clock)
                Spacer()
                if player.isBuffering { ProgressView().controlSize(.mini) }
                Spacer()
                Text("−" + max(0, player.duration - player.currentTime).clock)
            }
            .font(.caption.monospacedDigit()).foregroundStyle(Color.appSecondary)
            .accessibilityHidden(true)
        }
    }

    private var transport: some View {
        HStack(spacing: 44) {
            Button { player.skip(by: -15); backTaps += 1 } label: {
                Image(systemName: "gobackward.15").font(.system(size: min(controlIcon, 44)))
            }
                .buttonStyle(ShrinkOnPress())
                .sensoryFeedback(.impact(weight: .light), trigger: backTaps)
                .accessibilityLabel("Skip back 15 seconds")
            Button { player.togglePlayPause() } label: {
                SwapIcon(name: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: min(controlIcon, 44)))
                    .frame(width: min(playButton, 110), height: min(playButton, 110))
                    .background(Color.appBlueFill, in: Circle())
                    .foregroundStyle(.white)
                    .shadow(color: Color.appBlue.opacity(0.3), radius: 12, y: 6)
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            Button { player.skip(by: 30); forwardTaps += 1 } label: {
                Image(systemName: "goforward.30").font(.system(size: min(controlIcon, 44)))
            }
                .buttonStyle(ShrinkOnPress())
                .sensoryFeedback(.impact(weight: .light), trigger: forwardTaps)
                .accessibilityLabel("Skip forward 30 seconds")
        }
        .foregroundStyle(.primary)
    }

    /// Listen, read or watch on the left. On the right, text or printed page, full screen
    /// and minimize. The title only where there's room for it.
    private func header(_ ep: Episode, daf: DafText.Reference?, video: String?, width: CGFloat) -> some View {
        let hasNotes = daf == nil && !withNotes(ep).notes.isEmpty
        let shown: Mode = watching ? .video : mode == .read && (daf != nil || hasNotes) ? .read : .listen
        let dafShowing = daf != nil && shown != .listen
        return HStack(spacing: 6) {
            if daf != nil || hasNotes || video != nil {
                IconSwitch {
                    IconSegment(on: shown == .listen, label: "Listen", action: { select(.listen) }) {
                        Image(systemName: "headphones")
                    }
                    if daf != nil || hasNotes {
                        IconSegment(on: shown == .read, label: daf != nil ? "Daf" : "Description",
                                    action: { select(.read) }) {
                            Image(systemName: daf != nil ? "book" : "text.alignleft")
                        }
                    }
                    if video != nil {
                        IconSegment(on: shown == .video, label: "Video", action: { select(.video) }) {
                            Image(systemName: "play.rectangle")
                        }
                    }
                }
            }
            Text(width >= 600 ? seriesLabel(ep) : "")
                .font(.footnote.weight(.semibold)).tracking(0.6).foregroundStyle(Color.appSecondary)
                .lineLimit(1).frame(maxWidth: .infinity)
            if dafShowing {
                IconSwitch {
                    IconSegment(on: dafLayout == .text, label: "Text", action: { dafLayout = .text }) {
                        Text("א").font(.system(size: 20, weight: .bold))
                    }
                    IconSegment(on: dafLayout == .page, label: "Printed page", action: { dafLayout = .page }) {
                        Image(systemName: "doc.text")
                    }
                }
                // Left out where the row would be too tight (very narrow or zoomed screens).
                if width >= 310 {
                    Button { openFullScreen() } label: { headerIcon("arrow.up.left.and.arrow.down.right") }
                        .foregroundStyle(.primary)
                        .accessibilityLabel("Full screen")
                }
            }
            Button { dismiss() } label: { headerIcon("chevron.down") }
                .foregroundStyle(.primary)
                .accessibilityLabel("Minimize player")
        }
        .padding(.top, 16)
    }

    private func headerIcon(_ name: String) -> some View {
        Image(systemName: name).font(.headline).modifier(HeaderCircle())
    }

    /// Share, Download, Save, then Speed on the right.
    private func actions(_ ep: Episode) -> some View {
        @Bindable var player = player
        return HStack(spacing: 10) {
            if let link = ep.link {
                ShareLink(item: link, subject: Text(ep.title), message: Text(ep.title)) {
                    ActionTile { Image(systemName: "square.and.arrow.up") }
                }
                .accessibilityLabel("Share")
            } else {
                Button {} label: { ActionTile { Image(systemName: "square.and.arrow.up") } }
                    .disabled(true)
                    .opacity(0.4)
                    .accessibilityLabel("Share")
                    .accessibilityHint("Not available for this shiur")
            }
            DownloadButton(episode: ep)
            Button {
                library.toggleSaved(ep)
                let saved = library.isSaved(ep)
                toasts.show(saved ? "Saved for later" : "Removed from Saved", symbol: saved ? "bookmark.fill" : "bookmark.slash")
            } label: {
                ActionTile { SwapIcon(name: library.isSaved(ep) ? "bookmark.fill" : "bookmark") }
                    .foregroundStyle(library.isSaved(ep) ? Color.appBlue : .primary)
            }
            .accessibilityLabel(library.isSaved(ep) ? "Remove from Saved" : "Save")
            Menu {
                ForEach(rates, id: \.self) { r in
                    Button { player.rate = r } label: {
                        if r == player.rate { Label(rateLabel(r), systemImage: "checkmark") } else { Text(rateLabel(r)) }
                    }
                }
            } label: {
                ActionTile { SwapText(rateLabel(player.rate)).font(.headline) }
            }
            .accessibilityLabel("Playback speed \(rateLabel(player.rate))")
        }
        .buttonStyle(.plain)
    }

    private func seriesLabel(_ ep: Episode) -> String {
        if ep.title.localizedCaseInsensitiveContains("daf yomi") { return "DAF YOMI" }
        if ep.title.localizedCaseInsensitiveContains("mishnah berurah") { return "MISHNAH BERURAH" }
        if ep.title.localizedCaseInsensitiveContains("moonlight") { return "MOONLIGHT OF EMUNA" }
        return "NOW PLAYING"
    }

    private func rateLabel(_ r: Float) -> String { r == r.rounded() ? "\(Int(r))×" : "\(r.formatted())×" }
}

/// A small row of icons where the chosen one is filled blue.
private struct IconSwitch<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        HStack(spacing: 0) { content }
            .padding(.horizontal, 2)
            .background(Color.secondary.opacity(0.12), in: Capsule().inset(by: 3))
            // A fixed row height, so the icons don't outgrow it.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

private struct IconSegment<Icon: View>: View {
    let on: Bool
    let label: String
    let action: () -> Void
    @ViewBuilder let icon: Icon

    var body: some View {
        Button(action: action) {
            icon
                .font(.headline)
                .foregroundStyle(on ? Color.white : .primary)
                .frame(width: 38, height: 34)
                .background(on ? Color.appBlueFill : .clear, in: Capsule())
                .frame(height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The daf on the whole screen, turned sideways on iPhone so the lines are wider.
private struct FullScreenDaf: View {
    let reference: DafText.Reference
    let textSize: Int
    @Environment(AudioPlayer.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Button { player.togglePlayPause() } label: {
                    SwapIcon(name: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .background(Color.appBlueFill, in: Circle())
                        .foregroundStyle(.white)
                }
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline).modifier(HeaderCircle())
                }
                .foregroundStyle(.primary)
                .accessibilityLabel("Close full screen")
            }
            DafReader(reference: reference, textSize: textSize)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .appBackground()
        .onAppear { ScreenRotation.sideways(true) }
        .onDisappear { ScreenRotation.sideways(false) }
    }
}

/// The round grey button at the top of the player, with a full-size tap area.
private struct HeaderCircle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(width: 36, height: 36)
            .background(Color.secondary.opacity(0.12), in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// What the shiur covers: its SoundCloud description, in place of the artwork.
private struct NotesPane: View {
    let episode: Episode
    /// The same setting as the daf's text; a step smaller, since this isn't vowelled Hebrew.
    let size: Int
    private static let fonts: [Font] = [.subheadline, .body, .title3, .title2]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(episode.title).font(.headline)
                ForEach(Array(episode.noteLines.enumerated()), id: \.offset) { _, line in
                    Text(linked(line)).font(Self.fonts[min(max(size, 0), Self.fonts.count - 1)]).lineSpacing(4)
                        .textSelection(.enabled)
                        .textSizeActions()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // A new shiur starts at the top.
        .id(episode.id)
        .pinchesTextSize()
        .pinchTip()
    }

    /// Makes secure web addresses in the text tappable.
    private func linked(_ line: String) -> AttributedString {
        var out = AttributedString(line)
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        for match in detector?.matches(in: line, range: NSRange(line.startIndex..., in: line)) ?? [] {
            guard let url = match.url, url.isSecureWebLink,
                  let range = Range(match.range, in: line), let target = Range(range, in: out) else { continue }
            out[target].link = url
        }
        return out
    }
}

/// Skip back / forward: the icon shrinks while pressed and springs back on release,
/// like Apple Podcasts. A fixed-size frame, so the row never shifts. Reduce Motion
/// keeps the size and dims it instead.
struct ShrinkOnPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.8 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.5 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

/// One of the four equal buttons at the bottom of the player.
private struct ActionTile<Label: View>: View {
    @ViewBuilder let label: Label
    var body: some View {
        label
            .font(.title3)
            .frame(maxWidth: .infinity).frame(height: 52)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
    }
}

/// Download for offline listening: tap to download, tap again to cancel or remove.
private struct DownloadButton: View {
    let episode: Episode
    @Environment(DownloadStore.self) private var downloads
    @Environment(ToastCenter.self) private var toasts
    @State private var confirmRemove = false

    var body: some View {
        let status = downloads.status(episode)
        Button {
            switch status {
            case .none, .failed: downloads.start(episode)
            case .downloading: downloads.cancel(episode)
            case .downloaded: confirmRemove = true
            }
        } label: {
            ActionTile {
                switch status {
                case .downloading(let p):
                    ZStack {
                        Circle().stroke(Color.secondary.opacity(0.25), lineWidth: 3)
                        Circle().trim(from: 0, to: max(p, 0.03)).stroke(Color.appBlue, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: "stop.fill").font(.system(size: 8)).foregroundStyle(Color.appBlue)
                    }
                    .frame(width: 24, height: 24)
                case .downloaded:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.appBlue)
                case .failed:
                    Image(systemName: "exclamationmark.arrow.circlepath").foregroundStyle(Color.appWarning)
                case .none:
                    Image(systemName: "arrow.down.to.line")
                }
            }
        }
        .accessibilityLabel(label(status))
        .confirmationDialog("Remove this download?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove download", role: .destructive) {
                downloads.remove(episode)
                toasts.show("Download removed", symbol: "trash")
            }
        } message: { Text("You can download it again any time.") }
        .onChange(of: status) { old, new in
            if case .downloading = old, new == .downloaded { toasts.show("Downloaded · plays offline", symbol: "checkmark.circle.fill") }
            if new == .failed { toasts.show("Download didn’t finish. Tap to try again.", symbol: "exclamationmark.triangle") }
        }
    }

    private func label(_ s: DownloadStore.Status) -> String {
        switch s {
        case .none: return "Download"
        case .downloading(let p): return "Downloading, \(Int(p * 100)) percent. Tap to cancel"
        case .downloaded: return "Downloaded. Tap to remove"
        case .failed: return "Download failed. Tap to try again"
        }
    }
}
