import Foundation
import PDFKit

/// The printed page (tzuras hadaf) for a daf yomi shiur: scans from HebrewBooks.org,
/// served by Shas.org one side at a time. Free, non-commercial use with credit
/// (see `DisclosuresView`). Kept on the phone once fetched.
enum DafPages {
    /// Sefaria's masechta names (what `DafText.Reference` uses) to Shas.org's.
    private static let names: [String: String] = [
        "Berakhot": "berachos", "Shabbat": "shabbos", "Eruvin": "eruvin", "Pesachim": "pesachim", "Yoma": "yoma",
        "Sukkah": "sukkah", "Beitzah": "beitzah", "Rosh_Hashanah": "rosh-hashanah", "Taanit": "taanis",
        "Megillah": "megillah", "Moed_Katan": "moed-katan", "Chagigah": "chagigah", "Yevamot": "yevamos",
        "Ketubot": "kesubos", "Nedarim": "nedarim", "Nazir": "nazir", "Sotah": "sotah", "Gittin": "gittin",
        "Kiddushin": "kiddushin", "Bava_Kamma": "bava-kamma", "Bava_Metzia": "bava-metzia",
        "Bava_Batra": "bava-basra", "Sanhedrin": "sanhedrin", "Makkot": "makkos", "Shevuot": "shevuos",
        "Avodah_Zarah": "avodah-zarah", "Horayot": "horayos", "Zevachim": "zevachim", "Menachot": "menachos",
        "Chullin": "chullin", "Bekhorot": "bechoros", "Arakhin": "arachin", "Temurah": "temurah",
        "Keritot": "kereisos", "Meilah": "meilah", "Niddah": "niddah"
    ]

    static func has(_ ref: DafText.Reference) -> Bool { names[ref.masechta] != nil }

    /// Both sides of each daf, as one document to scroll through.
    static func load(_ ref: DafText.Reference) async throws -> PDFDocument {
        guard let masechta = names[ref.masechta] else { throw URLError(.resourceUnavailable) }
        let all = PDFDocument()
        for daf in ref.dafim {
            for side in ["a", "b"] {
                guard let data = try await page(masechta, daf, side), let doc = PDFDocument(data: data) else { continue }
                for i in 0..<doc.pageCount {
                    if let page = doc.page(at: i) { all.insert(page, at: all.pageCount) }
                }
            }
        }
        guard all.pageCount > 0 else { throw URLError(.resourceUnavailable) }
        return all
    }

    /// Fetches both forms of a daf yomi shiur's daf into the phone's copy.
    static func prefetch(for ep: Episode) {
        guard ep.title.localizedCaseInsensitiveContains("daf yomi"),
              let ref = DafText.reference(in: ep.title) else { return }
        DafText.keep(for: ep)
        Task(priority: .utility) { _ = try? await load(ref) }
    }

    /// Nil if there's no such side (a masechta can end on side a).
    private static func page(_ masechta: String, _ daf: Int, _ side: String) async throws -> Data? {
        let file = folder.appendingPathComponent("\(masechta)_\(daf)\(side).pdf")
        if let saved = try? Data(contentsOf: file) { return saved }
        var url = URLComponents(string: "https://www.shas.org/daf-pdf/api/")!
        url.queryItems = [URLQueryItem(name: "masechta", value: masechta), URLQueryItem(name: "daf", value: "\(daf)"),
                          URLQueryItem(name: "amud", value: side)]
        let (data, response) = try await URLSession.shared.data(from: url.url!)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 400 || status == 404 { return nil }
        guard status == 200, data.starts(with: Data("%PDF".utf8)) else { throw URLError(.badServerResponse) }
        try? data.write(to: file, options: .atomic)
        return data
    }

    private static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("DafPages", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
