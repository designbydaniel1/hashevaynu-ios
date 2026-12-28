import AVFoundation
import MediaPlayer
import Observation
import UIKit

@MainActor @Observable
final class AudioPlayer {
    private(set) var current: Episode?
    /// Where the current shiur was started from; decides what autoplay picks next.
    private(set) var source: PlaySource = .feed
    private(set) var isPlaying = false
    private(set) var isBuffering = false
    var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    var rate: Float = 1.0 { didSet { if isPlaying { player.rate = rate }; updateNowPlaying() } }

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var artwork: MPMediaItemArtwork?
    @ObservationIgnored private var isScrubbing = false
    @ObservationIgnored private let library: Library
    @ObservationIgnored private var lastSaved: TimeInterval = 0
    /// Carries on after a call, Siri, or another app's audio.
    @ObservationIgnored private var interruptions: AudioInterruptions?
    /// What to play when a shiur ends (set up in AppServices); nil stops.
    @ObservationIgnored var nextEpisode: ((Episode, PlaySource) -> Episode?)?
    /// Shiurim the listener is likely to play next, already connected and checked,
    /// so they start sooner on a slow connection (see `prewarm`).
    @ObservationIgnored private var warm: [String: (asset: AVURLAsset, at: Date)] = [:]
    /// The next autoplay shiur has been warmed for the current one.
    @ObservationIgnored private var warmedNext = false
    /// The current shiur was already reloaded once after a network failure.
    @ObservationIgnored private var retried = false
    @ObservationIgnored private var failObserver: NSObjectProtocol?
    @ObservationIgnored private var itemStatus: NSKeyValueObservation?

