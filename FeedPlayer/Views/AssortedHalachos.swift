import SwiftUI

/// Assorted Halachos, Rabbi Avi's practical halacha Q&A series: its own header on the
/// series page, and a spotlight card on the Series tab, both with a way to ask him.
extension Series {
    var isAssortedHalachos: Bool {
        playlistID == "1521512398" || name.localizedCaseInsensitiveContains("Assorted Halachos")
    }

    /// "104 shiurim". Synced playlists carry it as their subtitle (with SoundCloud's full
    /// count); the groups worked out from the feed have other subtitles.
    var shiurCount: String {
        subtitle.hasSuffix("shiurim") ? subtitle : "\(episodes.count) shiurim"
    }
}

/// The spotlight card above the Halacha section on the Series tab.
struct AssortedHalachosCard: View {
    let series: Series
    /// Stretch to the height of the card beside it (the wide layout).
    var fill = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // The largest text sizes stack each row, so no word is split or cut short.
        let big = typeSize.isAccessibilitySize
        let row = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout())
        let buttons = big ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        VStack(alignment: .leading, spacing: 12) {
            row {
                Text("HALACHA Q&A").font(.caption.weight(.bold)).tracking(1)
                if !big { Spacer() }
                Text(series.shiurCount).font(.caption)
            }
            HStack(spacing: 14) {
                if !big {
                    PlaylistTile(series: series, size: 64, cornerRadius: 64 * 0.12)
                        .padding(2)
                        .background(.white.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Assorted Halachos").font(.title3.bold())
                    Text("Practical halacha questions answered by Rabbi Avi Zakutinsky").font(.subheadline)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            buttons {
                NavigationLink(value: series) {
                    pill("View", "arrow.right")
                        .foregroundStyle(Color.appBlueFill)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View Assorted Halachos")
                Link(destination: Links.askHalacha) {
                    pill("Ask a Question", "envelope.fill")
                        .foregroundStyle(.white)
                        .background(.white.opacity(0.16), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.45), lineWidth: 1))
                }
                .accessibilityHint("Writes an email to Rabbi Avi")
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .topLeading)
        .background(Color.appBlueFill, in: RoundedRectangle(cornerRadius: 18))
    }

    private func pill(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.headline)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Capsule())
    }
}
