import SwiftUI

struct CastSessionAccess: View {
    @ObservedObject private var casting = CastCoordinator.shared
    @State private var showing = false
    var body: some View {
        Group {
            if casting.visible {
                Button("Casting", systemImage:"tv") { casting.pauseLocalPlayback(); showing = true }
                    .labelStyle(.iconOnly).padding().background(.regularMaterial,in:Capsule()).padding()
            }
        }.sheet(isPresented:$showing) { CastPanel() }
    }
}

struct CastPanel: View {
    @ObservedObject private var casting = CastCoordinator.shared
    @Environment(\.dismiss) private var dismiss
    @State private var seeking = false
    @State private var position = 0.0
    @State private var volume = 1.0
    @State private var adjustingVolume = false
    @State private var dragStart: CastFraming?
    @State private var zoomStart: CGFloat?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:20) {
                    if !casting.status.isEmpty { Text(casting.status) }
                    if casting.busy { ProgressView() }
                    if let error = casting.error { Text(error).foregroundStyle(.red) }
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--folder-viewer-cast-test") {
                        Text(casting.discoveryProbe).accessibilityIdentifier("Cast Discovery Probe")
                    }
                    #endif
                    if !casting.connected && !casting.needsClearRetry {
                        if casting.hasOpenSelection && casting.configured {
                            ForEach(casting.devices, id:\.uniqueID) { device in
                                Button(device.friendlyName ?? "Chromecast") { casting.connect(device) }
                            }
                            if casting.devices.isEmpty {
                                Text("No devices found").foregroundStyle(.secondary)
                            }
                        } else if casting.hasOpenSelection { Text("Casting is not configured.") }
                    } else {
                        if !casting.currentName.isEmpty { Text(casting.currentName).lineLimit(2) }
                        if let preview = casting.preview {
                            Image(uiImage:preview).resizable().scaledToFit().frame(maxHeight:260)
                                .background(.black)
                                .contentShape(Rectangle())
                                .gesture(DragGesture().onChanged { value in
                                    guard casting.aspect != .fit, let image = casting.photo else { return }
                                    if dragStart == nil { dragStart = casting.framing; casting.stopSlideshow() }
                                    let start = dragStart ?? casting.framing
                                    let rect = start.rect(in:image.size,aspect:casting.aspect)
                                    var moved = start
                                    moved.x -= value.translation.width / 300 * rect.width / image.size.width
                                    moved.y -= value.translation.height / 200 * rect.height / image.size.height
                                    let clamped = moved.rect(in:image.size,aspect:casting.aspect)
                                    moved.x = clamped.midX / image.size.width; moved.y = clamped.midY / image.size.height
                                    casting.framing = moved; casting.updatePreview()
                                }.onEnded { _ in dragStart = nil; casting.applyCrop() })
                                .simultaneousGesture(MagnificationGesture().onChanged { scale in
                                    guard let image = casting.photo else { return }
                                    if zoomStart == nil { zoomStart = casting.framing.zoom; casting.stopSlideshow() }
                                    let minimum = CastFraming.minimumZoom(in: image.size, aspect: casting.aspect)
                                    casting.framing.zoom = min(8,max(minimum,(zoomStart ?? 1)*scale)); casting.updatePreview()
                                }.onEnded { _ in zoomStart = nil; casting.applyCrop() })
                                .accessibilityLabel("TV Crop Preview").disabled(casting.busy)
                            Picker("TV Crop",selection:$casting.aspect) {
                                ForEach(CastAspect.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                            }.pickerStyle(.segmented).disabled(casting.busy).onChange(of:casting.aspect) { _, _ in casting.changeAspect() }
                            Button("Reset",systemImage:"arrow.counterclockwise") { casting.framing = CastFraming(); casting.applyCrop() }
                            HStack(spacing:30) {
                                Button("Previous",systemImage:"backward.end.fill") { casting.nextPhoto(-1) }
                                Button(casting.slideshow ? "Pause Slideshow" : "Slideshow",systemImage:casting.slideshow ? "pause.fill" : "play.fill") { casting.toggleSlideshow() }
                                Button("Next",systemImage:"forward.end.fill") { casting.nextPhoto(1) }
                            }.labelStyle(.iconOnly).disabled(casting.busy)
                        } else if casting.duration > 0 {
                            Slider(value:$position,in:0...max(1,casting.duration)) { editing in
                                seeking = editing
                                if !editing { casting.command("seek",value:position) }
                            }.accessibilityLabel("Playback Position")
                            HStack { Text(time(position)); Spacer(); Text(time(casting.duration)) }.monospacedDigit()
                            Button(casting.playing ? "Pause" : "Play",systemImage:casting.playing ? "pause.fill" : "play.fill") { casting.command(casting.playing ? "pause" : "play") }
                            HStack {
                                Image(systemName: "speaker.fill").accessibilityHidden(true)
                                Slider(value:$volume,in:0...1) { editing in
                                    adjustingVolume = editing
                                    if !editing { casting.command("volume",value:volume) }
                                }
                                .accessibilityLabel("Receiver Volume")
                                Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
                            }
                        }
                        if casting.hasOpenSelection {
                            Button("Cast Current File",systemImage:"tv") { casting.castCurrent() }
                                .disabled(!casting.canCastCurrent)
                        }
                        if casting.connected || casting.visible {
                            Button("Stop Casting",role:.destructive) { casting.stop() }
                        }
                    }
                    if casting.needsClearRetry { Button("Retry") { casting.retryClear() }.disabled(casting.busy) }
                }.padding()
            }
            .navigationTitle("Casting")
            .toolbar {
                ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear { casting.openPicker(); position = casting.position; volume = casting.volume }
            .onDisappear { casting.closePicker() }
            .onChange(of:casting.position) { _, value in if !seeking { position = value } }
            .onChange(of:casting.volume) { _, value in if !adjustingVolume { volume = value } }
        }
    }
    private func time(_ value:Double) -> String {
        guard value.isFinite, value >= 0, value < Double(Int.max / 2) else { return "0:00" }
        return String(format:"%d:%02d",Int(value)/60,Int(value)%60)
    }
}
