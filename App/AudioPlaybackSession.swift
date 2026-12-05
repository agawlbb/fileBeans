import AVFoundation
import MediaPlayer
import UIKit

/// Owns system audio and remote controls while the folder UI is backgrounded.
@MainActor
final class AudioPlaybackSession {
    static let shared = AudioPlaybackSession()
    private(set) var movie: Movie?
    private var queueOwner: FolderViewerCache?
    private(set) var nowPlaying: [String: Any] = [:]
    private let usesSystemAudio: Bool
    private var commands: [(MPRemoteCommand, Any)] = []
    private var observers: [NSObjectProtocol] = []
    private var clock: Any?
    private var artworkImage: UIImage?
    private var artwork: MPMediaItemArtwork?
    private var resumeAfterInterruption = false
    private var intendsPlayback = false
    private var transition: UIBackgroundTaskIdentifier = .invalid
    private var transitionID = UUID()
    private var transitionExpired: (() -> Void)?

    init(usesSystemAudio: Bool = true) {
        self.usesSystemAudio = usesSystemAudio
        for name in [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification, .fileBeansProtectionChanged] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated { self?.receive(note) }
            })
        }
    }

    deinit { for observer in observers { NotificationCenter.default.removeObserver(observer) } }

    func begin(_ movie: Movie) throws {
        guard movie.isAudio else { return }
        if self.movie === movie { queueOwner = movie.audioQueue; update(movie); return }
        self.movie?.stop()
        if usesSystemAudio {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        }
        self.movie = movie
        queueOwner = movie.audioQueue
        intendsPlayback = true
        movie.player.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
        if usesSystemAudio { installCommands() }
        clock = movie.player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, let movie = self.movie else { return }
                self.update(movie)
            }
        }
        update(movie)
    }

    func end(_ movie: Movie) {
        guard self.movie === movie else { return }
        if let clock { movie.player.removeTimeObserver(clock) }
        clock = nil
        for (command, token) in commands { command.removeTarget(token); command.isEnabled = false }
        commands.removeAll()
        self.movie = nil
        resumeAfterInterruption = false
        intendsPlayback = false
        artworkImage = nil; artwork = nil
        nowPlaying = [:]
        if usesSystemAudio { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil }
        if transition == .invalid { queueOwner = nil; deactivate() }
    }

    func update(_ movie: Movie) {
        guard self.movie === movie else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: movie.metadata.title ?? movie.name,
            MPNowPlayingInfoPropertyPlaybackRate: movie.player.rate,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0
        ]
        info[MPMediaItemPropertyArtist] = movie.metadata.artist
        info[MPMediaItemPropertyAlbumTitle] = movie.metadata.album
        let position = movie.player.currentTime().seconds
        if position.isFinite { info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = max(0, position) }
        if let duration = movie.player.currentItem?.duration.seconds, duration.isFinite, duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
            if movie.player.rate == 0, position.isFinite, position >= duration - 0.01 { intendsPlayback = false }
        }
        if artworkImage !== movie.metadata.artwork {
            artworkImage = movie.metadata.artwork
            artwork = artworkImage.map { image in MPMediaItemArtwork(boundsSize: image.size) { _ in image } }
        }
        info[MPMediaItemPropertyArtwork] = artwork
        nowPlaying = info
        if usesSystemAudio {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = info
            MPRemoteCommandCenter.shared().nextTrackCommand.isEnabled = movie.nextAudio != nil
        }
        if movie.player.timeControlStatus == .playing { finishTransition() }
    }

    func play() {
        guard let movie, let item = movie.player.currentItem else { return }
        do { if usesSystemAudio { try AVAudioSession.sharedInstance().setActive(true) } }
        catch { return }
        let duration = item.duration.seconds, position = movie.player.currentTime().seconds
        if duration.isFinite, position.isFinite, position >= duration - 0.1 { movie.player.seek(to: .zero) }
        movie.player.play()
        intendsPlayback = true
        update(movie)
    }

    func pause() {
        resumeAfterInterruption = false
        intendsPlayback = false
        movie?.player.pause()
        if let movie { update(movie) }
    }

    func seek(to position: Double) {
        guard position.isFinite, let movie, let item = movie.player.currentItem else { return }
        let duration = item.duration.seconds
        guard duration.isFinite, duration > 0 else { return }
        movie.player.seek(to: CMTime(seconds: min(max(0, position), duration), preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in if let self, let movie = self.movie { self.update(movie) } }
        }
    }

    @discardableResult func next() -> Bool {
        guard let next = movie?.nextAudio else { return false }
        next(); return true
    }

    /// Cover the bounded network/asset-loading gap between two songs.
    func beginTransition(expired: @escaping () -> Void) {
        transitionExpired = expired
        guard usesSystemAudio, transition == .invalid else { return }
        let id = UUID(); transitionID = id
        transition = UIApplication.shared.beginBackgroundTask(withName: "Next Song") { [weak self] in
            Task { @MainActor in
                guard let self, self.transitionID == id else { return }
                self.transitionExpired?()
                self.finishTransition()
            }
        }
    }

    func finishTransition() {
        let token = transition
        transition = .invalid; transitionExpired = nil
        transitionID = UUID()
        if token != .invalid { UIApplication.shared.endBackgroundTask(token) }
        if movie == nil { queueOwner = nil; deactivate() }
    }

    private func deactivate() {
        if usesSystemAudio { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    private func receive(_ note: Notification) {
        if note.name == .fileBeansProtectionChanged {
            movie?.stop(); finishTransition(); return
        }
        guard let movie else { return }
        if note.name == AVAudioSession.routeChangeNotification,
           let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue,
           reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
            pause()
        }
        if note.name == AVAudioSession.interruptionNotification,
           let value = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue,
           let type = AVAudioSession.InterruptionType(rawValue: value) {
            if type == .began {
                resumeAfterInterruption = intendsPlayback
                movie.player.pause(); update(movie)
            } else {
                let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? NSNumber)?.uintValue ?? 0
                let resume = resumeAfterInterruption && AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
                resumeAfterInterruption = false
                if resume { play() }
            }
        }
    }

    private func installCommands() {
        let center = MPRemoteCommandCenter.shared()
        @MainActor func add(_ command: MPRemoteCommand, action: @escaping @MainActor () -> Void) {
            command.isEnabled = true
            let token = command.addTarget { _ in
                Task { @MainActor in action() }
                return .success
            }
            commands.append((command, token))
        }
        add(center.playCommand) { [weak self] in self?.play() }
        add(center.pauseCommand) { [weak self] in self?.pause() }
        add(center.togglePlayPauseCommand) { [weak self] in
            guard let self else { return }
            if (self.movie?.player.rate ?? 0) > 0 { self.pause() } else { self.play() }
        }
        add(center.nextTrackCommand) { [weak self] in _ = self?.next() }
        center.changePlaybackPositionCommand.isEnabled = true
        let token = center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
        commands.append((center.changePlaybackPositionCommand, token))
    }
}
