import Foundation

/// Visible-browser opt-in for the app and share extension. File Provider and
/// inactive browsers continue using ordinary HTTP.
/// Sessions are shared across folder views, keyed by endpoint and credential.
actor ForegroundReadSession {
    static let shared = ForegroundReadSession()
    private var active = false
    private var sessions: [String: ReadSocket] = [:]
    private var owners: [String: UUID] = [:]
    private static let routes = Set(["sources", "resources"])

    func setActive(_ value: Bool) async {
        active = value
        if !value { await networkChanged() }
    }

    func networkChanged() async {
        let previous = Array(sessions.values)
        sessions.removeAll(); owners.removeAll()
        for socket in previous { await socket.close(error: URLError(.networkConnectionLost)) }
    }

    func remove(_ connection: UUID) async {
        let keys = owners.filter { $0.value == connection }.map(\.key)
        for key in keys {
            let socket = sessions.removeValue(forKey: key)
            owners.removeValue(forKey: key)
            await socket?.close()
        }
    }

    func data(_ request: URLRequest, connection: Connection) async throws -> (Data, URLResponse)? {
        guard active, request.httpMethod == "GET", let url = request.url else { return nil }
        let base = connection.filesystemURL
        let prefix = base.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let root = (prefix.isEmpty ? "" : "/" + prefix) + "/v1/"
        guard url.path.hasPrefix(root) else { return nil }
        let route = String(url.path.dropFirst(root.count))
        guard ["capabilities", "protection", "vaults", "jobs"].contains(route)
                || (route.hasPrefix("fs/") && Self.routes.contains(String(route.dropFirst(3)))) else { return nil }
        let routed: URLRequest
        do { routed = try await ServerRoute.shared.prepare(request, connection: connection) }
        catch {
            try Task.checkCancellation()
            guard ServerRoute.connectionFailed(error) else { throw error }
            return nil
        }
        try Task.checkCancellation()
        guard active, let routedURL = routed.url else { return nil }
        var endpoint = URLComponents(url: routedURL, resolvingAgainstBaseURL: false)!
        let suffix = "/v1/" + route
        endpoint.path = String(routedURL.path.dropLast(suffix.count)) + "/v1/fs/session"
        endpoint.query = nil; endpoint.scheme = "wss"
        let key = connection.id.uuidString + "|" + endpoint.url!.absoluteString
            + "|" + (connection.localFingerprint ?? "")
            + "|" + (request.value(forHTTPHeaderField: "Authorization") ?? "")
        // Discard sockets using replaced credentials or changed server settings.
        for old in Array(sessions.keys) where owners[old] == connection.id && old != key {
            let previous = sessions.removeValue(forKey: old)
            owners.removeValue(forKey: old)
            await previous?.close()
        }
        guard active else { return nil }
        let socket: ReadSocket
        if let existing = sessions[key] { socket = existing }
        else {
            var handshake = routed; handshake.url = endpoint.url
            socket = ReadSocket(request: handshake, connection: connection)
            sessions[key] = socket; owners[key] = connection.id
        }
        do {
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            var parameters: [String: String] = [:]
            for item in query { parameters[item.name] = item.value ?? "" }
            let result = try await socket.read(path: "/v1/" + route, query: parameters)
            try Task.checkCancellation()
            if result.1 == 413 { return nil }
            return (result.0, HTTPURLResponse(url: url, statusCode: result.1, httpVersion: "HTTP/1.1", headerFields: nil)!)
        } catch {
            try Task.checkCancellation()
            if ServerRoute.connectionFailed(error) {
                await ServerRoute.shared.invalidate(connection)
            }
            // A dropped connection or an older server must not prevent browsing.
            return nil
        }
    }
}

