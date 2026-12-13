import Foundation
import Observation
import OneSignalFramework
import UIKit
import UserNotifications

/// Push notifications sent by hand from the OneSignal dashboard
/// (New Push: title, message, an optional link, send now or schedule).
/// They are separate from the once-a-day new-shiur alert (NewShiurNotifier).
///
/// The OneSignal App ID is set in project.yml (OneSignalAppID). Until it is,
/// OneSignal stays off and the app asks for notification permission itself, as before.
@MainActor @Observable
final class PushService: NSObject {
    static let shared = PushService()

    /// A tapped notification's link, waiting for the app's screens to open it.
    var pending: URL?

    static var appID: String? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "OneSignalAppID") as? String else { return nil }
        let trimmed = id.trimmingCharacters(in: .whitespaces)
        // A UUID like 1a2b3c4d-…; anything else (empty, a placeholder) means not set up yet.
        return UUID(uuidString: trimmed) == nil ? nil : trimmed
    }

    static var isConfigured: Bool { appID != nil }

    /// Call once from application(_:didFinishLaunchingWithOptions:).
    static func start(launchOptions: [UIApplication.LaunchOptionsKey: Any]?) {
        guard let appID else { return }
        #if DEBUG
        OneSignal.Debug.setLogLevel(.LL_WARN)
        #endif
        OneSignal.initialize(appID, withLaunchOptions: launchOptions)
        OneSignal.Notifications.addClickListener(shared)
    }

    /// The app's one-time "Allow notifications?" prompt (the standard iOS one).
    /// With OneSignal set up it asks through OneSignal, so the phone is subscribed for pushes too.
    @discardableResult
    static func requestPermission() async -> Bool {
        guard isConfigured else { return await NewShiurNotifier.requestPermission() }
        let granted = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            OneSignal.Notifications.requestPermission({ accepted in done.resume(returning: accepted) }, fallbackToSettings: false)
        }
        UserDefaults.standard.set(true, forKey: "notify.asked")
        return granted
    }

    /// Messages sent from the OneSignal dashboard (announcements, events), on or off
    /// for this phone (More > Notifications). Separate from the new-shiur alerts.
    static var announcementsOn: Bool {
        isConfigured && OneSignal.User.pushSubscription.optedIn
    }

    static func setAnnouncements(_ on: Bool) {
        guard isConfigured else { return }
        if on { OneSignal.User.pushSubscription.optIn() } else { OneSignal.User.pushSubscription.optOut() }
    }

    /// The link of a tapped notification: Launch URL, else Additional Data `link`.
    /// No link opens the app as it is.
    nonisolated static func link(launchURL: String?, additionalData: [AnyHashable: Any]?) -> URL? {
        let target = DeepLink(text: launchURL) ?? DeepLink(text: additionalData?["link"] as? String)
        return target?.url
    }
}

extension PushService: OSNotificationClickListener {
    nonisolated func onClick(event: OSNotificationClickEvent) {
        let n = event.notification
        guard let url = Self.link(launchURL: n.launchURL, additionalData: n.additionalData) else { return }
        Task { @MainActor in PushService.shared.pending = url }
    }
}
