import SwiftUI
import AVKit

/// All deadlines use monotonic seconds; callers supply the clock for deterministic tests.
struct VideoControlsState {
    private(set) var visible = true
    private(set) var playing = false
    private(set) var scrubbing = false
    private var hideAt: TimeInterval?
    private var exitThrough: TimeInterval?

    mutating func update(playing: Bool, now: TimeInterval) {
        if self.playing != playing {
            self.playing = playing
            resetHideDeadline(now: now)
        }
        if let hideAt, now >= hideAt {
            visible = false
            self.hideAt = nil
        }
    }

    /// Returns true only for the second fullscreen surface tap within two seconds.
    mutating func tap(fullScreen: Bool, now: TimeInterval) -> Bool {
        if fullScreen, let exitThrough, now <= exitThrough {
            resetFullScreenGesture()
            return true
        }
        exitThrough = fullScreen ? now + 2 : nil
        visible.toggle()
        resetHideDeadline(now: now)
        return false
    }

    mutating func interact(now: TimeInterval) {
        exitThrough = nil
        resetHideDeadline(now: now)
    }

    mutating func scrub(_ editing: Bool, now: TimeInterval) {
        scrubbing = editing
        interact(now: now)
    }

    mutating func resetFullScreenGesture() { exitThrough = nil }

    private mutating func resetHideDeadline(now: TimeInterval) {
        hideAt = visible && playing && !scrubbing ? now + 3 : nil
    }
}

struct VideoPlaybackView: View {
    let player: AVPlayer
    let fullScreen: Bool
    let exitFullScreen: () -> Void
    @State private var controls = VideoControlsState()
    @State private var position = 0.0
    @State private var duration = 0.0
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    var body: some View {
        ZStack {
            VideoSurface(player: player)
            Color.clear.contentShape(Rectangle())
                .accessibilityIdentifier("Video Surface")
                .onTapGesture {
                    if controls.tap(fullScreen: fullScreen, now: now) { exitFullScreen() }
                }
            if controls.visible {
                VStack {
                    Spacer()
                    HStack(spacing: 32) {
                        seekButton(seconds: -10, symbol: "gobackward.10", label: "Back 10 Seconds")
                        Button {
                            controls.interact(now: now)
                            if controls.playing { player.pause() }
                            else {
                                if duration > 0 && position >= duration { seek(to: 0) }
                                player.play()
                            }
                            controls.update(playing: player.rate > 0, now: now)
                        } label: {
                            Image(systemName: controls.playing ? "pause.fill" : "play.fill")
                                .font(.system(size: 32)).frame(width: 64, height: 64)
                        }
                        .accessibilityLabel(controls.playing ? "Pause" : "Play")
                        seekButton(seconds: 10, symbol: "goforward.10", label: "Forward 10 Seconds")
                    }
                    .padding(8).background(.black.opacity(0.65), in: Capsule())
                    Spacer()
                    VStack(spacing: 4) {
                        Slider(value: $position, in: 0...max(duration, 1), onEditingChanged: { editing in
                            controls.scrub(editing, now: now)
                            if !editing { seek(to: position) }
                        })
                        .disabled(duration <= 0)
                        .accessibilityLabel("Playback Position")
                        HStack {
                            Text(time(position))
                            Spacer()
                            Text(time(duration))
                        }.font(.caption.monospacedDigit())
                    }
                    .padding().background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 24).padding(.bottom, 24)
                }
                .foregroundStyle(.white).tint(.white)
            }
        }
        .onChange(of: fullScreen) { _, _ in controls.resetFullScreenGesture() }
        .task {
            // One lifecycle-bound clock handles player state, position and hide deadlines.
            // Cancellation on paging/dismissal leaves no observers or delayed callbacks.
            while !Task.isCancelled {
                controls.update(playing: player.rate > 0, now: now)
                let seconds = player.currentItem?.duration.seconds ?? 0
                duration = seconds.isFinite && seconds > 0 ? seconds : 0
                if !controls.scrubbing {
                    let current = player.currentTime().seconds
                    position = current.isFinite ? max(0, min(current, max(duration, 1))) : 0
                }
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
        }
    }

    private func seekButton(seconds: Double, symbol: String, label: String) -> some View {
        Button {
            controls.interact(now: now)
            seek(to: player.currentTime().seconds + seconds)
        } label: {
            Image(systemName: symbol).font(.title).frame(width: 48, height: 48)
        }
        .disabled(duration <= 0).accessibilityLabel(label)
    }

    private func seek(to seconds: Double) {
        guard seconds.isFinite, duration > 0 else { return }
        position = max(0, min(seconds, duration))
        player.seek(to: CMTime(seconds: position, preferredTimescale: 600))
    }

    private func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let value = Int(min(seconds, Double(Int.max / 2)))
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

/// AVKit renders the existing player; SwiftUI exclusively owns controls and gestures.
private struct VideoSurface: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.showsPlaybackControls = false
        controller.player = player
        controller.view.isUserInteractionEnabled = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: ()) {
        controller.player = nil
    }
}
