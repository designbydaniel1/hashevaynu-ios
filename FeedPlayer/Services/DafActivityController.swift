import ActivityKit
import Foundation

/// Starts, updates and ends today's daf's Live Activity as the player changes.
@MainActor
enum DafActivityController {
    private static var sent: DafActivityAttributes.ContentState?

    static func update(current: Episode, playing: Bool, time: TimeInterval, duration: TimeInterval,
                       rate: Float, finished: Set<String>) {
        let today = Shiurim.latestDaf(feed: AppServices.feed, playlists: AppServices.playlists)
        let trackID = String(current.id.split(separator: "/").last ?? "")
        for activity in Activity<DafActivityAttributes>.activities {
            let id = activity.attributes.trackID
            // Listened to the end, or yesterday's: take it down.
            let done = finished.contains { $0.hasSuffix("/" + id) }
            let old = today.map { !$0.id.hasSuffix("/" + id) } ?? false
            if done || old {
                sent = nil
                Task { await activity.end(nil, dismissalPolicy: .immediate) }
            } else if id != trackID, activity.content.state.playing {
                // Something else is playing now: the daf is paused where it was.
                var state = activity.content.state
                if state.end > state.start {
                    let part = Date.now.timeIntervalSince(state.start) / state.end.timeIntervalSince(state.start)
                    state.elapsed = min(max(part, 0), 1) * state.duration
                }
                state.playing = false
                sent = state
                Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
            }
        }

        guard today?.id == current.id, !finished.contains(current.id), duration > 0 else { return }
        let speed = Double(max(rate, 0.1))
        let start = Date.now.addingTimeInterval(-time / speed)
        let state = DafActivityAttributes.ContentState(
            playing: playing, elapsed: time, duration: duration,
            start: start, end: start.addingTimeInterval(duration / speed))

        if let activity = Activity<DafActivityAttributes>.activities.first(where: { $0.attributes.trackID == trackID }) {
            // iOS limits how often these may change, so only send a real difference.
            if let last = sent, last.playing == playing,
               playing ? abs(last.end.timeIntervalSince(state.end)) < 3 : abs(last.elapsed - time) < 5 { return }
            sent = state
            Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
        } else if playing, ActivityAuthorizationInfo().areActivitiesEnabled {
            sent = state
            // Fails quietly if the app isn't on screen; the next play in the app starts it.
            _ = try? Activity.request(
                attributes: DafActivityAttributes(trackID: trackID, title: current.title.replacingOccurrences(of: " (Daf Yomi)", with: "")),
                content: ActivityContent(state: state, staleDate: nil))
        }
    }
}
