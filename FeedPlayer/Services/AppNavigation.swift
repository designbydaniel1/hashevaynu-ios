import Observation

/// Which tab is showing and what is open on top, so any screen can send the
/// listener somewhere else (for example an announcement's Donate button).
@MainActor @Observable
final class AppNavigation {
    enum Tab: Hashable { case shiurim, daf, series, saved, more }
    enum MoreRoute: Hashable { case donate }

    var tab: Tab = .shiurim
    var morePath: [MoreRoute] = []
    var showPlayer = false
    var showSearch = false
    var openAnnouncement: Announcement?
    /// Screenshot mode only: open the first masechta map / Rabbi Avi's page.
    var demoMap = false
    var demoSpeaker = false
    var demoTopic = false

    func openDonate() {
        openAnnouncement = nil
        showPlayer = false
        showSearch = false
        tab = .more
        morePath = [.donate]
    }
}
