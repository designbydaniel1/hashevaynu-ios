import Foundation

/// The Gemara for a daf yomi shiur: the William Davidson Edition's vowelled
/// Aramaic (CC BY-NC: non-commercial use, with credit), from Sefaria.
/// A daf that has been fetched once is kept on the phone, so it reads without a connection.
enum DafText {
    static let edition = "William Davidson Edition - Vocalized Aramaic"

    struct Reference: Hashable {
        /// Sefaria's name, e.g. "Arakhin".
        let masechta: String
        let dafim: [Int]
    }

    struct Amud: Codable, Hashable {
        /// "6a"
        let name: String
        let lines: [String]
    }

    /// Our spellings (letters only, lower case) to Sefaria's. Shekalim is left out:
    /// it's Yerushalmi, which Sefaria doesn't arrange by daf.
    private static let names: [String: String] = [
        "brachos": "Berakhot", "berachos": "Berakhot", "shabbos": "Shabbat", "eiruvin": "Eruvin", "eruvin": "Eruvin",
        "pesachim": "Pesachim", "yoma": "Yoma", "succah": "Sukkah", "sukkah": "Sukkah", "beitzah": "Beitzah",
        "roshhashana": "Rosh_Hashanah", "roshhashanah": "Rosh_Hashanah", "taanis": "Taanit", "megillah": "Megillah",
        "moedkatan": "Moed_Katan", "chagigah": "Chagigah", "yevamos": "Yevamot", "kesubos": "Ketubot",
        "nedarim": "Nedarim", "nazir": "Nazir", "sota": "Sotah", "sotah": "Sotah", "gittin": "Gittin",
        "kiddushin": "Kiddushin", "babakamma": "Bava_Kamma", "bavakamma": "Bava_Kamma", "babametziah": "Bava_Metzia",
        "bavametziah": "Bava_Metzia", "bavametzia": "Bava_Metzia", "babametzia": "Bava_Metzia",
        "bavabasra": "Bava_Batra", "babasra": "Bava_Batra", "sanhedrin": "Sanhedrin", "makkos": "Makkot",
        "shavuos": "Shevuot", "shevuos": "Shevuot", "avodahzara": "Avodah_Zarah", "avodahzarah": "Avodah_Zarah",
        "horayos": "Horayot", "zevachim": "Zevachim", "menachos": "Menachot", "chullin": "Chullin",
        "bechoros": "Bekhorot", "eirachin": "Arakhin", "arachin": "Arakhin", "temurah": "Temurah",
        "kerisus": "Keritot", "kereisos": "Keritot", "meilah": "Meilah", "niddah": "Niddah",
        // Typos in titles already on SoundCloud.
        "eirachain": "Arakhin", "bavabara": "Bava_Batra", "babbakamma": "Bava_Kamma", "keusbos": "Ketubot",
        "succha": "Sukkah", "pesachin": "Pesachim", "shabbso": "Shabbat", "dafyomimegillah": "Megillah"
    ]

    /// "Eirachin 12a-12b (Daf Yomi)" -> Arakhin, daf 12. "Chullin 141-142" -> both dafim.
    static func reference(in title: String) -> Reference? {
        guard let start = title.firstIndex(where: \.isNumber),
              let masechta = names[title[..<start].lowercased().filter(\.isLetter)] else { return nil }
        // Only the numbers that follow on: titles have typos like "10t5b" and "29[1]".
        var dafim: [Int] = []
        for n in title[start...].prefix(while: { $0 != "(" }).split(whereSeparator: { !$0.isNumber }).compactMap({ Int($0) }) {
            if dafim.isEmpty || n == dafim[dafim.count - 1] + 1 { dafim.append(n) }
        }
        guard let first = dafim.first, (2...180).contains(first) else { return nil }
        return Reference(masechta: masechta, dafim: dafim)
    }

    /// Both sides of each daf, from the phone's copy or else from Sefaria.
    static func load(_ ref: Reference) async throws -> [Amud] {
        var all: [Amud] = []
        for daf in ref.dafim { all += try await load(ref.masechta, daf) }
        guard !all.isEmpty else { throw URLError(.resourceUnavailable) }
        return all
    }

    private static func load(_ masechta: String, _ daf: Int) async throws -> [Amud] {
        let file = folder.appendingPathComponent("\(masechta)_\(daf).json")
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([Amud].self, from: data) {
            return saved
        }
        var amudim: [Amud] = []
        for side in ["a", "b"] {
            let lines = try await fetch("\(masechta).\(daf)\(side)")
            if !lines.isEmpty { amudim.append(Amud(name: "\(daf)\(side)", lines: lines)) }
        }
        if !amudim.isEmpty { try? JSONEncoder().encode(amudim).write(to: file, options: .atomic) }
        return amudim
    }

    private struct Response: Decodable {
        struct Version: Decodable { let text: [String] }
        let versions: [Version]
    }

    /// One amud's lines. Empty if there's no such amud (a masechta can end on side a).
    private static func fetch(_ amud: String) async throws -> [String] {
        var url = URLComponents(string: "https://www.sefaria.org/api/v3/texts/\(amud)")!
        url.queryItems = [URLQueryItem(name: "version", value: "hebrew|\(edition)"),
                          URLQueryItem(name: "return_format", value: "text_only")]
        let (data, response) = try await URLSession.shared.data(from: url.url!)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 400 || status == 404 { return [] }
        guard status == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Response.self, from: data).versions.first?.text.filter { !$0.isEmpty } ?? []
    }

    private static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("DafText", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Saves a downloaded shiur's daf too, so both are there with no connection.
    static func keep(for ep: Episode) {
        guard let ref = reference(in: ep.title) else { return }
        Task { _ = try? await load(ref) }
    }
}
