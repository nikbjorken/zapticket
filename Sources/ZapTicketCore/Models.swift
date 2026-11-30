import Foundation

/// A YouTrack project, as cached by the app.
public struct ProjectRef: Codable, Hashable, Identifiable, Sendable {
    /// Internal YouTrack id (e.g. "0-12"), needed when creating issues.
    public let id: String
    /// Short name / key (e.g. "ROKU").
    public let shortName: String
    public let name: String

    public init(id: String, shortName: String, name: String) {
        self.id = id
        self.shortName = shortName
        self.name = name
    }
}

/// A YouTrack issue as returned by search.
public struct Issue: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let idReadable: String
    public let summary: String?
    public let resolved: Int64?
    public let project: ProjectInfo?

    public struct ProjectInfo: Codable, Hashable, Sendable {
        public let shortName: String?
        public let name: String?
    }

    public var isResolved: Bool { resolved != nil }

    public init(id: String, idReadable: String, summary: String?, resolved: Int64? = nil, project: ProjectInfo? = nil) {
        self.id = id
        self.idReadable = idReadable
        self.summary = summary
        self.resolved = resolved
        self.project = project
    }
}
