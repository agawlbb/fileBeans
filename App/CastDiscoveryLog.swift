import Foundation
import GoogleCast

/// Temporary discovery-only diagnostics; never written to disk or uploaded.
final class CastDiscoveryLog: NSObject, GCKLoggerDelegate, @unchecked Sendable {
    private let buffer = CastDiscoveryLogBuffer()

    func begin(reset: Bool) { buffer.begin(reset: reset) }
    func end(clear: Bool = false) { buffer.end(clear: clear) }
    func event(_ message: String) { buffer.append(message) }
    func report() -> String { buffer.report() }

    func logMessage(_ message: String, at level: GCKLoggerLevel,
                    fromFunction function: String, location: String) {
        let name = function.lowercased()
        guard ["discover", "scanner", "bonjour", "mdns", "networkmonitor", "deviceprovider"]
            .contains(where: { name.contains($0) }) else { return }
        buffer.append("\(function.prefix(160)): \(message.prefix(1536))")
    }
}

/// SDK logging may arrive on a background thread.
final class CastDiscoveryLogBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var enabled = false
    private var entries: [String] = []
    static let lineLimit = 128
    static let characterLimit = 512

    func begin(reset: Bool) {
        lock.lock(); defer { lock.unlock() }
        if reset { entries.removeAll(keepingCapacity: true) }
        enabled = true
    }
    func end(clear: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        enabled = false
        if clear { entries.removeAll(keepingCapacity: false) }
    }
    func append(_ value: String) {
        lock.lock(); defer { lock.unlock() }
        guard enabled else { return }
        var safe = String(value.prefix(2048))
        for pattern in [
            #"(?i)https?://[^\s<>"']+"#,
            #"(?i)Bearer\s+[^\s,;]+"#,
            #"\b(?:[0-9]{1,3}\.){3}[0-9]{1,3}\b"#,
            #"(?i)(?<![\w:])(?:[0-9a-f]{0,4}:){2,}[0-9a-f:]*(?:%[0-9a-z]+)?(?![\w:])"#
        ] {
            safe = safe.replacingOccurrences(of: pattern, with: "[redacted]", options: .regularExpression)
        }
        entries.append(String(safe.prefix(Self.characterLimit)))
        if entries.count > Self.lineLimit { entries.removeFirst(entries.count - Self.lineLimit) }
    }
    func report() -> String {
        lock.lock(); defer { lock.unlock() }
        return entries.joined(separator: "\n")
    }
}
