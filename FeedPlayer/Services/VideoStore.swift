import Foundation
import Observation

/// Which shiurim have a video on the Hashevaynu YouTube channel.
///
/// Two sources: data/videos.json, which the sync job keeps (every video so far), and the
/// channel's own feed (the newest 15 uploads), so a new video shows up without waiting
/// for the sync. A shiur with no video simply has no Video tab.
@MainActor @Observable
final class VideoStore {
    nonisolated static let listURL = URL(string: "https://raw.githubusercontent.com/designbydaniel1/hashevaynu-data/main/videos.json")!
    nonisolated static let feedURL = URL(string: "https://www.youtube.com/feeds/videos.xml?channel_id=UCocF32xpno2RHvuo6Utl0WA")!

    struct Video: Codable, Hashable { let id: String; let title: String }
    private struct File: Codable { let videos: [Video] }

    /// YouTube id by shiur (see `keys`).
    private var ids: [String: String] = [:]
    /// Videos YouTube refused to play here (removed, private, embedding off).
    private var broken: Set<String> = []
    private var videos: [Video] = []

    private let cacheURL = FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("videos.json")

    init() {
        if let url = Bundle.main.url(forResource: "videos", withExtension: "json") { add(Self.read(url)) }
        add(Self.read(cacheURL))
    }

    func refresh() async {
        async let list = Self.download(Self.listURL)
        async let feed = Self.download(Self.feedURL)
        let (listData, feedData) = await (list, feed)
        if let listData, let file = try? JSONDecoder().decode(File.self, from: listData) { add(file.videos) }
        if let feedData { add(VideoFeedParser.videos(in: feedData)) }
        broken = []
        if let data = try? JSONEncoder().encode(File(videos: videos)) { try? data.write(to: cacheURL) }
    }

    func videoID(for ep: Episode) -> String? {
        for key in Self.keys(ep.title) {
            if let id = ids[key], !broken.contains(id) { return id }
        }
        return nil
    }

    /// YouTube won't play it: back to audio only, until the next refresh.
    func markBroken(_ id: String) { broken.insert(id) }

    private func add(_ new: [Video]) {
        for v in new {
            guard v.id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil,
                  let title = Self.shiurTitle(v.title) else { continue }
            if !videos.contains(where: { $0.id == v.id }) { videos.append(v) }
            for key in Self.keys(title) { ids[key] = v.id }
        }
    }

    // MARK: Matching

    /// "Temurah 6a-6b (Daf Yomi): Video" -> "Temurah 6a-6b (Daf Yomi)". Nil without the word
    /// "Video" at the end: YouTube also has an audio copy of each shiur, with just the logo.
    /// Same rule as scripts/sync_videos.py.
    nonisolated static func shiurTitle(_ title: String) -> String? {
        guard let r = title.range(of: "[\\s:(\\[\\-–—]+video[)\\]\\s.]*$", options: [.regularExpression, .caseInsensitive]),
              r.lowerBound > title.startIndex else { return nil }
        return String(title[..<r.lowerBound])
    }

    /// The title's letters and numbers; for a daf yomi shiur also its masechta and daf,
    /// so a different spelling on YouTube still matches.
    nonisolated static func keys(_ title: String) -> [String] {
        var out = [title.lowercased().filter { $0.isLetter || $0.isNumber }]
        if title.localizedCaseInsensitiveContains("daf yomi"), let ref = DafText.reference(in: title) {
            out.append("daf:\(ref.masechta):\(ref.dafim.map(String.init).joined(separator: "-"))")
        }
        return out
    }

    // MARK: Loading

    private static func read(_ url: URL) -> [Video] {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(File.self, from: $0) }?.videos ?? []
    }

    nonisolated private static func download(_ url: URL) async -> Data? {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}

/// The id and title of each upload in a YouTube channel feed.
private final class VideoFeedParser: NSObject, XMLParserDelegate {
    private var found: [VideoStore.Video] = []
    private var inEntry = false
    private var text = ""
    private var id = ""
    private var title = ""

    static func videos(in data: Data) -> [VideoStore.Video] {
        let delegate = VideoFeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.found
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "entry" { inEntry = true; id = ""; title = "" }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard inEntry else { return }
        switch name {
        case "yt:videoId": id = text.trimmingCharacters(in: .whitespacesAndNewlines)
        case "title": title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        case "entry":
            inEntry = false
            if !id.isEmpty { found.append(VideoStore.Video(id: id, title: title)) }
        default: break
        }
    }
}
