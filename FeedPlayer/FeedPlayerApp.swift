import SwiftUI
import UserNotifications

@main
struct FeedPlayerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var library = AppServices.library
    @State private var player = AppServices.player
    @State private var feed = AppServices.feed
    @State private var toasts = ToastCenter()
    @State private var playlists = AppServices.playlists
    @State private var announcements = AnnouncementStore()
    @State private var downloads = AppServices.downloads

    private let notificationDelegate = NotificationDelegate()

    init() {
        NewShiurNotifier.register()
        UNUserNotificationCenter.current().delegate = notificationDelegate
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(player)
                .environment(feed)
                .environment(library)
                .environment(toasts)
                .environment(playlists)
                .environment(announcements)
                .environment(downloads)
        }
    }
}
