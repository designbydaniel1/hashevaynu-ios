import AVFoundation
#if os(iOS) || os(tvOS)
import UIKit
#endif

/// Brings a shiur back after something else took the audio: a phone or FaceTime call,
/// Siri, an alarm, a navigation prompt, or another app playing sound.
/// When that ends, the shiur carries on from where it stopped.
/// Used by the iPhone, iPad, CarPlay, Apple Watch and Apple TV players, so they all behave the same.
///
/// The player says when the listener pauses or plays themselves (`listenerPaused`,
/// `listenerPlayed`): a shiur the listener paused is never started again on its own.
@MainActor
final class AudioInterruptions {
    /// Playback stopped because of an interruption, not because the listener paused.
    private(set) var waitingToResume = false

    private let isPlaying: @MainActor () -> Bool
    private let stopped: @MainActor () -> Void
    private let resume: @MainActor () -> Void
    private let restoreSession: @MainActor () -> Void
    private var observers: [NSObjectProtocol] = []

    /// - Parameters:
    ///   - isPlaying: whether the player thinks it is playing.
    ///   - stopped: the audio stopped without the listener asking (show Paused, save the position).
    ///   - resume: play again.
    ///   - restoreSession: set the audio session up again after iOS resets its media services.
    init(isPlaying: @escaping @MainActor () -> Bool,
         stopped: @escaping @MainActor () -> Void,
         resume: @escaping @MainActor () -> Void,
         restoreSession: @escaping @MainActor () -> Void) {
        self.isPlaying = isPlaying
        self.stopped = stopped
        self.resume = resume
        self.restoreSession = restoreSession

        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: session, queue: .main) { [weak self] note in
            let info = note.userInfo
            MainActor.assumeIsolated { self?.interruption(info) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification,
                                            object: session, queue: .main) { [weak self] note in
            let info = note.userInfo
            MainActor.assumeIsolated { self?.routeChanged(info) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                            object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restoreSession() }
        })
        #if os(iOS) || os(tvOS)
        // Some apps (many video and social apps) never tell iOS they are done with the audio,
        // so no "interruption ended" arrives. Then the shiur carries on when Hashevaynu is opened again.
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.becameActive() }
        })
        #endif
    }

    /// The listener pressed Pause: stay paused.
    func listenerPaused() { waitingToResume = false }

    /// The listener pressed Play (or picked a shiur): nothing left to resume.
    func listenerPlayed() { waitingToResume = false }

    private func interruption(_ info: [AnyHashable: Any]?) {
        guard let raw = info?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            guard isPlaying() else { return }
            waitingToResume = true
            stopped()
        case .ended:
            // Carry on even if iOS doesn't suggest it (it doesn't after some apps),
            // because the listener wants the shiur to continue whenever the other audio is done.
            resumeSoon()
        @unknown default:
            break
        }
    }

    private func routeChanged(_ info: [AnyHashable: Any]?) {
        guard let raw = info?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        // Headphones unplugged, AirPods taken out, or the car's Bluetooth or CarPlay disconnected:
        // iOS pauses, as every audio app does, so the shiur doesn't suddenly play out loud.
        // Keep the screen in step, and don't start it again on its own.
        if reason == .oldDeviceUnavailable, isPlaying() {
            waitingToResume = false
            stopped()
        }
    }

    #if os(iOS) || os(tvOS)
    private func becameActive() {
        guard waitingToResume, !AVAudioSession.sharedInstance().isOtherAudioPlaying else { return }
        resumeSoon()
    }
    #endif

    private func resumeSoon() {
        guard waitingToResume else { return }
        // A moment's wait lets the car or headphones switch back from the call.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.waitingToResume else { return }
                self.waitingToResume = false
                self.resume()
            }
        }
    }
}
