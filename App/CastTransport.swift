import Foundation

/// A small transport seam for exercising the real privacy lifecycle without a TV.
@MainActor
struct CastTransport {
    let isConnected: () -> Bool
    let send: ([String: Any]) -> Bool
    let endSession: () -> Void
}
