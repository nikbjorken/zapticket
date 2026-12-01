import Foundation

/// What the text in the launcher currently means.
public enum Command: Equatable, Sendable {
    case empty
    /// The user is still typing the first token; suggest projects.
    case completingProject(prefix: String)
    /// `ROKU-1234`
    case openIssue(id: String)
    /// `? some text`
    case globalSearch(query: String)
    /// `ROKU ` with nothing after it.
    case project(ProjectRef)
    /// `ROKU ? some text`
    case projectSearch(ProjectRef, query: String)
    /// `ROKU Title: Description` (description may be empty)
    case createIssue(ProjectRef, summary: String, description: String)
    /// First token finished but is not a known project.
    case unknownProject(token: String, rest: String)
    /// A user-defined command, with any text typed after its keyword.
    case custom(CustomCommand, query: String)
}

public enum CommandParser {
    /// `ABC-123`: letter, then letters/digits/underscores, a dash, then digits.
    public static func isIssueID(_ text: String) -> Bool {
        guard let dash = text.lastIndex(of: "-") else { return false }
        let key = text[..<dash]
        let number = text[text.index(after: dash)...]
        guard let first = key.first, first.isASCII, first.isLetter,
              key.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }),
              !number.isEmpty, number.allSatisfy({ $0.isASCII && $0.isNumber })
        else { return false }
        return true
    }

    /// - Parameter customCommands: user-defined keywords; they take priority over a project
    ///   with the same key.
    public static func parse(_ raw: String, projects: [ProjectRef], customCommands: [CustomCommand] = []) -> Command {
        // Leading whitespace is never meaningful.
        let text = String(raw.drop(while: { $0.isWhitespace }))
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .empty }

        if isIssueID(trimmed) { return .openIssue(id: trimmed.uppercased()) }

        if trimmed.hasPrefix("?") {
            return .globalSearch(query: String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces))
        }

        // The first token ends at whitespace, '?' or ':'.
        func custom(_ token: String) -> CustomCommand? {
            customCommands.first { $0.keyword.caseInsensitiveCompare(token) == .orderedSame }
        }

        guard let end = text.firstIndex(where: { $0.isWhitespace || $0 == "?" || $0 == ":" }) else {
            if let c = custom(text) { return .custom(c, query: "") }
            return .completingProject(prefix: text)
        }
        let token = String(text[..<end])
        let rest = String(text[end...])

        if let c = custom(token) {
            return .custom(c, query: rest.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        guard let project = projects.first(where: { $0.shortName.caseInsensitiveCompare(token) == .orderedSame }) else {
            return .unknownProject(token: token, rest: rest)
        }

        let body = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.isEmpty { return .project(project) }

        if body.hasPrefix("?") {
            return .projectSearch(project, query: String(body.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines))
        }

        // The title ends at the first colon or the first line break, whichever comes first;
        // everything after it (possibly many lines) is the description.
        if let split = body.firstIndex(where: { $0 == ":" || $0 == "\n" }) {
            let summary = body[..<split].trimmingCharacters(in: .whitespaces)
            let description = body[body.index(after: split)...].trimmingCharacters(in: .whitespacesAndNewlines)
            return .createIssue(project, summary: summary, description: description)
        }

        return .createIssue(project, summary: body, description: "")
    }

    /// Ranked project suggestions for a typed prefix.
    public static func matchProjects(_ typed: String, in projects: [ProjectRef], limit: Int = 8) -> [ProjectRef] {
        let q = typed.lowercased()
        guard !q.isEmpty else { return [] }

        var scored: [(score: Int, project: ProjectRef)] = []
        for p in projects {
            let short = p.shortName.lowercased()
            let name = p.name.lowercased()
            let score: Int
            if short == q { score = 0 }
            else if short.hasPrefix(q) { score = 1 }
            else if name.hasPrefix(q) { score = 2 }
            else if name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(q) }) { score = 3 }
            else if short.contains(q) { score = 4 }
            else if name.contains(q) { score = 5 }
            else { continue }
            scored.append((score, p))
        }
        scored.sort {
            if $0.score != $1.score { return $0.score < $1.score }
            if $0.project.shortName.count != $1.project.shortName.count {
                return $0.project.shortName.count < $1.project.shortName.count
            }
            return $0.project.shortName < $1.project.shortName
        }
        return scored.prefix(limit).map(\.project)
    }

    /// Ranked custom-command suggestions for a typed prefix (keyword first, then name).
    public static func matchCustomCommands(_ typed: String, in commands: [CustomCommand], limit: Int = 4) -> [CustomCommand] {
        let q = typed.lowercased()
        guard !q.isEmpty else { return [] }
        var scored: [(score: Int, command: CustomCommand)] = []
        for c in commands {
            let k = c.keyword.lowercased(), t = c.title.lowercased()
            let score: Int
            if k == q { score = 0 }
            else if k.hasPrefix(q) { score = 1 }
            else if t.hasPrefix(q) { score = 2 }
            else if t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(q) }) { score = 3 }
            else { continue }
            scored.append((score, c))
        }
        scored.sort {
            if $0.score != $1.score { return $0.score < $1.score }
            if $0.command.keyword.count != $1.command.keyword.count { return $0.command.keyword.count < $1.command.keyword.count }
            return $0.command.keyword.lowercased() < $1.command.keyword.lowercased()
        }
        return scored.prefix(limit).map(\.command)
    }

    /// Inline completion for a custom command's keyword.
    public static func ghostCompletion(typed: String, command: CustomCommand) -> String {
        guard !typed.isEmpty,
              command.keyword.lowercased().hasPrefix(typed.lowercased()),
              command.keyword.count > typed.count
        else { return "" }
        return String(command.keyword.dropFirst(typed.count))
    }

    /// "XYZ -" → "XYZ-": a "-" typed straight after a completed project key starts an issue ID
    /// (XYZ-444), not a new issue, so the spaces between them are dropped. Only applies when the
    /// "-" is the first thing after the key, and not when a custom command owns that keyword.
    public static func collapseIssueIDSpace(_ text: String, projects: [ProjectRef],
                                            customCommands: [CustomCommand] = []) -> String {
        let leading = text.prefix(while: { $0.isWhitespace })
        let rest = text.dropFirst(leading.count)
        guard let end = rest.firstIndex(where: { $0 == " " || $0 == "\t" }) else { return text }
        let token = String(rest[..<end])
        guard projects.contains(where: { $0.shortName.caseInsensitiveCompare(token) == .orderedSame }),
              !customCommands.contains(where: { $0.keyword.caseInsensitiveCompare(token) == .orderedSame })
        else { return text }
        let after = rest[end...].drop(while: { $0 == " " || $0 == "\t" })
        guard after.first == "-" else { return text }
        return String(leading) + token + String(after)
    }

    /// The remaining characters to show as inline "ghost" completion, if the
    /// project's short name starts with what was typed.
    public static func ghostCompletion(typed: String, project: ProjectRef) -> String {
        guard !typed.isEmpty,
              project.shortName.lowercased().hasPrefix(typed.lowercased()),
              project.shortName.count > typed.count
        else { return "" }
        return String(project.shortName.dropFirst(typed.count))
    }

    /// YouTrack query string for a search command.
    public static func youTrackQuery(project: ProjectRef?, text: String) -> String {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard let project else { return text }
        if text.isEmpty { return "project: \(project.shortName) sort by: updated desc" }
        return "project: \(project.shortName) \(text)"
    }
}
