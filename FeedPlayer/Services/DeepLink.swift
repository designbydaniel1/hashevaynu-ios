import Foundation

/// Where a link from a widget or a push notification should take the listener.
///
/// What the person sending a push can put in OneSignal's Launch URL field
/// (or as Additional Data with the key `link`):
/// - nothing: just opens the app
/// - `donate` or `hashevaynu://donate`: the Donate page
/// - a SoundCloud shiur or playlist link: plays the shiur or opens the playlist in the app
/// - `hashevaynu://daf`: plays the newest daf. Widgets send `hashevaynu://daf/<track id>`,
///   the daf they show, so the app plays that one even before its own data catches up.
/// - `hashevaynu://play/<track id>` or `hashevaynu://playlist/<playlist id or title>`
/// - any other https link: opens that web page
enum DeepLink: Equatable {
    case home
    case donate
    /// The newest daf; the track id when the widget knows which one it is showing.
    case todayDaf(String?)
    case track(String)
    case playlist(String)
    /// A soundcloud.com page: a shiur or playlist in the app if it matches one, otherwise the web page.
    case soundcloud(URL)
    case web(URL)

    init?(_ url: URL) {
        let scheme = url.scheme?.lowercased()
        if scheme == "hashevaynu" {
            let rest = url.pathComponents.filter { $0 != "/" }
            switch url.host?.lowercased() {
            case nil, "", "home", "open": self = .home
            case "donate": self = .donate
            case "daf": self = .todayDaf(rest.last.flatMap { $0.isEmpty ? nil : $0 })
            case "play":
                guard let id = rest.last, !id.isEmpty else { return nil }
                self = .track(id)
            case "playlist":
                guard !rest.isEmpty else { return nil }
                self = .playlist(rest.joined(separator: "/"))
            default: return nil
            }
        } else if url.isSecureWebLink {
            let host = url.host?.lowercased() ?? ""
            self = host == "soundcloud.com" || host.hasSuffix(".soundcloud.com") ? .soundcloud(url) : .web(url)
        } else if scheme == nil, url.absoluteString.lowercased() == "donate" {
            self = .donate
        } else {
            // tel:, sms:, other apps' schemes and plain http are never opened from a notification.
            return nil
        }
    }

    /// Reads a link typed into OneSignal: a full URL, or a bare word like `donate`.
    init?(text: String?) {
        let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if t.lowercased() == "donate" { self = .donate; return }
        guard let url = URL(string: t) else { return nil }
        self.init(url)
    }

    /// True when the shiur or playlist has to be found in the downloaded playlists.
    var needsData: Bool {
        switch self {
        case .todayDaf, .track, .playlist, .soundcloud: true
        default: false
        }
    }

    /// The link the app opens, as a hashevaynu:// or https URL.
    var url: URL? {
        switch self {
        case .home: URL(string: "hashevaynu://home")
        case .donate: URL(string: "hashevaynu://donate")
        case .todayDaf(let id): URL(string: "hashevaynu://daf" + (id.map { "/\($0)" } ?? ""))
        case .track(let id): URL(string: "hashevaynu://play/\(id)")
        case .playlist(let key):
            key.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).flatMap { URL(string: "hashevaynu://playlist/\($0)") }
        case .soundcloud(let u), .web(let u): u
        }
    }

    /// "soundcloud.com/user/sets/name" from any form of a SoundCloud page link
    /// (m.soundcloud.com, www., a trailing slash, ?si=… share tracking), to compare pages.
    static func pageKey(_ url: URL) -> String {
        var host = url.host?.lowercased() ?? ""
        for prefix in ["www.", "m."] where host.hasPrefix(prefix) { host.removeFirst(prefix.count) }
        var path = url.path.lowercased()
        while path.hasSuffix("/") { path.removeLast() }
        return host + path
    }
}
