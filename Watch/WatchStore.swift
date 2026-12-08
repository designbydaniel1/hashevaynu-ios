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

    // MARK: Auto-download settings (bottom of the watch's list)

    /// Save today's daf and the newest shiurim on the watch on their own,
    /// so they play without the phone or a connection.
    var autoEnabled: Bool { didSet { defaults.set(autoEnabled, forKey: "autoDownload.enabled") } }
    /// How many of the newest shiurim to keep, besides today's daf.
    var autoKeep: Int { didSet { defaults.set(autoKeep, forKey: "autoDownload.keep") } }
    static let keepChoices = [1, 3, 5]
    /// Saved by Auto-download. Only these are removed on their own.
    private(set) var autoIDs: Set<String> = []
    /// Removed or stopped by the listener, so they aren't brought back.
    @ObservationIgnored private var autoDismissed: [String] = []
    @ObservationIgnored private var autoTasks: [String: Int] = [:]
    /// The system's "done" calls for background session wake-ups.
    @ObservationIgnored var backgroundCompletions: [() -> Void] = []

    nonisolated static let autoSessionID = "org.hashevaynu.app.watchkitapp.autodownload"
    /// A background session, so saving carries on after the app leaves the screen.
    private static let autoSession: URLSession = {
        let config = URLSessionConfiguration.background(withIdentifier: WatchStore.autoSessionID)
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        // Never the watch's own mobile data: Wi-Fi, or through the iPhone.
        config.allowsExpensiveNetworkAccess = false
        return URLSession(configuration: config, delegate: WatchAutoDownloadDelegate(), delegateQueue: nil)
    }()

    private let defaults = UserDefaults.standard

    init() {
        let d = UserDefaults.standard
        autoEnabled = d.bool(forKey: "autoDownload.enabled")
        autoKeep = d.object(forKey: "autoDownload.keep") as? Int ?? 3
        autoIDs = Set(d.stringArray(forKey: "autoDownload.ids") ?? [])
        autoDismissed = d.stringArray(forKey: "autoDownload.dismissed") ?? []
        feed = WatchFeed.cached()
        positions = defaults.dictionary(forKey: "positions") as? [String: Double] ?? [:]
        if let data = defaults.data(forKey: "downloads"),
           let list = try? JSONDecoder().decode([WatchShiur].self, from: data) {
            downloaded = list.filter { Self.localURL(for: $0) != nil }
        }
        autoIDs.formIntersection(downloaded.map(\.id))
        // Pick up auto-downloads still running from before.
        Self.autoSession.getAllTasks { tasks in
            let running = tasks.compactMap { t -> (WatchShiur, Int)? in
                WatchAutoDownloadDelegate.shiur(of: t).map { ($0, t.taskIdentifier) }
            }
            Task { @MainActor in
                for (s, id) in running where !self.downloading.contains(s.id) {
                    self.downloading.insert(s.id)
                    self.autoTasks[s.id] = id
                }
            }
        }
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        if let fresh = await WatchFeed.fetch() { feed = fresh }
        autoDownload()
    }

    // MARK: Auto-download

    /// Keeps today's daf and the newest `autoKeep` shiurim on the watch, and removes
    /// older auto-downloads once they're finished, or were never started.
    func autoDownload() {
        guard autoEnabled, let feed else { return }
        var wanted: [WatchShiur] = []
        if let today = feed.today { wanted.append(today) }
        for s in feed.latest.prefix(autoKeep) where !wanted.contains(where: { $0.id == s.id }) { wanted.append(s) }
        for s in wanted where !isFinished(s) && !autoDismissed.contains(s.id) { startAuto(s) }

        let keep = Set(wanted.map(\.id))
        for s in downloaded where autoIDs.contains(s.id) {
            let untouched = position(for: s) == 0
            if isFinished(s) || (!keep.contains(s.id) && untouched) { deleteFile(s) }
        }
    }

    /// Turning Auto-download off stops the ones still saving; saved ones stay.
    func stopAuto() {
        let ids = Set(autoTasks.values)
        Self.autoSession.getAllTasks { tasks in tasks.filter { ids.contains($0.taskIdentifier) }.forEach { $0.cancel() } }
        for id in autoTasks.keys { downloading.remove(id) }
        autoTasks = [:]
    }

    /// Within the last 30 seconds counts as finished, as on the phone.
    private func isFinished(_ s: WatchShiur) -> Bool {
        guard let d = s.duration, d > 0 else { return false }
        return position(for: s) > d - 30
    }

    private func startAuto(_ s: WatchShiur) {
        guard !isDownloaded(s), !downloading.contains(s.id) else { return }
        let task = Self.autoSession.downloadTask(with: s.audio)
        task.taskDescription = WatchAutoDownloadDelegate.describe(s)
        downloading.insert(s.id)
        autoTasks[s.id] = task.taskIdentifier
        task.resume()
    }

    /// From the background session. The file is already in place when `ok`.
    func autoFinished(_ s: WatchShiur, task: Int, ok: Bool) {
        if autoTasks[s.id] == task {
            autoTasks[s.id] = nil
            downloading.remove(s.id)
        }
        guard ok, !isDownloaded(s) else { return }
        downloaded.insert(s, at: 0)
        autoIDs.insert(s.id)
        saveDownloads()
    }

    private func dismissAuto(_ s: WatchShiur) {
        autoDismissed = Array((autoDismissed + [s.id]).suffix(50))
        defaults.set(autoDismissed, forKey: "autoDownload.dismissed")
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
                if ok, !self.isDownloaded(s) {
                    self.downloaded.insert(s, at: 0)
                    self.saveDownloads()
                }
            }
        }
        task.resume()
    }

    /// The listener removed it.
    func remove(_ s: WatchShiur) {
        if autoIDs.contains(s.id) { dismissAuto(s) }
        deleteFile(s)
    }

    private func deleteFile(_ s: WatchShiur) {
        try? FileManager.default.removeItem(at: Self.file(for: s))
        downloaded.removeAll { $0.id == s.id }
        autoIDs.remove(s.id)
        saveDownloads()
    }

    private func saveDownloads() {
        if let data = try? JSONEncoder().encode(downloaded) { defaults.set(data, forKey: "downloads") }
        defaults.set(Array(autoIDs), forKey: "autoDownload.ids")
    }
}

/// Receives the background session's events. Each task carries its shiur in
/// `taskDescription`, so it still knows what it was after watchOS relaunches the app.
private final class WatchAutoDownloadDelegate: NSObject, URLSessionDownloadDelegate {
    static func describe(_ s: WatchShiur) -> String? {
        (try? JSONEncoder().encode(s)).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func shiur(of task: URLSessionTask) -> WatchShiur? {
        guard let text = task.taskDescription, let data = text.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(WatchShiur.self, from: data)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let s = Self.shiur(of: downloadTask) else { return }
        // Move the file before this returns; the system deletes the temp file afterwards.
        var ok = false
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 200
        if (200..<300).contains(status) {
            let dest = WatchStore.file(for: s)
            try? FileManager.default.removeItem(at: dest)
            ok = (try? FileManager.default.moveItem(at: location, to: dest)) != nil
        }
        let id = downloadTask.taskIdentifier
        Task { @MainActor in WatchServices.store.autoFinished(s, task: id, ok: ok) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard error != nil, let s = Self.shiur(of: task) else { return }
        let id = task.taskIdentifier
        Task { @MainActor in WatchServices.store.autoFinished(s, task: id, ok: false) }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        Task { @MainActor in
            let done = WatchServices.store.backgroundCompletions
            WatchServices.store.backgroundCompletions = []
            done.forEach { $0() }
        }
    }
}
