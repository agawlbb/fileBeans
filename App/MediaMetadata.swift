import AVFoundation
import SwiftUI
import ImageIO

struct MediaMetadata {
    var title: String?
    var artist: String?
    var album: String?
    var disc: Int?
    var track: Int?
    var artwork: UIImage?
    var thumbnail: UIImage?
    var sortValue: MusicSortMetadata { MusicSortMetadata(album: album, disc: disc, track: track) }
}

/// A revision-scoped identity and the same authenticated ranges used by playback.
struct MediaMetadataSource {
    let key: ThumbnailKey
    let name: String
    let stream: @MainActor () async throws -> MediaStream

    static func filesystem(_ item: StoredItem, client: FilesystemClient) -> Self {
        Self(key: ThumbnailKey(connection: client.connection.id, provider: "filesystem-embedded-v1", source: item.source,
            file: item.id, revision: item.file.revision ?? "\(item.file.modified ?? ""):\(item.file.size ?? 0)"), name: item.file.name) {
            let request = try await client.streamRequest(source: item.source, path: item.file.path)
            return MediaStream(client: client, request: request, name: item.file.name, cacheLimit: 2 * 1024 * 1024,
                               readBudget: 16 * 1024 * 1024)
        }
    }

    static func drive(_ item: DriveFile, client: CompanionClient) -> Self {
        Self(key: ThumbnailKey(connection: client.connection.id, provider: "drive-embedded-v1", source: item.driveId ?? "",
            file: item.id, revision: item.version ?? "\(item.modifiedTime ?? ""):\(item.size ?? "")"), name: item.name) {
            let request = try client.authorizedRequest("drive/files/" + item.id + "/content")
            return MediaStream(client: client, request: request, name: item.name, cacheLimit: 2 * 1024 * 1024,
                               readBudget: 16 * 1024 * 1024)
        }
    }

    static func drive(_ item: DriveFile, connection: Connection) -> Self {
        Self(key: ThumbnailKey(connection: connection.id, provider: "drive-embedded-v1", source: item.driveId ?? "",
            file: item.id, revision: item.version ?? "\(item.modifiedTime ?? ""):\(item.size ?? "")"), name: item.name) {
            let client = CompanionClient(connection: connection)
            do {
                let request = try client.authorizedRequest("drive/files/" + item.id + "/content")
                return MediaStream(client: client, request: request, name: item.name, cacheLimit: 2 * 1024 * 1024,
                                   readBudget: 16 * 1024 * 1024, ownsClient: true)
            } catch { client.close(); throw error }
        }
    }
}

@MainActor
enum MediaMetadataLoader {
    static func text(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }

    static func number(text: String?, number: NSNumber? = nil, data: Data? = nil) -> Int? {
        if let value = number?.intValue, value > 0 { return value }
        if let text, let first = text.split(separator: "/").first,
           let value = Int(first.trimmingCharacters(in: .whitespacesAndNewlines)), value > 0 { return value }
        // iTunes trkn/disk: reserved UInt16, index UInt16, total UInt16 (big endian).
        if let data, data.count >= 6 {
            let bytes = Array(data.prefix(4))
            let value = Int(bytes[2]) << 8 | Int(bytes[3])
            if value > 0 { return value }
        }
        return nil
    }

    static func load(stream: MediaStream) async throws -> MediaMetadata {
        let asset = stream.asset()
        let timeout = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            asset.cancelLoading()
            stream.cancel()
        }
        defer { timeout.cancel() }
        return try await withTaskCancellationHandler {
            let common = try await asset.load(.commonMetadata)
            let formats = try await asset.load(.availableMetadataFormats)
            var items = common
            for format in formats { items += try await asset.loadMetadata(for: format) }
            var result = MediaMetadata()
            for item in items {
                try Task.checkCancellation()
                let id = item.identifier
                let key = item.commonKey
                let rawKey = (item.key as? String)?.lowercased() ?? ""
                if result.title == nil, key == .commonKeyTitle || rawKey == "title" {
                    result.title = text(try? await item.load(.stringValue))
                } else if result.artist == nil, key == .commonKeyArtist || rawKey == "artist" {
                    result.artist = text(try? await item.load(.stringValue))
                } else if result.album == nil, key == .commonKeyAlbumName || rawKey == "album" {
                    result.album = text(try? await item.load(.stringValue))
                }
                if result.track == nil, id == .id3MetadataTrackNumber || id == .iTunesMetadataTrackNumber || ["track", "tracknumber"].contains(rawKey) {
                    result.track = number(text: try? await item.load(.stringValue),
                                          number: try? await item.load(.numberValue), data: try? await item.load(.dataValue))
                }
                if result.disc == nil, id == .id3MetadataPartOfASet || id == .iTunesMetadataDiscNumber || ["disc", "discnumber"].contains(rawKey) {
                    result.disc = number(text: try? await item.load(.stringValue),
                                         number: try? await item.load(.numberValue), data: try? await item.load(.dataValue))
                }
                if result.artwork == nil, key == .commonKeyArtwork || id == .iTunesMetadataCoverArt || id == .id3MetadataAttachedPicture,
                   let data = try? await item.load(.dataValue), data.count <= 16 * 1024 * 1024 {
                    let images = await Task.detached(priority: .utility) { decodeArtwork(data) }.value
                    result.artwork = images.0; result.thumbnail = images.1
                }
            }
            try Task.checkCancellation()
            return result
        } onCancel: {
            asset.cancelLoading()
            Task { @MainActor in stream.cancel() }
        }
    }

    nonisolated static func decodeArtwork(_ data: Data) -> (UIImage?, UIImage?) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return (nil, nil) }
        func image(_ size: Int) -> UIImage? {
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: size,
                kCGImageSourceShouldCacheImmediately: true
            ] as CFDictionary) else { return nil }
            return UIImage(cgImage: image)
        }
        return (image(2048), image(360))
    }
}

