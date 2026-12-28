import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private let brandBlue = Color(red: 0, green: 0x62 / 255, blue: 0xE4 / 255)

struct DafLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DafActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TODAY’S DAF").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                        Text(context.attributes.title).font(.headline).lineLimit(1)
                    }
                    Spacer()
                    PlayButton(context: context)
                }
                DafProgress(state: context.state)
            }
            .padding(16)
            .widgetURL(URL(string: "hashevaynu://daf/\(context.attributes.trackID)"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "book.fill").font(.title2).foregroundStyle(brandBlue)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.title).font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) { PlayButton(context: context) }
                DynamicIslandExpandedRegion(.bottom) { DafProgress(state: context.state) }
            } compactLeading: {
                Image(systemName: "book.fill").foregroundStyle(brandBlue)
            } compactTrailing: {
                Image(systemName: context.state.playing ? "headphones" : "pause.fill")
            } minimal: {
                Image(systemName: "book.fill").foregroundStyle(brandBlue)
            }
            .widgetURL(URL(string: "hashevaynu://daf/\(context.attributes.trackID)"))
        }
    }
}

private struct PlayButton: View {
    let context: ActivityViewContext<DafActivityAttributes>

    var body: some View {
        Button(intent: PlayShiurIntent(trackID: context.attributes.trackID)) {
            Image(systemName: context.state.playing ? "pause.fill" : "headphones")
                .font(.headline).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(brandBlue, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(context.state.playing ? "Pause" : "Resume")
    }
}

private struct DafProgress: View {
    let state: DafActivityAttributes.ContentState

    var body: some View {
        if state.playing, state.end > state.start {
            ProgressView(timerInterval: state.start...state.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(brandBlue)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: min(max(state.elapsed, 0), state.duration), total: max(state.duration, 1))
                    .tint(brandBlue)
                Text("\(max(1, Int(((state.duration - state.elapsed) / 60).rounded()))) min left")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
