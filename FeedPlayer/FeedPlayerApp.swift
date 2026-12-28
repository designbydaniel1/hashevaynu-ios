import SwiftUI
import UIKit
import UserNotifications

@main
struct FeedPlayerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var library = AppServices.library
    @State private var player = AppServices.player
    @State private var feed = AppServices.feed
    @State private var toasts = ToastCenter()
    @State private var playlists = AppServices.playlists
    @State private var announcements = AppServices.announcements
    @State private var downloads = AppServices.downloads
    @State private var videos = AppServices.videos

    private let notificationDelegate = NotificationDelegate()

    init() {
        NewShiurNotifier.register()
        RefreshStyle.hideSystemSpinner()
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
                .environment(videos)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Starts OneSignal as the app launches (it needs the launch options to see a
    /// notification that launched the app).
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        MainActor.assumeIsolated { PushService.start(launchOptions: launchOptions) }
        return true
    }

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        MainActor.assumeIsolated { ScreenRotation.allowed }
    }

    /// iOS wakes the app when auto-downloads finish in the background.
    /// The download store files them, then tells iOS it's done.
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        guard identifier == DownloadStore.autoSessionID else { completionHandler(); return }
        AppServices.downloads.backgroundCompletion = completionHandler
    }
}
