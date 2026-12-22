import AVFoundation
import MediaPlayer
import Observation

/// Plays shiurim on the TV, and resumes where the listener stopped.
@MainActor @Observable
final class TVPlayer {
    private(set) var current: Episode?
    private(set) var isPlaying = false
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0
    var rate: Float = 1.0 { didSet { if isPlaying { player.rate = rate }; updateNowPlaying() } }

    static let rates: [Float] = [1, 1.25, 1.5, 1.75, 2, 0.75]

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    /// Carries on after a call, Siri, or another app's audio.
    @ObservationIgnored private var interruptions: AudioInterruptions?
    @ObservationIgnored private let library: Library

    init(library: Library) {
        self.library = library
        Self.setUpSession()
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, let ep = self.current else { return }
                self.currentTime = time.seconds.isFinite ? time.seconds : 0
                if let d = self.player.currentItem?.duration.seconds, d.isFinite, d > 0 { self.duration = d }
                if Int(self.currentTime) % 5 == 0 { self.library.setPosition(self.currentTime, for: ep) }
            }
        }
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in self?.resume(); return .success }
        c.pauseCommand.addTarget { [weak self] _ in self?.pause(); return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in self?.togglePlayPause(); return .success }
        c.skipForwardCommand.preferredIntervals = [30]
        c.skipForwardCommand.addTarget { [weak self] _ in self?.skip(by: 30); return .success }
        c.skipBackwardCommand.preferredIntervals = [15]
        c.skipBackwardCommand.addTarget { [weak self] _ in self?.skip(by: -15); return .success }
        interruptions = AudioInterruptions(
            isPlaying: { [weak self] in self?.isPlaying ?? false },
            stopped: { [weak self] in self?.stoppedOnItsOwn() },
            resume: { [weak self] in self?.resume() },
            restoreSession: { Self.setUpSession() })
    }

    private static func setUpSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
    }

    func play(_ ep: Episode) {
        if current?.id == ep.id { resume(); return }
        if let old = current { library.setPosition(currentTime, for: old) }
        current = ep
        duration = ep.duration ?? 0
        let resumeAt = library.position(for: ep)
        currentTime = resumeAt
        player.replaceCurrentItem(with: AVPlayerItem(url: ep.audioURL))
        if resumeAt > 5 { player.seek(to: CMTime(seconds: resumeAt - 3, preferredTimescale: 600)) }
        resume()
    }

    func resume() {
        guard current != nil else { return }
        interruptions?.listenerPlayed()
        // Off the main thread: activating can take a moment and would freeze the screen.
        DispatchQueue.global(qos: .userInitiated).async { try? AVAudioSession.sharedInstance().setActive(true) }
        player.playImmediately(atRate: rate)
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        interruptions?.listenerPaused()
        player.pause()
        isPlaying = false
        if let ep = current { library.setPosition(currentTime, for: ep) }
        updateNowPlaying()
    }

    /// The system stopped the audio (a call, or the headphones disconnected).
    private func stoppedOnItsOwn() {
        player.pause()
        isPlaying = false
        if let s = current { library.setPosition(currentTime, for: s) }
        updateNowPlaying()
    }

    func togglePlayPause() { isPlaying ? pause() : resume() }

    func skip(by seconds: Double) {
        let t = max(0, duration > 0 ? min(currentTime + seconds, duration) : currentTime + seconds)
        currentTime = t
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600))
        updateNowPlaying()
    }

    func nextRate() {
        let i = Self.rates.firstIndex(of: rate) ?? 0
        rate = Self.rates[(i + 1) % Self.rates.count]
    }

    private func updateNowPlaying() {
        guard let ep = current else { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: ep.title,
            MPMediaItemPropertyAlbumTitle: "Hashevaynu",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0,
        ]
    }
}
