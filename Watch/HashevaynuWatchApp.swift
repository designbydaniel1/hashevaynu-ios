import SwiftUI
import WatchKit

/// The watch's shared store and player, made once, so background wake-ups
/// and the screens use the same ones.
@MainActor
enum WatchServices {
    static let store = WatchStore()
    static let player = WatchPlayer(store: store)
}

@main
struct HashevaynuWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate
    @State private var store = WatchServices.store
    @State private var player = WatchServices.player

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(store)
                .environment(player)
        }
    }
}

/// Wakes the watch app in the background every few hours (watchOS picks the time)
/// to look for new shiurim and save them, when Auto-download is on.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() { Self.scheduleRefresh() }

    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            switch task {
            case let refresh as WKApplicationRefreshBackgroundTask:
                Task { @MainActor in
                    if WatchServices.store.autoEnabled { await WatchServices.store.refresh() }
                    Self.scheduleRefresh()
                    refresh.setTaskCompletedWithSnapshot(false)
                }
            case let urlTask as WKURLSessionRefreshBackgroundTask:
                // Saved shiurim finished while the app was closed: let the store file them.
                Task { @MainActor in
                    WatchServices.store.backgroundCompletions.append { urlTask.setTaskCompletedWithSnapshot(false) }
                }
            default:
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }

    static func scheduleRefresh() {
        WKApplication.shared().scheduleBackgroundRefresh(
            withPreferredDate: Date(timeIntervalSinceNow: 4 * 3600), userInfo: nil) { _ in }
    }
}
