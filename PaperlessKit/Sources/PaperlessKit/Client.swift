import Foundation

public struct PaperlessClient: Sendable {
    public let baseURL: URL
    private let token: String
    private let session: URLSession

    public init(baseURL: URL, token: String, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.token = token
        self.session = session
    }

    public static func normalizedURL(_ string: String) throws -> URL {
        var s = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "https://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        guard let url = URL(string: s), url.host != nil else { throw PaperlessError.invalidURL }
        return url
    }

    func request(_ path: String, query: [URLQueryItem] = [], method: String = "GET") throws -> URLRequest {
        var comps = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { comps?.queryItems = query }
        guard let url = comps?.url else { throw PaperlessError.invalidURL }
        return makeRequest(url, method: method)
    }

    func makeRequest(_ url: URL, method: String = "GET") -> URLRequest {
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        return r
    }

    static func check(_ response: URLResponse, permission: PaperlessPermission? = nil, body: Data? = nil) throws {
        guard let http = response as? HTTPURLResponse else { throw PaperlessError.network("no HTTP response") }
        switch http.statusCode {
        case 200..<300: return
        case 401: throw PaperlessError.unauthorized
        case 403: throw PaperlessError.forbidden(missing: permission)
        case 400: throw PaperlessError.rejected(readableDetail(body))
        case 404: throw PaperlessError.notFound
        default: throw PaperlessError.server(status: http.statusCode)
        }
    }

    /// Turns Paperless' error body (JSON like {"document":["..."]} or plain text) into one sentence.
    static func readableDetail(_ body: Data?) -> String {
        guard let body, !body.isEmpty else { return "no details given." }
        func flatten(_ any: Any) -> [String] {
            if let s = any as? String { return [s] }
            if let a = any as? [Any] { return a.flatMap(flatten) }
            if let d = any as? [String: Any] { return d.values.flatMap(flatten) }
            return []
        }
        if let json = try? JSONSerialization.jsonObject(with: body) {
            let text = flatten(json).joined(separator: " ")
            if !text.isEmpty { return text }
        }
        return String(String(decoding: body.prefix(300), as: UTF8.self))
    }

    func data(_ req: URLRequest, permission: PaperlessPermission? = nil) async throws -> Data {
        do {
            let (data, resp) = try await session.data(for: req)
            try Self.check(resp, permission: permission, body: data)
            return data
        } catch let e as PaperlessError {
            throw e
        } catch {
            throw PaperlessError.network(error.localizedDescription)
        }
    }

    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw PaperlessError.decoding(String(describing: error)) }
    }

    /// Follows `next` links until exhausted.
    func allPages<T: Decodable & Sendable>(_ path: String, query: [URLQueryItem], permission: PaperlessPermission) async throws -> [T] {
        var results: [T] = []
        var req = try request(path, query: query + [URLQueryItem(name: "page_size", value: "100")])
        while true {
            let page = try decode(Page<T>.self, from: try await data(req, permission: permission))
            results += page.results
            guard let next = page.next, let url = URL(string: next) else { break }
            // Reverse proxies can make `next` point at an internal host; keep our own base.
            var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            comps?.scheme = baseURL.scheme; comps?.host = baseURL.host; comps?.port = baseURL.port
            req = makeRequest(comps?.url ?? url)
        }
        return results
    }

    // MARK: Listings

    public func correspondents() async throws -> [NamedObject] {
        try await allPages("api/correspondents/", query: [], permission: .viewCorrespondent)
    }
    public func tags() async throws -> [NamedObject] {
        try await allPages("api/tags/", query: [], permission: .viewTag)
    }
    public func documentTypes() async throws -> [NamedObject] {
        try await allPages("api/document_types/", query: [], permission: .viewDocumentType)
    }

    public func documents(filter: [URLQueryItem] = []) async throws -> [PaperlessDocument] {
        let fields = URLQueryItem(name: "fields", value: "id,title,created,modified,original_file_name,correspondent,document_type,tags")
        return try await allPages("api/documents/", query: filter + [fields], permission: .viewDocument)
    }

    public func metadata(documentID: Int) async throws -> DocumentMetadata {
        let d = try await data(try request("api/documents/\(documentID)/metadata/"), permission: .viewDocument)
        return try decode(DocumentMetadata.self, from: d)
    }

    /// Downloads the original file into a temporary file and returns its URL.
    public func downloadOriginal(documentID: Int) async throws -> URL {
        let req = try request("api/documents/\(documentID)/download/", query: [URLQueryItem(name: "original", value: "true")])
        do {
            let (tmp, resp) = try await session.download(for: req)
            try Self.check(resp, permission: .viewDocument)
            return tmp
        } catch let e as PaperlessError { throw e }
        catch { throw PaperlessError.network(error.localizedDescription) }
    }

    // MARK: Upload

    public func upload(fileURL: URL, filename: String) async throws {
        let boundary = "paperless-finder-\(UUID().uuidString)"
        var req = try request("api/documents/post_document/", method: "POST")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"document\"; filename=\"\(filename.replacingOccurrences(of: "\"", with: "_"))\"\r\nContent-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
        body.append(try Data(contentsOf: fileURL))
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        req.httpBody = body
        _ = try await data(req, permission: .addDocument)
    }

    // MARK: Capabilities

    /// Reads the permissions of the token's user. Falls back to probing endpoints.
    public func probeCapabilities() async throws -> Capabilities {
        // Validates URL + token (401 here means bad token).
        let d = try await data(try request("api/ui_settings/"))
        let settings = try decode(UISettings.self, from: d)
        if settings.user?.isSuperuser == true { return .all }
        guard let perms = settings.permissions else { return try await probeByEndpoints() }
        let caps = Capabilities.fromUISettings(perms)
        // Unknown permission format (other Paperless version)? Don't wrongly claim everything is missing.
        return caps.granted.isEmpty ? try await probeByEndpoints() : caps
    }

    func probeByEndpoints() async throws -> Capabilities {
        var granted = Set<PaperlessPermission>()
        let probes: [(String, PaperlessPermission)] = [
            ("api/documents/", .viewDocument), ("api/tags/", .viewTag),
            ("api/correspondents/", .viewCorrespondent), ("api/document_types/", .viewDocumentType),
        ]
        for (path, perm) in probes {
            do {
                _ = try await data(try request(path, query: [URLQueryItem(name: "page_size", value: "1")]))
                granted.insert(perm)
            } catch PaperlessError.forbidden { }
        }
        // Upload can't be tested without creating a document; ask the server what it would allow (OPTIONS has no side effects).
        do {
            _ = try await data(try request("api/documents/post_document/", method: "OPTIONS"))
            granted.insert(.addDocument)
        } catch PaperlessError.forbidden { }
        catch PaperlessError.unauthorized { throw PaperlessError.unauthorized }
        catch { granted.insert(.addDocument) }   // unclear (e.g. 405): assume yes, a real failure is explained on upload
        return Capabilities(granted: granted)
    }
}

extension Capabilities {
    /// ui_settings lists permissions as e.g. "view_document" or "Document.view_document" depending on version.
    static func fromUISettings(_ perms: [String]) -> Capabilities {
        let names = Set(perms.map { $0.split(separator: ".").last.map(String.init) ?? $0 })
        var granted = Set<PaperlessPermission>()
        for p in PaperlessPermission.allCases where names.contains(p.rawValue) { granted.insert(p) }
        return Capabilities(granted: granted)
    }
}
