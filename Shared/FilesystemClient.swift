import Foundation

/// Never puts the API token in a URL. Redirects are rejected to avoid credential leakage.
final class FilesystemClient: NSObject, URLSessionTaskDelegate {
    var useForegroundSession = false
    let connection: Connection
    private let token: String?
    private let configuration: URLSessionConfiguration
    private lazy var session: URLSession = {
        let config = configuration.copy() as! URLSessionConfiguration
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 60
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()
    private lazy var mediaSession = MediaRangeTransport(configuration: configuration, connection: connection)
    init(connection: Connection, token: String? = nil, configuration: URLSessionConfiguration = .ephemeral) {
        self.connection = connection; self.token = token; self.configuration = configuration
        super.init()
        _ = session
    }
    func close() { session.invalidateAndCancel(); mediaSession.close() }
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        ServerTrust.handle(challenge, connection: connection, completion: completionHandler)
    }
    static func validateURL(_ value: String) throws -> URL {
        guard var c = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              c.scheme?.lowercased() == "https", c.host?.isEmpty == false,
              c.user == nil, c.password == nil, c.query == nil, c.fragment == nil else {
            throw APIError.invalidURL
        }
        c.path = c.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !c.path.isEmpty { c.path = "/" + c.path }
        guard let url = c.url else { throw APIError.invalidURL }
        return url
    }
    func request(_ route: String, query: [String: String] = [:], method: String = "GET") throws -> URLRequest {
        let base = try Self.validateURL(connection.filesystemURL.absoluteString)
        var c = URLComponents(url: base.appendingPathComponent("v1/fs/" + route), resolvingAgainstBaseURL: false)!
        c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // Go query decoding treats an unescaped '+' as a space.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var r = URLRequest(url: c.url!)
        r.httpMethod = method
        r.setValue("Bearer " + (try token ?? TokenStore.read(connection.filesystemTokenID)), forHTTPHeaderField: "Authorization")
        return r
    }
    func check(_ response: URLResponse, body: Data? = nil) throws {
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 403, let body,
           let message = try? JSONDecoder().decode(FilesystemServiceError.self, from: body) {
            throw NSError(domain: "fileBeans.Filesystem", code: 403,
                          userInfo: [NSLocalizedDescriptionKey: message.error])
        }
        switch code {
        case 200, 201, 204, 206: return
        case 401: throw APIError.authentication
        case 403: throw APIError.forbidden
        case 404: throw APIError.missing
        case 409, 412: throw APIError.conflict
        default: throw APIError.status(code)
        }
    }
    private struct FilesystemServiceError: Decodable { let error: String }
    func data(_ request: URLRequest) async throws -> Data {
        try Task.checkCancellation()
        let streamed = useForegroundSession ? try await ForegroundReadSession.shared.data(request, connection: connection) : nil
        let data: Data; let response: URLResponse
        if let streamed { (data, response) = streamed }
        else { (data, response) = try await ServerRoute.shared.data(request, connection: connection, session: session) }
        try check(response, body: data)
        return data
    }
    func data(_ request: URLRequest, limit: Int) async throws -> Data {
        try Task.checkCancellation()
        let (bytes, response) = try await session.bytes(for: ServerRoute.shared.prepare(request, connection: connection))
        defer { bytes.task.cancel() }
        try check(response)
        guard response.expectedContentLength <= Int64(limit) else { throw CocoaError(.fileReadTooLarge) }
        var result = Data()
        for try await byte in bytes {
            guard result.count < limit else { throw CocoaError(.fileReadTooLarge) }
            result.append(byte)
        }
        try Task.checkCancellation()
        return result
    }
    func scopes() async throws -> [Scope] {
        let d = try await data(request("sources"))
        do {
            let result = try JSONDecoder().decode(User.self, from: d)
            guard result.version == 1 else { throw APIError.incompatible }
            return result.scopes
        }
        catch { throw APIError.incompatible }
    }
    func resource(source: String, path: String) async throws -> Resource {
        try JSONDecoder().decode(Resource.self, from: await data(request("resources", query: [
            "source": source, "path": path
        ])))
    }
    func createFolder(source: String, path: String) async throws {
        _ = try await data(request("folders", query: ["source": source, "path": path], method: "POST"))
    }
    func move(source: String, from: String, to: String) async throws {
        var r = try request("move", method: "POST")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: ["source": source, "from": from, "to": to])
        _ = try await data(r)
    }
    func thumbnail(source: String, file: RemoteFile) async throws -> Data {
        var query = ["source": source, "path": file.path]
        if file.archiveRole == "archive" { query["cachedOnly"] = "true" }
        return try await data(request("thumbnail", query: query))
    }
    func streamRequest(source: String, path: String) async throws -> URLRequest {
        try request("content", query: ["source": source, "path": path])
    }

    func streamChunk(_ request: URLRequest, offset: Int64, length: Int) async throws -> MediaChunk {
        try await mediaSession.chunk(request, offset: offset, length: length)
    }
    func streamChunks(_ request: URLRequest, offset: Int64, length: Int) -> AsyncThrowingStream<MediaChunk, Error> {
        mediaSession.chunks(request, offset: offset, length: length)
    }
    func download(source: String, path: String) async throws -> URL {
        let (url, response) = try await session.download(for: ServerRoute.shared.prepare(request("content", query: ["source": source, "path": path]), connection: connection))
        do {
            try check(response)
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.moveItem(at: url, to: destination)
            return destination
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
    func upload(source: String, path: String, file: URL, replacing: Bool = false, expectedRevision: String? = nil,
                progress: @escaping (Double) -> Void = { _ in }) async throws {
        try Task.checkCancellation()
        var r = try request("content", query: ["source": source, "path": path], method: replacing ? "PUT" : "POST")
        if replacing {
            guard let expectedRevision, !expectedRevision.isEmpty else { throw APIError.conflict }
            r.setValue("\"" + expectedRevision + "\"", forHTTPHeaderField: "If-Match")
        }
        r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let delegate = UploadDelegate(progress, connection: connection)
        let (data, response) = try await session.upload(for: ServerRoute.shared.prepare(r, connection: connection), fromFile: file, delegate: delegate)
        try check(response, body: data)
    }
}

private final class UploadDelegate: NSObject, URLSessionTaskDelegate {
    let update: (Double) -> Void
    let connection: Connection
    init(_ update: @escaping (Double) -> Void, connection: Connection) { self.update = update; self.connection = connection }
    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        ServerTrust.handle(challenge, connection: connection, completion: completionHandler)
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        if totalBytesExpectedToSend > 0 { update(Double(totalBytesSent) / Double(totalBytesExpectedToSend)) }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
