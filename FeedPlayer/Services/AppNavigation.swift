import Observation
import SwiftUI

/// Which tab is showing and what is open on top, so any screen can send the
/// listener somewhere else (for example an announcement's Donate button).
@MainActor @Observable
final class AppNavigation {
    enum Tab: Hashable { case shiurim, daf, series, saved, more }
    enum MoreRoute: Hashable { case donate, notifications, disclosures }

    var tab: Tab = .shiurim
    var morePath: [MoreRoute] = []
    /// What is pushed on the Shiurim and Daf tabs, so a notification can open a playlist.
    var homePath = NavigationPath()
    var dafPath = NavigationPath()
    /// Everything open on the Series tab, in order, so Back always goes one screen up.
    var seriesPath = NavigationPath()
    var showPlayer = false
    var showSearch = false
    var openAnnouncement: Announcement?
    /// Screenshot mode only: open the first masechta map / Rabbi Avi's page.
    var demoMap = false

    func openDonate() {
        openAnnouncement = nil
        showPlayer = false
        showSearch = false
        tab = .more
        morePath = [.donate]
    }

    /// Opens a playlist: masechtos on the Daf tab (as the map), others on the Shiurim tab.
    func openPlaylist(_ series: Series) {
        openAnnouncement = nil
        showPlayer = false
        showSearch = false
        if series.category == "daf" {
            tab = .daf
            dafPath = NavigationPath([series])
        } else {
            tab = .shiurim
            homePath = NavigationPath([series])
        }
    }
}
