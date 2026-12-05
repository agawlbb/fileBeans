import SwiftUI
import UniformTypeIdentifiers

enum BrowserMedia {
    static func isAudio(name: String, type: String = "") -> Bool {
        type.hasPrefix("audio/") || UTType(filenameExtension: (name as NSString).pathExtension)?.conforms(to: .audio) == true
    }
    static func isMedia(name: String, type: String = "") -> Bool {
        isAudio(name: name, type: type) || type.hasPrefix("video/") ||
            UTType(filenameExtension: (name as NSString).pathExtension)?.conforms(to: .movie) == true
    }
}

struct MusicSortMetadata: Hashable {
    var album: String?
    var disc: Int?
    var track: Int?
}

struct BrowserSortValue {
    let id: String
    let name: String
    let folder: Bool
    let size: Int64
    let modified: Date
    var music = false
    var musicMetadata: MusicSortMetadata? = nil
}
enum BrowserOrdering {
    static func isMusicFolder(_ files: [BrowserSortValue]) -> Bool {
        let files = files.filter { !$0.folder }
        return files.filter(\.music).count > files.count / 2
    }
    static func isModified(_ order: String) -> Bool { order == "modified" || order == "modifiedAscending" }
    static func selectingModified(_ order: String) -> String { order == "modified" ? "modifiedAscending" : "modified" }
    static func precedes(_ a: BrowserSortValue, _ b: BrowserSortValue, order: String) -> Bool {
        if a.folder != b.folder { return a.folder }
        if order == "music", !a.folder {
            if a.music != b.music { return a.music }
            if a.music {
                let left = a.musicMetadata, right = b.musicMetadata
                if (left?.album == nil) != (right?.album == nil) { return left?.album != nil }
                let album = (left?.album ?? "").localizedStandardCompare(right?.album ?? "")
                if album != .orderedSame { return album == .orderedAscending }
                if (left?.disc ?? 1) != (right?.disc ?? 1) { return (left?.disc ?? 1) < (right?.disc ?? 1) }
                if (left?.track ?? Int.max) != (right?.track ?? Int.max) { return (left?.track ?? Int.max) < (right?.track ?? Int.max) }
            }
        }
        if isModified(order), a.modified != b.modified {
            if a.modified == .distantPast { return false }
            if b.modified == .distantPast { return true }
            return order == "modified" ? a.modified > b.modified : a.modified < b.modified
        }
        if order == "size", a.size != b.size { return a.size > b.size }
        let comparison = a.name.localizedStandardCompare(b.name)
        return comparison == .orderedSame ? a.id < b.id : comparison == .orderedAscending
    }
}
