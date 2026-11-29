import SwiftUI

/// The full player, shown as a native bottom sheet. Swipe down or tap the
/// chevron to minimize it back into the mini player.
struct PlayerView: View {
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    private let rates: [Float] = [0.75, 1.0, 1.25, 1.5, 2.0]

    var body: some View {
        @Bindable var player = player
        if let ep = player.current {
            VStack(spacing: 0) {
                header(ep)
                Spacer(minLength: 12)
                Artwork(url: ep.imageURL, size: 300, badge: ep.badge, tint: ep.tint)
                    .shadow(color: .black.opacity(0.2), radius: 20, y: 12)
                    .scaleEffect(player.isPlaying ? 1 : 0.9)
                    .animation(.spring(duration: 0.35, bounce: 0.3), value: player.isPlaying)
                Spacer(minLength: 12)
                VStack(spacing: 4) {
                    Text(ep.title).font(.title3.bold()).multilineTextAlignment(.center).lineLimit(3)
                    Text([Shiurim.speaker(of: ep), Shiurim.meta(ep).components(separatedBy: " · ").first ?? ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                VStack(spacing: 4) {
                    Slider(value: $player.currentTime, in: 0...max(player.duration, 1),
                           onEditingChanged: { player.setScrubbing($0) })
                        .tint(Color.appBlue)
                    HStack {
                        Text(player.currentTime.clock)
                        Spacer()
                        if player.isBuffering { ProgressView().controlSize(.mini) }
                        Spacer()
                        Text("−" + max(0, player.duration - player.currentTime).clock)
                    }
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                HStack(spacing: 44) {
                    Button { player.skip(by: -15) } label: { Image(systemName: "gobackward.15").font(.system(size: 30)) }
                        .accessibilityLabel("Skip back 15 seconds")
                    Button { player.togglePlayPause() } label: {
                        SwapIcon(name: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 30))
                            .frame(width: 80, height: 80)
                            .background(Color.appBlueFill, in: Circle())
                            .foregroundStyle(.white)
                            .shadow(color: Color.appBlue.opacity(0.3), radius: 12, y: 6)
                    }
                    .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                    Button { player.skip(by: 30) } label: { Image(systemName: "goforward.30").font(.system(size: 30)) }
                        .accessibilityLabel("Skip forward 30 seconds")
                }
                .foregroundStyle(.primary)
                Spacer(minLength: 12)
                actions(ep)
                Spacer(minLength: 12)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .appBackground()
            .presentationDragIndicator(.visible)
        }
    }

    private func header(_ ep: Episode) -> some View {
        HStack {
            Color.clear.frame(width: 36, height: 36)
            Spacer()
            Text(seriesLabel(ep)).font(.footnote.weight(.semibold)).tracking(0.6).foregroundStyle(.secondary)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "chevron.down").font(.headline)
                    .frame(width: 36, height: 36)
                    .background(Color.secondary.opacity(0.12), in: Circle())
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
                ActionTile { Image(systemName: "square.and.arrow.up") }.opacity(0.4)
            }
            Button { toasts.show("Downloads are coming soon", symbol: "arrow.down.circle") } label: {
                ActionTile { Image(systemName: "arrow.down.to.line") }
            }
            .accessibilityLabel("Download")
            Button {
                library.toggleSaved(ep)
                let saved = library.isSaved(ep)
                toasts.show(saved ? "Saved for later" : "Removed from Saved", symbol: saved ? "bookmark.fill" : "bookmark.slash")
            } label: {
                ActionTile { SwapIcon(name: library.isSaved(ep) ? "bookmark.fill" : "bookmark") }
                    .foregroundStyle(library.isSaved(ep) ? Color.orange : .primary)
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
