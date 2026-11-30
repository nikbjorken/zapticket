import Foundation

/// A user-defined launcher command: type `keyword` (optionally followed by text)
/// and ZapTicket opens `url`.
///
/// - `{query}` in the URL is replaced with whatever follows the keyword, URL-encoded.
/// - A URL starting with `/` is relative to the user's YouTrack (e.g. `/dashboard?id=…`).
public struct CustomCommand: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var keyword: String
    public var title: String
    public var url: String

    public init(id: UUID = UUID(), keyword: String, title: String = "", url: String) {
        self.id = id
        self.keyword = keyword
        self.title = title
        self.url = url
    }

    public static let queryPlaceholder = "{query}"

    public var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? keyword : t
    }

    /// True when the URL wants the text typed after the keyword.
    public var takesQuery: Bool { url.contains(Self.queryPlaceholder) }

    /// The URL to open, or nil if it isn't a usable URL.
    public func resolvedURL(base: URL?, query: String = "") -> URL? {
        var s = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if takesQuery {
            var allowed = CharacterSet.urlQueryAllowed
            allowed.remove(charactersIn: "&+=?#/")
            let encoded = query.trimmingCharacters(in: .whitespacesAndNewlines)
                .addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            s = s.replacingOccurrences(of: Self.queryPlaceholder, with: encoded)
        }
        if s.hasPrefix("/") {
            guard let base else { return nil }
            var root = base.absoluteString
            while root.hasSuffix("/") { root.removeLast() }
            s = root + s
        }
        guard let url = URL(string: s), let scheme = url.scheme, !scheme.isEmpty else { return nil }
        if ["http", "https"].contains(scheme.lowercased()) && url.host == nil { return nil }
        return url
    }

    // MARK: Validation

    /// Why a keyword can't be used, or nil if it's fine.
    public static func keywordProblem(_ keyword: String) -> String? {
        let k = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if k.isEmpty { return "Give it a keyword" }
        if k.count > 30 { return "Keep the keyword under 30 characters" }
        if k.contains(where: { $0.isWhitespace }) { return "Keywords can't contain spaces" }
        if k.contains("?") || k.contains(":") { return "Keywords can't contain ? or :" }
        if CommandParser.isIssueID(k) { return "That looks like an issue ID" }
        return nil
    }

    /// Why a URL can't be used, or nil if it's fine.
    public static func urlProblem(_ url: String, base: URL?) -> String? {
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if u.isEmpty { return "Add the URL to open" }
        let probe = CustomCommand(keyword: "x", url: u)
        if u.hasPrefix("/") && base == nil { return "Connect to YouTrack first to use a /path URL" }
        if probe.resolvedURL(base: base, query: "test") == nil {
            return "That isn't a full URL — start with https:// (or / for a YouTrack page)"
        }
        return nil
    }

    /// Compact form for display, e.g. "grafana.example.com/d/abc".
    public func displayURL(base: URL?) -> String {
        guard let u = resolvedURL(base: base, query: "") else { return url }
        let host = u.host ?? u.scheme ?? ""
        let path = u.path == "/" ? "" : u.path
        return host + path
    }
}
