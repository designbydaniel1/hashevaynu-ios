import SwiftUI
import UserNotifications

@main
struct FeedPlayerApp: App {
    @State private var library: Library
    @State private var player: AudioPlayer
    @State private var feed = FeedStore()
    @State private var toasts = ToastCenter()
    @State private var playlists = PlaylistStore()
    @State private var announcements = AnnouncementStore()
    @State private var downloads = DownloadStore()

    private let notificationDelegate = NotificationDelegate()

    init() {
        NewShiurNotifier.register()
        UNUserNotificationCenter.current().delegate = notificationDelegate
        let library = Library()
        _library = State(initialValue: library)
        _player = State(initialValue: AudioPlayer(library: library))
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
