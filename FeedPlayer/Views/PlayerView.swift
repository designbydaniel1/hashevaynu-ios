import SwiftUI

/// The full player, shown as a native bottom sheet. Swipe down or tap the
/// chevron to minimize it back into the mini player.
struct PlayerView: View {
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    private let rates: [Float] = [0.75, 1.0, 1.25, 1.5, 2.0]
    /// Transport icons grow with the user's text size, up to a limit that still fits.
    @ScaledMetric(relativeTo: .title) private var controlIcon: CGFloat = 30
    @ScaledMetric(relativeTo: .title) private var playButton: CGFloat = 80
    @State private var backTaps = 0
    @State private var forwardTaps = 0

    var body: some View {
        if let ep = player.current {
            GeometryReader { g in
                // Landscape (iPhone sideways, or a wide iPad sheet): artwork on the left, controls on the right.
                if g.size.width > g.size.height && g.size.width >= 600 {
                    VStack(spacing: 0) {
                        header(ep)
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
                        header(ep)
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
        }
    }

    private func artwork(_ ep: Episode, size: CGFloat) -> some View {
        Artwork(url: ep.imageURL, size: size, badge: ep.badge, tint: ep.tint)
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

    private func header(_ ep: Episode) -> some View {
        HStack {
            Color.clear.frame(width: 44, height: 44)
            Spacer()
            Text(seriesLabel(ep)).font(.footnote.weight(.semibold)).tracking(0.6).foregroundStyle(Color.appSecondary)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "chevron.down").font(.headline)
                    .frame(width: 36, height: 36)
                    .background(Color.secondary.opacity(0.12), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(.primary)
            .accessibilityLabel("Minimize player")
        }
        .padding(.top, 16)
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

/// Skip back / forward: the icon shrinks while pressed and springs back on release,
/// like Apple Podcasts. A fixed-size frame, so the row never shifts. Reduce Motion
/// keeps the size and dims it instead.
private struct ShrinkOnPress: ButtonStyle {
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
