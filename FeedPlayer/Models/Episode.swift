import Foundation

struct Episode: Identifiable, Hashable, Codable {
    var id: String { guid.isEmpty ? audioURL.absoluteString : guid }
    var guid: String
    var title: String
    var summary: String
    var pubDate: Date?
    var duration: TimeInterval?
    var audioURL: URL
    var imageURL: URL?
    /// The track's page on SoundCloud — this is what gets shared.
    var link: URL?
    /// Designed-tile text and colour (hex) for shiurim whose playlist has no artwork.
    var badge: String? = nil
    var tint: String? = nil
    /// Exact upload time from the playlist sync, to order same-day uploads.
    var uploaded: Date? = nil
}

extension Episode {
    /// The SoundCloud description, when it says more than the title does; else empty.
    /// Same rule as description_of in scripts/sync_playlists.py.
    var notes: String {
        let text = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        func words(_ s: String) -> String { String(s.lowercased().filter { $0.isLetter || $0.isNumber }) }
        let core = words(text.replacingOccurrences(of: "\\s*\\bby (rabbi|r['’]) [^.\n]*$", with: "",
                                                   options: [.regularExpression, .caseInsensitive]))
        return core.isEmpty || words(title).contains(core) ? "" : text
    }

    /// The notes a line at a time, with each numbered point ("1) …, 2) …") on its own.
    var noteLines: [String] {
        notes.replacingOccurrences(of: "(?<![0-9])(?=[0-9]{1,2}\\) )", with: "\n", options: .regularExpression)
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ",; \t")) }
            .filter { !$0.isEmpty }
    }
}

struct Podcast: Codable {
    var title: String
    var author: String
    var imageURL: URL?
    var episodes: [Episode]
}
