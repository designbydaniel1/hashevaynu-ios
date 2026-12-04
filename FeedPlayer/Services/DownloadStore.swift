import Foundation
import Observation

/// Shiurim saved to the phone, so they play without a connection.
/// Files live in Application Support/Downloads, so iOS doesn't clear them.
@MainActor @Observable
final class DownloadStore {
    enum Status: Equatable { case none, downloading(Double), downloaded, failed }

    /// Downloaded shiurim, newest first, kept in full so they show even offline.
    private(set) var downloaded: [Episode] = []
    private(set) var active: [String: Double] = [:]
    private(set) var failed: Set<String> = []

    /// Ids the app downloaded by itself (not the listener). Only these are ever cleaned up automatically.
    private(set) var autoDownloaded: Set<String> = []
    /// Auto-downloads the listener removed, so we don't fetch them again.
    private var dismissed: Set<String> = []

    private let defaults = UserDefaults.standard
    @ObservationIgnored private var tasks: [String: URLSessionDownloadTask] = [:]
    @ObservationIgnored private var observers: [String: NSKeyValueObservation] = [:]

    nonisolated static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// The file for a shiur, named from its id so it's safe on disk.
    nonisolated static func file(for ep: Episode) -> URL {
        let safe = ep.id.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? String($0) : "_" }.joined()
        return folder.appendingPathComponent(safe).appendingPathExtension("mp3")
    }

    /// The local copy, if the shiur has been downloaded.
    nonisolated static func localURL(for ep: Episode) -> URL? {
        let f = file(for: ep)
        return FileManager.default.fileExists(atPath: f.path) ? f : nil
    }

    init() {
        if let data = defaults.data(forKey: "downloads"),
           let list = try? JSONDecoder().decode([Episode].self, from: data) {
            // Drop any whose file has gone missing.
            downloaded = list.filter { Self.localURL(for: $0) != nil }
        }
        autoDownloaded = Set(defaults.stringArray(forKey: "downloads.auto") ?? [])
        dismissed = Set(defaults.stringArray(forKey: "downloads.autoDismissed") ?? [])
    }

    // MARK: Auto-download

    /// The listener's switch in More. On by default.
    var autoEnabled: Bool {
        get { access(keyPath: \.autoEnabled); return defaults.object(forKey: "downloads.autoEnabled") as? Bool ?? true }
        set { withMutation(keyPath: \.autoEnabled) { defaults.set(newValue, forKey: "downloads.autoEnabled") } }
    }

    /// Keeps the newest shiur on the phone. An auto-downloaded shiur stays until
    /// two newer shiurim have come out, then it's removed to save space.
    /// Shiurim the listener downloaded themselves are never touched.
    /// - Parameters:
    ///   - all: every known shiur, newest first.
    ///   - playing: the shiur in the player, which is never deleted mid-listen.
    func syncAuto(with all: [Episode], playing: Episode?) {
        guard let newest = all.first else { return }

        // Clean up auto-downloads that now have two (or more) newer shiurim above them.
        for id in autoDownloaded {
            guard let ep = downloaded.first(where: { $0.id == id }) ?? all.first(where: { $0.id == id }) else {
                autoDownloaded.remove(id); continue
            }
            let newer = all.filter { Shiurim.when($0) > Shiurim.when(ep) && $0.id != ep.id }.count
            guard newer >= 2, ep.id != playing?.id else { continue }
            if active[id] != nil { tasks[id]?.cancel(); cleanup(ep) }
            try? FileManager.default.removeItem(at: Self.file(for: ep))
            downloaded.removeAll { $0.id == id }
            autoDownloaded.remove(id)
        }
        // Forget dismissals that are long out of the window.
        let window = Set(all.prefix(3).map(\.id))
        dismissed.formIntersection(window)
        save()

        guard autoEnabled, !dismissed.contains(newest.id) else { return }
        switch status(newest) {
        case .downloaded, .downloading: return
        case .none, .failed:
            autoDownloaded.insert(newest.id)
            save()
            start(newest)
        }
    }

    func status(_ ep: Episode) -> Status {
        if let p = active[ep.id] { return .downloading(p) }
        if downloaded.contains(where: { $0.id == ep.id }) { return .downloaded }
        if failed.contains(ep.id) { return .failed }
        return .none
    }

    func start(_ ep: Episode) {
        guard active[ep.id] == nil, status(ep) != .downloaded else { return }
        failed.remove(ep.id)
        active[ep.id] = 0
        let task = URLSession.shared.downloadTask(with: ep.audioURL) { [weak self] tmp, response, error in
            // Move the file before this handler returns; iOS deletes the temp file afterwards.
            var ok = false
            if let tmp, error == nil, (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true {
                let dest = DownloadStore.file(for: ep)
                try? FileManager.default.removeItem(at: dest)
                ok = (try? FileManager.default.moveItem(at: tmp, to: dest)) != nil
            }
            Task { @MainActor in self?.finish(ep, ok: ok) }
        }
        observers[ep.id] = task.progress.observe(\.fractionCompleted) { [weak self] p, _ in
            let f = p.fractionCompleted
            Task { @MainActor in if self?.active[ep.id] != nil { self?.active[ep.id] = f } }
        }
        tasks[ep.id] = task
        task.resume()
    }

    func cancel(_ ep: Episode) {
        tasks[ep.id]?.cancel()
        cleanup(ep)
        // Cancelling an auto-download counts as "not this one, thanks".
        if autoDownloaded.remove(ep.id) != nil { dismissed.insert(ep.id); save() }
    }

    func remove(_ ep: Episode) {
        try? FileManager.default.removeItem(at: Self.file(for: ep))
        downloaded.removeAll { $0.id == ep.id }
        if autoDownloaded.remove(ep.id) != nil { dismissed.insert(ep.id) }
        save()
    }

    private func finish(_ ep: Episode, ok: Bool) {
        // A cancelled download still calls back (with an error). It was already cleaned up,
        // so don't mark it failed or show "Download didn't finish".
        guard active[ep.id] != nil else { return }
        cleanup(ep)
        if ok {
            downloaded.removeAll { $0.id == ep.id }
            downloaded.insert(ep, at: 0)
            save()
        } else {
            failed.insert(ep.id)
        }
    }

    private func cleanup(_ ep: Episode) {
        active[ep.id] = nil
        tasks[ep.id] = nil
        observers[ep.id]?.invalidate()
        observers[ep.id] = nil
    }

    private func save() {
        if let data = try? JSONEncoder().encode(downloaded) { defaults.set(data, forKey: "downloads") }
        defaults.set(Array(autoDownloaded), forKey: "downloads.auto")
        defaults.set(Array(dismissed), forKey: "downloads.autoDismissed")
    }
}
