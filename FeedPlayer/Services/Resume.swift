import Foundation

/// Coming back after quitting the app: the shiur you were on is loaded (paused) and
/// the tab and pages you had open are open again.
enum Resume {
    /// Off for the build job's screenshots (`-restore NO`), so each one starts clean.
    static var isOn: Bool { UserDefaults.standard.string(forKey: "restore") != "NO" }
}

/// The pages that can be open on a tab are saved by name, then looked up again in the
/// downloaded playlists. One that no longer exists just isn't reopened.
private struct Gone: Error {}

extension Series: Codable {
    init(from decoder: Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        let found = MainActor.assumeIsolated {
            AppServices.playlists.playlists.first { $0.name == name }
        }
        guard let found else { throw Gone() }
        self = found
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(name)
    }
}

extension SeriesSection: Codable {
    init(from decoder: Decoder) throws {
        let title = try decoder.singleValueContainer().decode(String.self)
        let found = MainActor.assumeIsolated {
            AppServices.playlists.sections.first { $0.title == title }
        }
        guard let found else { throw Gone() }
        self.init(title: title, items: found.playlists)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(title)
    }
}

extension Speaker: Codable {
    init(from decoder: Decoder) throws {
        let id = try decoder.singleValueContainer().decode(String.self)
        guard let found = Speaker.all.first(where: { $0.id == id }) else { throw Gone() }
        self = found
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(id)
    }
}
