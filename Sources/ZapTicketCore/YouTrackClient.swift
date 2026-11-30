import Foundation

public struct YouTrackConfig: Equatable, Sendable {
    public var baseURL: URL
    public var token: String

    public init(baseURL: URL, token: String) {
        self.baseURL = baseURL
        self.token = token
    }

    /// Normalises user input like "acme.youtrack.cloud/" into a base URL.
    public static func normalizeBaseURL(_ input: String) -> URL? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if !s.contains("://") { s = "https://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        // People often paste a deep link; keep only the part before known app paths.
        for marker in ["/issues", "/issue/", "/dashboard", "/agiles", "/projects", "/api"] {
            if let r = s.range(of: marker) { s = String(s[..<r.lowerBound]) }
        }
        guard let url = URL(string: s), url.host != nil else { return nil }
        return url
    }
}

public enum YouTrackError: LocalizedError, Sendable {
    case http(status: Int, message: String)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .http(401, _): return "YouTrack rejected the token (401). Check it in Settings."
        case .http(403, let m): return "Not allowed (403)\(m.isEmpty ? "" : ": \(m)")"
        case .http(404, _): return "Not found"
        case .http(let s, let m): return "YouTrack error \(s)\(m.isEmpty ? "" : ": \(m)")"
        case .invalidResponse: return "Unexpected response from YouTrack"
        }
    }
}

public final class YouTrackClient: Sendable {
    public let config: YouTrackConfig
    private let session: URLSession

    public init(config: YouTrackConfig) {
        self.config = config
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        c.httpAdditionalHeaders = [
            "Accept": "application/json",
            "Authorization": "Bearer \(config.token)",
        ]
        session = URLSession(configuration: c)
    }

    // MARK: API

    public func fetchProjects() async throws -> [ProjectRef] {
        struct DTO: Decodable { let id: String; let shortName: String?; let name: String?; let archived: Bool? }
        let dtos: [DTO] = try await get("api/admin/projects", [
            "fields": "id,shortName,name,archived",
            "$top": "-1",
        ])
        return dtos
            .filter { $0.archived != true }
            .compactMap { d in
                guard let short = d.shortName else { return nil }
                return ProjectRef(id: d.id, shortName: short, name: d.name ?? short)
            }
            .sorted { $0.shortName < $1.shortName }
    }

    static let issueFields = "id,idReadable,summary,resolved,project(shortName,name)"

    public func searchIssues(query: String, top: Int = 10) async throws -> [Issue] {
        try await get("api/issues", ["query": query, "fields": Self.issueFields, "$top": String(top)])
    }

    public func issue(id: String) async throws -> Issue {
        try await get("api/issues/\(id)", ["fields": Self.issueFields])
    }

    public func createIssue(projectID: String, summary: String, description: String) async throws -> Issue {
        struct Body: Encodable {
            struct P: Encodable { let id: String }
            let project: P; let summary: String; let description: String?
        }
        var req = request("api/issues", ["fields": Self.issueFields])
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(Body(
            project: .init(id: projectID), summary: summary,
            description: description.isEmpty ? nil : description))
        return try await send(req)
    }

    public struct Upload: Sendable {
        public let filename: String
        public let data: Data
        public let mimeType: String
        public init(filename: String, data: Data, mimeType: String) {
            self.filename = filename; self.data = data; self.mimeType = mimeType
        }
    }

    /// Attaches files to an issue (multipart upload).
    public func uploadAttachments(issueID: String, files: [Upload]) async throws {
        guard !files.isEmpty else { return }
        let boundary = "ZapTicket-\(UUID().uuidString)"
        var body = Data()
        for file in files {
            let safeName = file.filename.replacingOccurrences(of: "\"", with: "")
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"upload\"; filename=\"\(safeName)\"\r\n".utf8))
            body.append(Data("Content-Type: \(file.mimeType)\r\n\r\n".utf8))
            body.append(file.data)
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(boundary)--\r\n".utf8))

        var req = request("api/issues/\(issueID)/attachments", ["fields": "id,name"])
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        req.timeoutInterval = 60
        let _: [AttachmentDTO] = try await send(req)
    }

    // MARK: Plumbing

    private func request(_ path: String, _ query: [String: String]) -> URLRequest {
        let url = config.baseURL.appending(path: path)
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        comps.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves '+' alone, which servers read as a space.
        comps.percentEncodedQuery = comps.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return URLRequest(url: comps.url!)
    }

    private func get<T: Decodable>(_ path: String, _ query: [String: String]) async throws -> T {
        try await send(request(path, query))
    }

    private func send<T: Decodable>(_ req: URLRequest) async throws -> T {
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw YouTrackError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let e = try? JSONDecoder().decode(APIErrorBody.self, from: data)
            throw YouTrackError.http(status: http.statusCode, message: e?.error_description ?? e?.error ?? "")
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw YouTrackError.invalidResponse }
    }
}

private struct AttachmentDTO: Decodable { let id: String; let name: String? }

private struct APIErrorBody: Decodable { let error: String?; let error_description: String? }

/// Browser URLs.
public enum WebLinks {
    public static func issue(_ base: URL, id: String) -> URL {
        base.appending(path: "issue/\(id)")
    }

    /// The project's own page (overview), not its issue list.
    public static func project(_ base: URL, project: ProjectRef) -> URL {
        base.appending(path: "projects/\(project.shortName)")
    }

    public static func search(_ base: URL, query: String) -> URL {
        withQuery(base.appending(path: "issues"), ["q": query])
    }

    public static func newIssue(_ base: URL, project: ProjectRef, summary: String, description: String) -> URL {
        var q = ["project": project.shortName]
        if !summary.isEmpty { q["summary"] = summary }
        if !description.isEmpty { q["description"] = description }
        return withQuery(base.appending(path: "newIssue"), q)
    }

    static func withQuery(_ url: URL, _ query: [String: String]) -> URL {
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        comps.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        comps.percentEncodedQuery = comps.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return comps.url!
    }
}
