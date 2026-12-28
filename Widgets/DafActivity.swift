import ActivityKit
import Foundation

/// The Lock Screen and Dynamic Island card for today's daf, while you're part way through it.
/// Built into the app (which starts and updates it) and the widget extension (which draws it).
struct DafActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var playing: Bool
        /// Seconds in, and the shiur's length.
        var elapsed: Double
        var duration: Double
        /// While playing: when it began and will end at this speed, so the bar moves by itself.
        var start: Date
        var end: Date
    }

    /// The SoundCloud track id, for the play button.
    var trackID: String
    var title: String
}
