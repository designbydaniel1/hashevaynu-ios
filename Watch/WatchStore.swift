import Foundation
import Observation

/// The watch's shiurim, where the listener stopped in each, and the ones saved on the watch.
@MainActor @Observable
final class WatchStore {
    private(set) var feed: WatchFeed?
    private(set) var isLoading = false
    /// Saved on the watch, newest first, so they play without the phone or Wi-Fi.
    private(set) var downloaded: [WatchShiur] = []
    private(set) var downloading: Set<String> = []
    private(set) var positions: [String: Double] = [:]

    private let defaults = UserDefaults.standard

    init() {
        feed = WatchFeed.cached()
        positions = defaults.dictionary(forKey: "positions") as? [String: Double] ?? [:]
        if let data = defaults.data(forKey: "downloads"),
           let list = try? JSONDecoder().decode([WatchShiur].self, from: data) {
            downloaded = list.filter { Self.localURL(for: $0) != nil }
        }
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        if let fresh = await WatchFeed.fetch() { feed = fresh }
    }

    // MARK: Resume

    func position(for s: WatchShiur) -> Double { positions[s.id] ?? 0 }

    func progress(for s: WatchShiur) -> Double? {
        guard let p = positions[s.id], p > 0, let d = s.duration, d > 0 else { return nil }
        return min(p / d, 1)
    }

    func setPosition(_ t: Double, for s: WatchShiur) {
        positions[s.id] = t
        defaults.set(positions, forKey: "positions")
    }

    // MARK: Saved on the watch

    nonisolated static func file(for s: WatchShiur) -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(s.id).appendingPathExtension("mp3")
    }

    nonisolated static func localURL(for s: WatchShiur) -> URL? {
        let f = file(for: s)
        return FileManager.default.fileExists(atPath: f.path) ? f : nil
    }

    func isDownloaded(_ s: WatchShiur) -> Bool { downloaded.contains { $0.id == s.id } }

    func download(_ s: WatchShiur) {
        guard !isDownloaded(s), !downloading.contains(s.id) else { return }
        downloading.insert(s.id)
        let task = URLSession.shared.downloadTask(with: s.audio) { [weak self] tmp, _, error in
            var ok = false
            if let tmp, error == nil {
                let dest = WatchStore.file(for: s)
                try? FileManager.default.removeItem(at: dest)
                ok = (try? FileManager.default.moveItem(at: tmp, to: dest)) != nil
            }
            Task { @MainActor in
                guard let self else { return }
                self.downloading.remove(s.id)
                if ok {
                    self.downloaded.insert(s, at: 0)
                    self.saveDownloads()
                }
            }
        }
        task.resume()
    }

    func remove(_ s: WatchShiur) {
        try? FileManager.default.removeItem(at: Self.file(for: s))
        downloaded.removeAll { $0.id == s.id }
        saveDownloads()
    }

    private func saveDownloads() {
        if let data = try? JSONEncoder().encode(downloaded) { defaults.set(data, forKey: "downloads") }
    }
}
