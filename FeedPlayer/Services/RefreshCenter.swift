import Foundation
import Observation
import WidgetKit

/// One refresh for the whole app. Pulling down on any tab loads the SoundCloud feed,
/// the playlists and the announcement together, so every tab (and the widgets)
/// shows the same, newest shiurim. Remembers when the app last got fresh data.
@MainActor @Observable
final class RefreshCenter {
    static let shared = RefreshCenter()

    private(set) var isRefreshing = false
    /// When the SoundCloud feed last downloaded. Shown above the refresh icon.
    private(set) var lastUpdated: Date? {
        didSet { UserDefaults.standard.set(lastUpdated, forKey: "refresh.lastUpdated") }
    }

    @ObservationIgnored private var running: Task<Void, Never>?

    private init() {
        lastUpdated = UserDefaults.standard.object(forKey: "refresh.lastUpdated") as? Date
    }

    /// Refreshes everything. If a refresh is already going (another tab, or app launch),
    /// waits for that one instead of starting a second.
    func refreshAll() async {
        if let running { await running.value; return }
        let task = Task { await load() }
        running = task
        await task.value
        running = nil
    }

    private func load() async {
        isRefreshing = true
        defer { isRefreshing = false }
        let before = newestID
        async let feedOK = AppServices.feed.refresh()
        async let lists: Void = AppServices.playlists.refresh()
        async let news: Void = AppServices.announcements.refresh()
        async let videos: Void = AppServices.videos.refresh()
        let (ok, _, _, _) = await (feedOK, lists, news, videos)
        if ok { lastUpdated = .now }
        // Something new: bring the Home Screen and Lock Screen widgets up to date too.
        if newestID != before { WidgetCenter.shared.reloadAllTimelines() }
    }

    private var newestID: String? {
        Shiurim.all(feed: AppServices.feed, playlists: AppServices.playlists).first?.id
    }

    /// "Updated 5:42 AM", or "Updated Dec 10, 5:42 AM" before today.
    var updatedText: String? {
        guard let lastUpdated else { return nil }
        let time = lastUpdated.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(lastUpdated) { return "Updated \(time)" }
        return "Updated \(lastUpdated.formatted(.dateTime.month(.abbreviated).day())), \(time)"
    }
}