private final class ReadSocketDelegate: NSObject, URLSessionTaskDelegate {
    let connection: Connection
    init(connection: Connection) { self.connection = connection }
    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        ServerTrust.handle(challenge, connection: connection, completion: completionHandler)
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

protocol ReadSessionTransport: AnyObject, Sendable {
    func resume()
    func cancel(with closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?)
    func send(_ message: URLSessionWebSocketTask.Message) async throws
    func receive() async throws -> URLSessionWebSocketTask.Message
}
extension URLSessionWebSocketTask: ReadSessionTransport {}

actor ReadSocket {
    private let request: URLRequest
    private let delegate: ReadSocketDelegate
    private var session: URLSession?
    private var socket: (any ReadSessionTransport)?
    private let injectedTransport: (any ReadSessionTransport)?
    private var receiver: Task<Void, Never>?
    private var reconnect: Task<Void, Never>?
    private var retryAfter = Date.distantPast
    private var pending: [String: CheckedContinuation<(Data, Int), Error>] = [:]
    private var deadlines: [String: Task<Void, Never>] = [:]

    init(request: URLRequest, connection: Connection, transport: (any ReadSessionTransport)? = nil) {
        self.request = request; delegate = ReadSocketDelegate(connection: connection)
        injectedTransport = transport
    }
    private func connect() throws -> any ReadSessionTransport {
        if let socket { return socket }
        guard Date() >= retryAfter else { throw URLError(.cannotConnectToHost) }
        let socket: any ReadSessionTransport
        if let injectedTransport { socket = injectedTransport }
        else {
            let config = URLSessionConfiguration.ephemeral
            config.httpCookieStorage = nil; config.urlCache = nil
            config.timeoutIntervalForRequest = 10
            let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
            let task = session.webSocketTask(with: request)
            task.maximumMessageSize = 33 << 20
            self.session = session; socket = task
        }
        self.socket = socket
        socket.resume()
        receiver = Task { [weak self] in
            do {
                while !Task.isCancelled {
                    let message = try await socket.receive()
                    await self?.receive(message)
                }
            } catch { await self?.failed(socket, error: error) }
        }
        return socket
    }
    func read(path: String, query: [String: String]) async throws -> (Data, Int) {
        try Task.checkCancellation()
        let socket = try connect()
        let id = UUID().uuidString
        let payload = try JSONSerialization.data(withJSONObject: ["id": id, "path": path, "query": query])
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending[id] = continuation
                deadlines[id] = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                    await self?.finish(id, result: .failure(URLError(.timedOut)))
                }
                Task {
                    do { try await socket.send(.data(payload)) }
                    catch { self.failed(socket, error: error) }
                }
            }
        } onCancel: { Task { await self.finish(id, result: .failure(CancellationError())) } }
    }
    private func receive(_ message: URLSessionWebSocketTask.Message) {
        let data: Data
        switch message {
        case .data(let value): data = value
        case .string(let value): data = Data(value.utf8)
        @unknown default: return
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = object["id"] as? String, let status = object["status"] as? Int,
              let body = object["body"],
              let encoded = try? JSONSerialization.data(withJSONObject: body, options: [.fragmentsAllowed]) else {
            if let socket { failed(socket, error: URLError(.badServerResponse)) }; return
        }
        finish(id, result: .success((encoded, status)))
    }
    private func finish(_ id: String, result: Result<(Data, Int), Error>) {
        deadlines.removeValue(forKey: id)?.cancel()
        pending.removeValue(forKey: id)?.resume(with: result)
    }
    private func failed(_ task: any ReadSessionTransport, error: Error) {
        guard socket === task else { return }
        let status = ((task as? URLSessionWebSocketTask)?.response as? HTTPURLResponse)?.statusCode
        close(error: error)
        // Old servers and rejected credentials use HTTP until the next activation
        // or credential change. Network drops reconnect while foregrounded.
        if let status, [401, 403, 404, 405, 426, 501].contains(status) {
            retryAfter = .distantFuture
            return
        }
        retryAfter = Date().addingTimeInterval(30)
        reconnect = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            await self?.reconnectIfNeeded()
        }
    }
    private func reconnectIfNeeded() {
        reconnect = nil
        _ = try? connect()
    }
    func close(error: Error = URLError(.cancelled)) {
        reconnect?.cancel(); reconnect = nil
        receiver?.cancel(); receiver = nil
        socket?.cancel(with: .goingAway, reason: nil); socket = nil
        session?.invalidateAndCancel(); session = nil
        for id in Array(pending.keys) { finish(id, result: .failure(error)) }
    }
}
