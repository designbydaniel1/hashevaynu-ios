import BackgroundTasks
import Foundation
import UIKit
import UserNotifications
import WidgetKit

/// New-shiur notifications: a standard iOS notification when new shiurim are uploaded,
/// once a day or for each upload, for every shiur or only some (More > Notifications).
/// iOS wakes the app in the background (Background App Refresh) to check the feed,
/// so no server is needed. iOS picks the exact times, so an alert can come a while
/// after the upload. The same check starts Auto-download and refreshes the widgets.
enum NewShiurNotifier {
    static let taskID = "org.hashevaynu.app.refresh"
    private static let defaults = UserDefaults.standard

    /// The listener's switch in More. On by default once they allow notifications.
    static var enabled: Bool {
        get { defaults.object(forKey: "notify.enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "notify.enabled") }
    }

    /// Which new shiurim to be told about.
    enum Kind: String, CaseIterable, Identifiable {
        case all, daf, notDaf
        var id: String { rawValue }
        var label: String {
            switch self {
            case .all: "All new shiurim"
            case .daf: "Daf Yomi only"
            case .notDaf: "All except Daf Yomi"
            }
        }
        func includes(_ ep: Episode) -> Bool {
            let isDaf = ep.title.contains("(Daf Yomi)")
            switch self {
            case .all: return true
            case .daf: return isDaf
            case .notDaf: return !isDaf
            }
        }
    }

    static var kind: Kind {
        get { defaults.string(forKey: "notify.kind").flatMap(Kind.init(rawValue:)) ?? .all }
        set { defaults.set(newValue.rawValue, forKey: "notify.kind") }
    }

    /// On: one alert for each check that finds something new. Off (the default): at most one a day.
    static var everyUpload: Bool {
        get { defaults.bool(forKey: "notify.everyUpload") }
        set { defaults.set(newValue, forKey: "notify.everyUpload") }
    }

    // MARK: Background refresh

    /// Call once while the app launches.
    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            schedule()
            let work = Task {
                await checkForNewShiurim()
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    /// Ask iOS to wake the app again in about an hour. iOS decides the exact time
    /// (more often for apps that are opened often, less on low battery).
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Remember the newest shiur the listener has already seen in the app,
    /// so they are never notified about something they already saw.
    static func markSeen(_ episodes: [Episode]) {
        if let newest = episodes.first { defaults.set(newest.id, forKey: "notify.lastSeen") }
    }

    static func checkForNewShiurim() async {
        guard let (data, _) = try? await URLSession.shared.data(for: .fresh(FeedStore.feedURL)),
              let episodes = try? FeedParser.parse(data).episodes, !episodes.isEmpty else { return }

        // Something new since the last check: bring the widgets up to date.
        if defaults.string(forKey: "widgets.newest") != episodes.first?.id {
            defaults.set(episodes.first?.id, forKey: "widgets.newest")
            WidgetCenter.shared.reloadAllTimelines()
        }

        // Auto-download (More > Downloads): start the newest shiurim downloading in the
        // background, so they're on the phone before the listener opens the app.
        await MainActor.run { AppServices.downloads.autoDownload(latest: episodes) }

        guard enabled else { return }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }

        guard let lastSeen = defaults.string(forKey: "notify.lastSeen") else {
            markSeen(episodes)   // first run: start counting from now
            return
        }
        let unseen = Array(episodes.prefix { $0.id != lastSeen }.prefix(30))
        guard !unseen.isEmpty else { return }
        let fresh = unseen.filter(kind.includes)
        // Only kinds the listener turned off: nothing to say, and nothing to save for later.
        guard !fresh.isEmpty else { markSeen(episodes); return }

        // Never on Shabbos, and at most one a day unless they asked for each upload.
        // Anything new waits for the next allowed time.
        let now = Date()
        let today = dayKey(now)
        guard !isShabbos(now) else { return }
        guard everyUpload || defaults.string(forKey: "notify.lastDay") != today else { return }

        let content = UNMutableNotificationContent()
        if fresh.count == 1 {
            content.title = "New shiur"
            content.body = fresh[0].title
        } else {
            content.title = "\(fresh.count) new shiurim"
            content.body = fresh.prefix(3).map(\.title).joined(separator: " · ")
        }
        content.sound = .default
        content.threadIdentifier = "new-shiurim"
        let request = UNNotificationRequest(identifier: "new-shiurim-\(fresh[0].id)", content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
        defaults.set(today, forKey: "notify.lastDay")
        markSeen(episodes)
    }

    // MARK: Permission

    /// Shows the standard iOS "Allow notifications?" prompt (only the first time).
    @discardableResult
    static func requestPermission() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        defaults.set(true, forKey: "notify.asked")
        return granted
    }

    static var hasAsked: Bool { defaults.bool(forKey: "notify.asked") }

    // MARK: Helpers

    private static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    /// Rough Shabbos window (Friday 4 PM to Saturday 9 PM, local time).
    /// Day 2: use exact candle-lighting and havdalah times from Hebcal.
    private static func isShabbos(_ date: Date) -> Bool {
        let c = Calendar.current.dateComponents([.weekday, .hour], from: date)
        guard let weekday = c.weekday, let hour = c.hour else { return false }
        return (weekday == 6 && hour >= 16) || (weekday == 7 && hour < 21)
    }
}

/// Shows notifications as banners even while the app is open.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
