import Observation
import SwiftUI

/// Which tab is showing and what is open on top, so any screen can send the
/// listener somewhere else (for example an announcement's Donate button).
@MainActor @Observable
final class AppNavigation {
    enum Tab: String, Codable { case shiurim, daf, series, saved, more }
    enum MoreRoute: String, Codable { case donate, notifications, disclosures }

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

    // MARK: Where you were

    private struct Place: Codable {
        var tab: Tab
        var home, daf, series: Data?
        var more: [MoreRoute]
        var player: Bool
    }
    private static let placeKey = "resume.place"
    @ObservationIgnored private var restored = false

    /// Call as the app leaves the screen.
    func save() {
        func data(_ path: NavigationPath) -> Data? {
            path.codable.flatMap { try? JSONEncoder().encode($0) }
        }
        let place = Place(tab: tab, home: data(homePath), daf: data(dafPath), series: data(seriesPath),
                          more: morePath, player: showPlayer)
        if let encoded = try? JSONEncoder().encode(place) { UserDefaults.standard.set(encoded, forKey: Self.placeKey) }
    }

    /// Once, at launch. `hasShiur`: whether there is a shiur for the player to show.
    func restore(hasShiur: Bool) {
        guard !restored else { return }
        restored = true
        guard Resume.isOn, let data = UserDefaults.standard.data(forKey: Self.placeKey),
              let place = try? JSONDecoder().decode(Place.self, from: data) else { return }
        func path(_ data: Data?) -> NavigationPath {
            guard let data, let saved = try? JSONDecoder().decode(NavigationPath.CodableRepresentation.self, from: data)
            else { return NavigationPath() }
            return NavigationPath(saved)
        }
        tab = place.tab
        homePath = path(place.home)
        dafPath = path(place.daf)
        seriesPath = path(place.series)
        morePath = place.more
        // Not onto a video, which would start playing by itself.
        showPlayer = place.player && hasShiur && UserDefaults.standard.string(forKey: "player.mode") != "video"
    }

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
