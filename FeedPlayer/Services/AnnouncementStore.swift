import Foundation
import Observation

/// The weekly announcement from hashevaynu.org/push, which a GitHub Action
/// copies to data/announcement.json every 2 hours.
struct Announcement: Identifiable, Hashable, Decodable {
    struct CallToAction: Hashable, Decodable {
        let label: String
        let url: URL
        /// "donate" opens the app's Donate page; "url" opens the link.
        let action: String
    }
    let id: String
    let title: String
    let body: String
    let image: URL?
    let imageAspect: Double?
    let cta: CallToAction?
    /// Shown through this day (New York time), gone the day after.
    let showUntil: String?

    /// A smaller copy of the flyer for the tile (Squarespace resizes on request).
    var thumbnail: URL? {
        guard let image, var c = URLComponents(url: image, resolvingAgainstBaseURL: false) else { return image }
        c.queryItems = [URLQueryItem(name: "format", value: "300w")]
        return c.url
    }
}

@MainActor @Observable
final class AnnouncementStore {
    static let url = URL(string: "https://raw.githubusercontent.com/designbydaniel1/hashevaynu-data/main/announcement.json")!

    private(set) var all: [Announcement] = []
    /// Announcements hidden with the X. A new announcement has a new id, so it shows again.
    private(set) var dismissed: Set<String>

    private let defaults = UserDefaults.standard
    private let cacheURL = FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("announcement.json")

    init() {
        dismissed = Set(defaults.stringArray(forKey: "dismissedAnnouncements") ?? [])
        if let data = try? Data(contentsOf: cacheURL) { all = Self.decode(data) }
    }

    /// Announcements still in date.
    var live: [Announcement] {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "America/New_York")
        f.dateFormat = "yyyy-MM-dd"
        let today = f.string(from: .now)
        // Screenshot mode: `-hideAnnouncement YES` takes App Store shots without it.
        if UserDefaults.standard.bool(forKey: "hideAnnouncement") { return [] }
        return all.filter { ($0.showUntil ?? today) >= today }
    }

    /// For the home screen: live and not hidden with the X.
    var forHome: [Announcement] { live.filter { !dismissed.contains($0.id) } }

    func dismiss(_ a: Announcement) {
        dismissed.insert(a.id)
        // Only remember ids that still exist, so the list stays small.
        dismissed = dismissed.filter { id in all.contains { $0.id == id } }
        defaults.set(Array(dismissed), forKey: "dismissedAnnouncements")
    }

    func refresh() async {
        let request = URLRequest(url: Self.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return }
        all = Self.decode(data)
        try? data.write(to: cacheURL)
    }

    private struct File: Decodable { let announcements: [Announcement] }
    private static func decode(_ data: Data) -> [Announcement] {
        (try? JSONDecoder().decode(File.self, from: data))?.announcements ?? []
    }
}