/// Embedded pictures stay in memory, including those read from protected folders.
@MainActor
final class MediaMetadataCache {
    static let shared = MediaMetadataCache()
    private final class Entry {
        let value: MediaMetadata
        let created = Date()
        init(_ value: MediaMetadata) { self.value = value }
    }
    private final class Flight {
        let id = UUID()
        let task: Task<MediaMetadata, Error>
        var consumers = Set<UUID>()
        init(_ task: Task<MediaMetadata, Error>) { self.task = task }
    }
    private let cache = NSCache<NSString, Entry>()
    private let tags = NSCache<NSString, Entry>()
    private var pending: [ThumbnailKey: Flight] = [:]
    private var active = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var generation = UUID()
    private var observers: [NSObjectProtocol] = []
    private let loader: @MainActor (MediaMetadataSource) async throws -> MediaMetadata

    init(loader: (@MainActor (MediaMetadataSource) async throws -> MediaMetadata)? = nil) {
        self.loader = loader ?? { source in
            let stream = try await source.stream()
            defer { stream.clearCache() }
            return try await MediaMetadataLoader.load(stream: stream)
        }
        cache.countLimit = 2000
        cache.totalCostLimit = 64 * 1024 * 1024
        tags.countLimit = 10000
        tags.totalCostLimit = 8 * 1024 * 1024
        for name in [Notification.Name.fileBeansProtectionChanged, UIApplication.didReceiveMemoryWarningNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if name == .fileBeansProtectionChanged { self?.clear() }
                    else { self?.cache.removeAllObjects() }
                }
            })
        }
    }

    deinit { for observer in observers { NotificationCenter.default.removeObserver(observer) } }

    func cached(_ key: ThumbnailKey) -> MediaMetadata? {
        guard let entry = cache.object(forKey: key.digest as NSString), Date().timeIntervalSince(entry.created) < 86400 else { return nil }
        return entry.value
    }

    func cachedTags(_ key: ThumbnailKey) -> MediaMetadata? {
        guard let entry = tags.object(forKey: key.digest as NSString), Date().timeIntervalSince(entry.created) < 86400 else { return nil }
        return entry.value
    }

    func sortMetadata(_ key: ThumbnailKey) -> MusicSortMetadata? { cachedTags(key)?.sortValue }

    func clear() {
        generation = UUID()
        cache.removeAllObjects()
        tags.removeAllObjects()
        let flights = Array(pending.values); pending.removeAll()
        for flight in flights { flight.task.cancel() }
    }

    private func acquire() async {
        if active < 2 { active += 1; return }
        await withCheckedContinuation { waiters.append($0) }
    }
    private func releaseSlot() {
        if waiters.isEmpty { active -= 1 } else { waiters.removeFirst().resume() }
    }

    func metadata(for source: MediaMetadataSource) async throws -> MediaMetadata {
        try Task.checkCancellation()
        if let value = cached(source.key) { return value }
        let flight: Flight
        if let existing = pending[source.key] { flight = existing }
        else {
            let generation = self.generation
            flight = Flight(Task { @MainActor [self] in
                await acquire()
                defer { releaseSlot() }
                try Task.checkCancellation()
                let result = try await loader(source)
                try Task.checkCancellation()
                if self.generation == generation {
                    let cost = [result.artwork, result.thumbnail].compactMap { $0?.cgImage }.reduce(1024) { $0 + $1.bytesPerRow * $1.height }
                    cache.setObject(Entry(result), forKey: source.key.digest as NSString, cost: cost)
                    var text = result; text.artwork = nil; text.thumbnail = nil
                    let textCost = 256 + [text.title, text.artist, text.album].compactMap { $0 }.reduce(0) { $0 + $1.utf8.count }
                    tags.setObject(Entry(text), forKey: source.key.digest as NSString, cost: textCost)
                }
                return result
            })
            pending[source.key] = flight
        }
        let consumer = UUID()
        flight.consumers.insert(consumer)
        return try await withTaskCancellationHandler {
            defer { release(source.key, flight: flight.id, consumer: consumer) }
            let result = try await flight.task.value
            try Task.checkCancellation()
            return result
        } onCancel: {
            Task { @MainActor in self.release(source.key, flight: flight.id, consumer: consumer) }
        }
    }

    private func release(_ key: ThumbnailKey, flight id: UUID, consumer: UUID) {
        guard let flight = pending[key], flight.id == id else { return }
        flight.consumers.remove(consumer)
        if flight.consumers.isEmpty { pending.removeValue(forKey: key); flight.task.cancel() }
    }
}

struct EmbeddedArtworkThumbnail<Fallback: View>: View {
    let source: MediaMetadataSource?
    @ViewBuilder let fallback: () -> Fallback
    @State private var image: UIImage?
    @State private var key: ThumbnailKey?

    var body: some View {
        Group {
            if let source, let image = (key == source.key ? image : nil) ?? MediaMetadataCache.shared.cached(source.key)?.thumbnail {
                Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 6))
            } else { fallback() }
        }
        .task(id: source?.key) {
            image = nil; key = nil
            guard let source else { return }
            do {
                let metadata = try await MediaMetadataCache.shared.metadata(for: source)
                try Task.checkCancellation()
                image = metadata.thumbnail; key = source.key
            } catch { /* The existing preview or file icon remains available. */ }
        }
        .onReceive(NotificationCenter.default.publisher(for: .fileBeansProtectionChanged)) { _ in image = nil; key = nil }
    }
}
