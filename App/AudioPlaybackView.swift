import SwiftUI
import AVFoundation

struct AudioPlaybackView: View {
    @ObservedObject var movie: Movie
    @State private var position = 0.0
    @State private var duration = 0.0
    @State private var playing = false
    @State private var seeking = false
    private let clock = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            GeometryReader { geometry in
                ZStack {
                    Color.black
                    if let artwork = movie.metadata.artwork {
                        Image(uiImage: artwork).resizable().scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                            .accessibilityHidden(true)
                    }
                    LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                }
            }.ignoresSafeArea(.container)
            VStack(alignment: .leading, spacing: 10) {
                Spacer(minLength: 70)
                Text(movie.metadata.title ?? movie.name).font(.title.bold()).lineLimit(2)
                if let artist = movie.metadata.artist { Text(artist).font(.title3).lineLimit(1) }
                if let album = movie.metadata.album { Text(album).font(.subheadline).lineLimit(1) }
                Slider(value: $position, in: 0...max(duration, 1), onEditingChanged: { editing in
                    seeking = editing
                    if !editing { movie.player.seek(to: CMTime(seconds: position, preferredTimescale: 600)) }
                })
                .disabled(duration <= 0)
                .accessibilityLabel("Playback Position")
                HStack {
                    Text(time(position))
                    Spacer()
                    Text(time(duration))
                }.font(.caption.monospacedDigit())
                HStack {
                    Spacer()
                    Button {
                        if movie.player.rate > 0 { movie.player.pause(); playing = false }
                        else {
                            if duration > 0, position >= duration - 0.1 { movie.player.seek(to: .zero) }
                            movie.player.play(); playing = true
                        }
                    } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 32)).frame(width: 64, height: 64)
                    }
                    .accessibilityLabel(playing ? "Pause" : "Play")
                    Spacer()
                }
            }
            .foregroundStyle(.white).tint(.white)
            .padding(.horizontal, 28).padding(.bottom, 36)
        }
        .onReceive(clock) { _ in
            let seconds = movie.player.currentItem?.duration.seconds ?? 0
            duration = seconds.isFinite && seconds > 0 ? seconds : 0
            if !seeking {
                let current = movie.player.currentTime().seconds
                position = current.isFinite ? max(0, min(current, max(duration, 1))) : 0
            }
            playing = movie.player.rate > 0
        }
    }

    private func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let value = Int(min(seconds, Double(Int.max / 2)))
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
