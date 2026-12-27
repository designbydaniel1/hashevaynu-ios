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

    // MARK: Auto-download settings (More > Downloads)

    /// Download the newest shiurim on their own, so they're ready with no connection.
    var autoEnabled: Bool { didSet { defaults.set(autoEnabled, forKey: "autoDownload.enabled") } }
    /// Wait for Wi-Fi, so it doesn't use mobile data.
    var autoWiFiOnly: Bool { didSet { defaults.set(autoWiFiOnly, forKey: "autoDownload.wifiOnly") } }
    /// How many of the newest shiurim to keep on the phone.
    var autoKeep: Int { didSet { defaults.set(autoKeep, forKey: "autoDownload.keep") } }
    static let keepChoices = [1, 3, 5, 10]

    /// Shiurim that Auto-download saved. Only these are ever removed on their own;
    /// a shiur the listener downloaded themselves stays until they remove it.
    private(set) var autoIDs: Set<String> = []
    /// Shiurim the listener removed or stopped, so Auto-download doesn't bring them back.
    @ObservationIgnored private var autoDismissed: [String] = []

    private let defaults = UserDefaults.standard
    @ObservationIgnored private var tasks: [String: URLSessionDownloadTask] = [:]
    @ObservationIgnored private var observers: [String: NSKeyValueObservation] = [:]
    /// Auto-downloads go through a background session, so they finish even after
    /// the app is closed, and wait for Wi-Fi when they should.
    private static let autoSession: URLSession = {
        let config = URLSessionConfiguration.background(withIdentifier: DownloadStore.autoSessionID)
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        return URLSession(configuration: config, delegate: AutoDownloadDelegate(), delegateQueue: nil)
    }()
    nonisolated static let autoSessionID = "org.hashevaynu.app.autodownload"
    /// iOS's "done" call for a background session that woke the app.
    @ObservationIgnored var backgroundCompletion: (() -> Void)?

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
        let d = UserDefaults.standard
        autoEnabled = d.bool(forKey: "autoDownload.enabled")
        autoWiFiOnly = d.object(forKey: "autoDownload.wifiOnly") as? Bool ?? true
        autoKeep = d.object(forKey: "autoDownload.keep") as? Int ?? 3
        autoIDs = Set(d.stringArray(forKey: "autoDownload.ids") ?? [])
        autoDismissed = d.stringArray(forKey: "autoDownload.dismissed") ?? []
        if let data = d.data(forKey: "downloads"),
           let list = try? JSONDecoder().decode([Episode].self, from: data) {
            // Drop any whose file has gone missing.
            downloaded = list.filter { Self.localURL(for: $0) != nil }
        }
        autoIDs.formIntersection(downloaded.map(\.id))
        // Pick up auto-downloads still running from before the app closed.
        Self.autoSession.getAllTasks { tasks in
            let running = tasks.compactMap { t -> (Episode, URLSessionDownloadTask)? in
                guard let dt = t as? URLSessionDownloadTask, let ep = AutoDownloadDelegate.episode(of: dt) else { return nil }
                return (ep, dt)
            }
            Task { @MainActor in
                for (ep, t) in running where self.active[ep.id] == nil {
                    self.active[ep.id] = 0
                    self.tasks[ep.id] = t
                }
            }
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
        if tasks[ep.id]?.taskDescription != nil { dismissAuto(ep) }
        tasks[ep.id]?.cancel()
        cleanup(ep)
    }

    /// The listener removed a download.
    func remove(_ ep: Episode) {
        if autoIDs.contains(ep.id) { dismissAuto(ep) }
        deleteFile(ep)
    }

    private func deleteFile(_ ep: Episode) {
        try? FileManager.default.removeItem(at: Self.file(for: ep))
        downloaded.removeAll { $0.id == ep.id }
        autoIDs.remove(ep.id)
        save()
    }

    // MARK: Auto-download

    /// Keeps the newest `autoKeep` shiurim on the phone: downloads any that are missing,
    /// and removes older auto-downloads once they're finished, or were never started.
    /// Runs when the feed refreshes, in the app and in the background.
    /// - Parameter latest: the feed's shiurim, newest first.
    func autoDownload(latest: [Episode]) {
        guard autoEnabled, !latest.isEmpty else { return }
        let library = AppServices.library
        let newest = Array(latest.prefix(autoKeep))
        for ep in newest where !library.finished.contains(ep.id) && !autoDismissed.contains(ep.id) {
            startAuto(ep)
        }
        // Tidy up: finished ones, and older ones the listener never started.
        let keep = Set(newest.map(\.id))
        let playing = AppServices.player.current?.id
        for ep in downloaded where autoIDs.contains(ep.id) && ep.id != playing {
            // A played shiur being listened to again (it has a position) stays.
            let done = library.finished.contains(ep.id) && library.position(for: ep) == 0
            let untouched = library.position(for: ep) == 0
            if done || (!keep.contains(ep.id) && untouched) { deleteFile(ep) }
        }
    }

    private func dismissAuto(_ ep: Episode) {
        autoDismissed.append(ep.id)
        autoDismissed = Array(autoDismissed.suffix(50))
        defaults.set(autoDismissed, forKey: "autoDownload.dismissed")
    }

    private func startAuto(_ ep: Episode) {
        guard active[ep.id] == nil, status(ep) != .downloaded else { return }
        var request = URLRequest(url: ep.audioURL)
        request.allowsCellularAccess = !autoWiFiOnly
        request.allowsExpensiveNetworkAccess = !autoWiFiOnly
        let task = Self.autoSession.downloadTask(with: request)
        task.taskDescription = AutoDownloadDelegate.describe(ep)
        active[ep.id] = 0
        tasks[ep.id] = task
        task.resume()
    }

    /// Called by the background session as an auto-download moves along.
    func autoProgress(_ ep: Episode, task: Int, _ fraction: Double) {
        guard tasks[ep.id]?.taskIdentifier == task else { return }
        active[ep.id] = fraction
    }

    /// Called by the background session when an auto-download ends. The file is already in place.
    func autoFinished(_ ep: Episode, task: Int, ok: Bool) {
        // Only clear the progress if it's this task's (not a newer one started since).
        if tasks[ep.id] == nil || tasks[ep.id]?.taskIdentifier == task { cleanup(ep) }
        guard ok else { return }   // tried again at the next refresh; no error shown
        downloaded.removeAll { $0.id == ep.id }
        downloaded.insert(ep, at: 0)
        autoIDs.insert(ep.id)
        save()
        DafText.keep(for: ep)
    }

    /// Turning Auto-download off stops the ones still waiting; finished ones stay.
    func stopAuto() {
        for id in active.keys where tasks[id]?.taskDescription != nil {
            tasks[id]?.cancel()
            active[id] = nil
            tasks[id] = nil
        }
    }

    private func finish(_ ep: Episode, ok: Bool) {
        cleanup(ep)
        if ok {
            downloaded.removeAll { $0.id == ep.id }
            downloaded.insert(ep, at: 0)
            autoIDs.remove(ep.id)   // the listener's own download: never removed on its own
            save()
            DafText.keep(for: ep)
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
        defaults.set(Array(autoIDs), forKey: "autoDownload.ids")
    }
}

