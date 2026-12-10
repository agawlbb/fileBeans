import Foundation

// Only one connection attempt may own the shared connection deadline.
struct CastConnectionAttempt {
    private(set) var id: UUID?
    var deadline: Task<Void, Never>?
    mutating func begin() -> UUID { finish(); let next = UUID(); id = next; return next }
    mutating func finish() { id = nil; deadline?.cancel(); deadline = nil }
    func isCurrent(_ candidate: UUID) -> Bool { id == candidate }
}