    init(library: Library) {
        self.library = library
        Self.setUpSession()
        setupRemoteCommands()
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, !self.isScrubbing, self.player.currentItem != nil else { return }
                self.currentTime = time.seconds.isFinite ? time.seconds : 0
                if let d = self.player.currentItem?.duration.seconds, d.isFinite, d > 0 {
                    self.duration = d
                }
                if abs(self.currentTime - self.lastSaved) >= 5 { self.savePosition() }
                // A minute from the end: get the next autoplay shiur ready.
                if !self.warmedNext, self.duration > 0, self.duration - self.currentTime < 60,
                   let ep = self.current, let next = self.nextEpisode?(ep, self.source) {
                    self.warmedNext = true
                    self.prewarm(next)
                }
            }
        }
        statusObservation = player.observe(\.timeControlStatus) { [weak self] p, _ in
            let buffering = p.timeControlStatus == .waitingToPlayAtSpecifiedRate
            Task { @MainActor in self?.isBuffering = buffering }
        }
        interruptions = AudioInterruptions(
            isPlaying: { [weak self] in self?.isPlaying ?? false },
            stopped: { [weak self] in self?.stoppedOnItsOwn() },
            resume: { [weak self] in self?.play() },
            restoreSession: { Self.setUpSession() })
        restoreLast()
    }

    // MARK: The shiur you were on

    private struct Last: Codable { let episode: Episode; let source: PlaySource }
    private static let lastKey = "resume.shiur"

    /// Puts the last shiur back in the player, paused where it stopped.
    private func restoreLast() {
        guard Resume.isOn, let data = UserDefaults.standard.data(forKey: Self.lastKey),
              let last = try? JSONDecoder().decode(Last.self, from: data) else { return }
        current = last.episode
        source = last.source
        duration = last.episode.duration ?? 0
        currentTime = library.position(for: last.episode)
        lastSaved = currentTime
    }

    private func rememberLast(_ episode: Episode) {
        library.listened(to: episode)
        if let data = try? JSONEncoder().encode(Last(episode: episode, source: source)) {
            UserDefaults.standard.set(data, forKey: Self.lastKey)
        }
    }

    /// Loads the restored shiur's audio without playing it, so Play starts at once.
    /// Call when the app is on screen.
    func preload() {
        if let current, player.currentItem == nil { load(current, at: currentTime) }
    }

    /// Long spoken audio: plays with the screen locked and in the background,
    /// and pauses other apps' audio while it plays.
    private static func setUpSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
    }

    // MARK: Controls

    func play(_ episode: Episode, from source: PlaySource = .feed) {
        self.source = source
        if current?.id == episode.id { play(); return }
        savePosition()
        current = episode
        // A daf's text and printed page, ready before they're asked for.
        DafPages.prefetch(for: episode)
        rememberLast(episode)
        let resumeAt = library.position(for: episode)
        currentTime = resumeAt
        lastSaved = resumeAt
        duration = episode.duration ?? 0
        load(episode, at: resumeAt > 5 ? resumeAt - 3 : 0)
        play()
    }

    private func load(_ episode: Episode, at time: TimeInterval) {
        artwork = Self.defaultArtwork
        warmedNext = false
        retried = false

        let item = makeItem(for: episode)
        player.replaceCurrentItem(with: item)
        watchForFailure(of: item)
        observeEnd(of: item)
        if time > 0 {
            player.seek(to: CMTime(seconds: time, preferredTimescale: 600))
        }
        loadArtwork(for: episode)
    }

    private func observeEnd(of item: AVPlayerItem) {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let ep = self.current else { return }
                self.library.markFinished(ep)
                self.lastSaved = 0
                // Autoplay: carry on with the next shiur from the same place.
                if let next = self.nextEpisode?(ep, self.source) {
                    self.currentTime = 0
                    self.play(next, from: self.source)
                    return
                }
                self.isPlaying = false
                self.updateNowPlaying()
            }
        }
    }

    // MARK: Starting quickly on a slow connection

    /// The downloaded copy when there is one (works offline); else a shiur warmed up
    /// in advance; else a new stream.
    private func makeItem(for episode: Episode) -> AVPlayerItem {
        if let local = DownloadStore.localURL(for: episode) { return AVPlayerItem(url: local) }
        return AVPlayerItem(asset: takeWarm(episode) ?? AVURLAsset(url: episode.audioURL))
    }

    /// Gets a shiur ready before it's tapped, the way podcast apps do: follows SoundCloud's
    /// redirect to the audio server, opens the connection and reads the start of the file.
    /// Only a few kilobytes; skipped in Low Data Mode. Call for the shiur most likely next
    /// (the newest one, the first in Continue listening, today's daf, the next in autoplay).
    func prewarm(_ episode: Episode) {
        guard episode.id != current?.id, warm[episode.id] == nil,
              DownloadStore.localURL(for: episode) == nil else { return }
        // Keep a handful, and none old enough for the audio server's link to have expired.
        warm = warm.filter { Date.now.timeIntervalSince($0.value.at) < 20 * 60 }
        if warm.count >= 4, let oldest = warm.min(by: { $0.value.at < $1.value.at })?.key { warm[oldest] = nil }
        let asset = AVURLAsset(url: episode.audioURL, options: [AVURLAssetAllowsConstrainedNetworkAccessKey: false])
        warm[episode.id] = (asset, .now)
        Task {
            // Not playable (offline, Low Data Mode): drop it, so a play starts afresh.
            if (try? await asset.load(.isPlayable)) != true { warm[episode.id] = nil }
        }
    }

    private func takeWarm(_ episode: Episode) -> AVURLAsset? {
        guard let entry = warm.removeValue(forKey: episode.id),
              Date.now.timeIntervalSince(entry.at) < 20 * 60 else { return nil }
        // Still loading is fine: the play picks up where the warm-up got to.
        switch entry.asset.status(of: .isPlayable) {
        case .failed, .loaded(false): return nil
        default: return entry.asset
        }
    }

    /// A dropped connection or an expired link: load the shiur again where it stopped, once.
    private func watchForFailure(of item: AVPlayerItem) {
        if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
        failObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.recover() }
        }
        itemStatus = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in self?.recover() }
        }
    }

    private func recover() {
        guard let ep = current, !retried else { return }
        retried = true
        let resumeAt = currentTime
        let wasPlaying = isPlaying
        let item = AVPlayerItem(url: DownloadStore.localURL(for: ep) ?? ep.audioURL)
        player.replaceCurrentItem(with: item)
        observeEnd(of: item)
        watchForFailure(of: item)
        if resumeAt > 1 { player.seek(to: CMTime(seconds: resumeAt, preferredTimescale: 600)) }
        if wasPlaying { player.playImmediately(atRate: rate) }
    }

    func play() {
        guard let current else { return }
        // Restored from last time and not loaded yet, or loading it failed (offline).
        if player.currentItem == nil || player.currentItem?.status == .failed {
            load(current, at: currentTime)
        }
        library.listened(to: current)
        // Played to the end with nothing after it: playing again starts over.
        if duration > 0, currentTime >= duration - 1 { seek(to: 0) }
        interruptions?.listenerPlayed()
        try? AVAudioSession.sharedInstance().setActive(true)
        player.playImmediately(atRate: rate)
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        interruptions?.listenerPaused()
        player.pause()
        isPlaying = false
        savePosition()
        updateNowPlaying()
    }

    /// iOS stopped the audio (a call, or the headphones or car disconnected).
    private func stoppedOnItsOwn() {
        player.pause()
        isPlaying = false
        savePosition()
        updateNowPlaying()
    }

    func togglePlayPause() { isPlaying ? pause() : play() }

    func skip(by seconds: TimeInterval) { seek(to: currentTime + seconds) }

    func seek(to time: TimeInterval) {
        let t = max(0, duration > 0 ? min(time, duration) : time)
        currentTime = t
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in self?.updateNowPlaying() }
        }
    }

    /// Call while the user drags the progress slider so the timer doesn't fight them.
    func setScrubbing(_ scrubbing: Bool) {
        isScrubbing = scrubbing
        if !scrubbing { seek(to: currentTime) }
    }

    func savePosition() {
        guard let ep = current, currentTime > 0 else { return }
        // Within the last 30 seconds counts as finished.
        if duration > 0, currentTime > duration - 30 { library.markFinished(ep) }
        else { library.setPosition(currentTime, for: ep) }
        lastSaved = currentTime
    }

    // MARK: Lock screen / Control Center

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in self?.play(); return .success }
        c.pauseCommand.addTarget { [weak self] _ in self?.pause(); return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in self?.togglePlayPause(); return .success }
        c.skipForwardCommand.preferredIntervals = [30]
        c.skipForwardCommand.addTarget { [weak self] _ in self?.skip(by: 30); return .success }
        c.skipBackwardCommand.preferredIntervals = [15]
        c.skipBackwardCommand.addTarget { [weak self] _ in self?.skip(by: -15); return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: e.positionTime)
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let ep = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: ep.title,
            MPMediaItemPropertyArtist: Shiurim.speaker(of: ep),
            MPMediaItemPropertyAlbumTitle: "Hashevaynu",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0,
        ]
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        DafActivityController.update(current: ep, playing: isPlaying, time: currentTime, duration: duration,
                                     rate: rate, finished: library.finished)
    }

    private static let defaultArtwork: MPMediaItemArtwork? = UIImage(named: "DefaultThumb").map { image in
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private func loadArtwork(for episode: Episode) {
        guard let url = episode.imageURL else { return }
        Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data),
                  current?.id == episode.id else { return }
            artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            updateNowPlaying()
        }
    }
}
