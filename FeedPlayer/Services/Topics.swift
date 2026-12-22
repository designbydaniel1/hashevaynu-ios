import Foundation

/// A subject that runs across playlists (Shabbos, Tefillah, Pesach ...).
/// A shiur belongs to a topic when its title, or its playlist's name, mentions it,
/// or when it (or its playlist) has the tag "topic: <name>" on SoundCloud.
/// "notopic: <name>" keeps it out. A tag with a name that isn't a topic yet makes
/// a new topic, with no app update. (scripts/sync_playlists.py reads the tags.)
struct Topic: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let pattern: String

    static let all: [Topic] = {
        let parshiyos = "bereishis noach lech lecha vayera chayei toldos vayeitzei vayishlach vayeishev mikeitz vayigash vayechi shemos vaera beshalach yisro mishpatim terumah tetzaveh sisa vayakhel pekudei vayikra tzav shemini tazria metzora acharei kedoshim emor behar bechukosai bamidbar naso behaloscha bahaloscha shelach korach chukas balak pinchas matos masei devarim vaeschanan eikev re'eh shoftim seitzei savo nitzavim vayelech haazinu"
            .split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "|")
        return [
            Topic(id: "parsha", name: "Parsha", pattern: "parsha|parshas|\\b(\(parshiyos))\\b"),
            Topic(id: "shabbos", name: "Shabbos", pattern: "shabbos|shabbat|candle|\\bkiddush\\b|havdal|muktzah|borer|melacha"),
            Topic(id: "mussar", name: "Mussar & Middos", pattern: "mussar|middos|anger|humil|anava|jealous|chovos halevovos"),
            Topic(id: "tefillah", name: "Tefillah", pattern: "tefill|pray|siddur|tehillim|davening|shemone|amidah"),
            Topic(id: "emunah", name: "Emunah & Bitachon", pattern: "emuna|bitachon|trust"),
            Topic(id: "pesach", name: "Pesach", pattern: "pesach|seder|haggad|chametz|matzah|sefir|omer"),
            Topic(id: "kashrus", name: "Kashrus", pattern: "basar b|taaruv|kosher|kashr|bishul|meat|milk"),
            Topic(id: "yamim-noraim", name: "Rosh Hashanah & Yom Kippur", pattern: "rosh hashan|yom kippur|elul|teshuv|shuva|shofar"),
            Topic(id: "purim", name: "Purim", pattern: "purim|megillah|zachor"),
            Topic(id: "chanukah", name: "Chanukah", pattern: "chanuk"),
            Topic(id: "brachos", name: "Brachos", pattern: "\\bbrach|beracha|blessing"),
            Topic(id: "geulah", name: "Moshiach & Geulah", pattern: "moshiach|mashiach|geula|redemption"),
            Topic(id: "shavuos", name: "Shavuos", pattern: "shavuos|matan torah"),
            Topic(id: "sukkos", name: "Sukkos", pattern: "sukk|succ|shemini atzeres|simchas torah|lulav|esrog"),
            Topic(id: "three-weeks", name: "The Three Weeks", pattern: "tisha b|three weeks|nine days|churban"),
        ]
    }()
}

/// Which shiurim belong to each topic, worked out once per playlist update.
@MainActor
enum TopicIndex {
    struct Hit: Hashable { let episode: Episode; let playlist: Series }

    private static var cacheKey = -1
    private static var cache: [String: [Hit]] = [:]
    /// The built-in topics, then any new ones made by SoundCloud tags.
    private static var topics: [Topic] = Topic.all

    static func hits(_ topic: Topic, in store: PlaylistStore) -> [Hit] {
        build(store)
        return cache[topic.id] ?? []
    }

    static func count(_ topic: Topic, in store: PlaylistStore) -> Int { hits(topic, in: store).count }

    /// Topics with shiurim, biggest first.
    static func ranked(in store: PlaylistStore) -> [Topic] {
        build(store)
        return topics.filter { (cache[$0.id]?.count ?? 0) > 0 }
            .sorted { (cache[$0.id]?.count ?? 0) > (cache[$1.id]?.count ?? 0) }
    }

    /// "Mussar & Middos", "mussar and middos" and "mussar-middos" all compare the same.
    private static func key(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "&", with: " and ")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && $0 != "and" }.joined(separator: " ")
    }

    private static func build(_ store: PlaylistStore) {
        guard store.revision != cacheKey else { return }
        let builtIn = Topic.all.map { ($0, try? NSRegularExpression(pattern: $0.pattern, options: [.caseInsensitive])) }

        // Each tag name to a topic: the topic of that name (or id), else the built-in topic
        // whose words it uses ("Rosh Hashanah" joins "Rosh Hashanah & Yom Kippur"), else a new topic.
        var all = Topic.all
        var byKey: [String: String] = [:]
        for t in all { byKey[key(t.name)] = t.id; byKey[key(t.id)] = t.id }
        func topicID(_ name: String) -> String {
            let k = key(name)
            if let id = byKey[k] { return id }
            let range = NSRange(name.startIndex..., in: name)
            if let match = builtIn.first(where: { $0.1?.firstMatch(in: name, range: range) != nil }) {
                byKey[k] = match.0.id
                return match.0.id
            }
            let new = Topic(id: "tag-" + k.replacingOccurrences(of: " ", with: "-"),
                            name: name == name.lowercased() ? name.capitalized : name, pattern: "")
            all.append(new)
            byKey[k] = new.id
            return new.id
        }

        var result: [String: [Hit]] = [:]
        var seen: Set<String> = []
        for list in store.playlists {
            for ep in list.episodes where !seen.contains(ep.id) {
                let tags = store.topicTags[ep.id]
                // Daf Yomi stays out of the title-matched topics; tags can still add a daf.
                guard list.category != "daf" || tags != nil else { continue }
                seen.insert(ep.id)
                var ids: Set<String> = []
                if list.category != "daf" {
                    // "moonLight of Emuna" is a series name, not the topic Emunah.
                    let text = (ep.title + " || " + list.name)
                        .replacingOccurrences(of: "moonlight of emunah?", with: "", options: [.regularExpression, .caseInsensitive])
                    let range = NSRange(text.startIndex..., in: text)
                    for (topic, re) in builtIn where re?.firstMatch(in: text, range: range) != nil { ids.insert(topic.id) }
                }
                if let tags {
                    ids.formUnion(tags.add.map(topicID))
                    ids.subtract(tags.remove.map(topicID))
                }
                for id in ids { result[id, default: []].append(Hit(episode: ep, playlist: list)) }
            }
        }
        for id in result.keys { result[id]?.sort { Shiurim.when($0.episode) > Shiurim.when($1.episode) } }
        cache = result
        topics = all
        cacheKey = store.revision
    }
}
