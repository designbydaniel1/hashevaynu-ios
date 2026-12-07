import Foundation

extension URL {
    /// True for an ordinary secure web link (https with a host). Links that arrive
    /// from downloaded data (announcements, playlists) are only opened or shared
    /// when this is true, so a tampered file can't open another kind of link
    /// (a phone call, a text, another app's URL scheme) from the app.
    var isSecureWebLink: Bool {
        scheme?.lowercased() == "https" && !(host ?? "").isEmpty
    }
}