/// Receives the background session's events. Each task carries its shiur
/// (in `taskDescription`), so it still knows what it was after iOS relaunches the app.
private final class AutoDownloadDelegate: NSObject, URLSessionDownloadDelegate {
    static func describe(_ ep: Episode) -> String? {
        (try? JSONEncoder().encode(ep)).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func episode(of task: URLSessionTask) -> Episode? {
        guard let text = task.taskDescription, let data = text.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Episode.self, from: data)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let ep = Self.episode(of: downloadTask) else { return }
        // Move the file before this returns; iOS deletes the temp file afterwards.
        var ok = false
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 200
        if (200..<300).contains(status) {
            let dest = DownloadStore.file(for: ep)
            try? FileManager.default.removeItem(at: dest)
            ok = (try? FileManager.default.moveItem(at: location, to: dest)) != nil
        }
        let id = downloadTask.taskIdentifier
        Task { @MainActor in AppServices.downloads.autoFinished(ep, task: id, ok: ok) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0, let ep = Self.episode(of: downloadTask) else { return }
        let fraction = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        let id = downloadTask.taskIdentifier
        Task { @MainActor in AppServices.downloads.autoProgress(ep, task: id, fraction) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        // Success was handled when the file arrived.
        guard error != nil, let ep = Self.episode(of: task) else { return }
        let id = task.taskIdentifier
        Task { @MainActor in AppServices.downloads.autoFinished(ep, task: id, ok: false) }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        Task { @MainActor in
            AppServices.downloads.backgroundCompletion?()
            AppServices.downloads.backgroundCompletion = nil
        }
    }
}
