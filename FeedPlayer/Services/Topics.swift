import Foundation

/// A subject that runs across playlists (Shabbos, Tefillah, Pesach ...).
/// A shiur belongs to a topic when its title, or its playlist's name, mentions it.
struct Topic: Identifiable, Hashable {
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

    static func hits(_ topic: Topic, in store: PlaylistStore) -> [Hit] {
        build(store)
        return cache[topic.id] ?? []
    }

    static func count(_ topic: Topic, in store: PlaylistStore) -> Int { hits(topic, in: store).count }

    /// Topics with shiurim, biggest first.
    static func ranked(in store: PlaylistStore) -> [Topic] {
        build(store)
        return Topic.all.filter { (cache[$0.id]?.count ?? 0) > 0 }
            .sorted { (cache[$0.id]?.count ?? 0) > (cache[$1.id]?.count ?? 0) }
    }

    private static func build(_ store: PlaylistStore) {
        let key = store.playlists.reduce(0) { $0 + $1.episodes.count }
        guard key != cacheKey else { return }
        let regexes = Topic.all.map { ($0.id, try? NSRegularExpression(pattern: $0.pattern, options: [.caseInsensitive])) }
        var result: [String: [Hit]] = [:]
        var seen: Set<String> = []
        for list in store.playlists where list.category != "daf" {
            for ep in list.episodes where !seen.contains(ep.id) {
                seen.insert(ep.id)
                // "moonLight of Emuna" is a series name, not the topic Emunah.
                let text = (ep.title + " || " + list.name)
                    .replacingOccurrences(of: "moonlight of emunah?", with: "", options: [.regularExpression, .caseInsensitive])
                let range = NSRange(text.startIndex..., in: text)
                for (id, re) in regexes where re?.firstMatch(in: text, range: range) != nil {
                    result[id, default: []].append(Hit(episode: ep, playlist: list))
                }
            }
        }
        for id in result.keys { result[id]?.sort { Shiurim.when($0.episode) > Shiurim.when($1.episode) } }
        cache = result
        cacheKey = key
    }
}
