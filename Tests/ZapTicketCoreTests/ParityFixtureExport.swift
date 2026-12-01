import Testing
import Foundation
@testable import ZapTicketCore

/// Writes what the real parser does on a fixed corpus to site/tests/parser-fixtures.json,
/// so the landing page's JavaScript port can be checked against the app.
/// Run: ZT_EXPORT_FIXTURES=1 swift test --filter exportParityFixtures
@Test func exportParityFixtures() throws {
    guard ProcessInfo.processInfo.environment["ZT_EXPORT_FIXTURES"] != nil else { return }

    let projects = [
        ProjectRef(id: "0-1", shortName: "API", name: "Public API"),
        ProjectRef(id: "0-2", shortName: "WEB", name: "Web App"),
        ProjectRef(id: "0-3", shortName: "IOS", name: "iOS App"),
        ProjectRef(id: "0-4", shortName: "AND", name: "Android App"),
        ProjectRef(id: "0-5", shortName: "PAY", name: "Payments"),
        ProjectRef(id: "0-6", shortName: "AUTH", name: "Identity & Access"),
        ProjectRef(id: "0-7", shortName: "DATA", name: "Data Platform"),
        ProjectRef(id: "0-8", shortName: "INFRA", name: "Infrastructure"),
        ProjectRef(id: "0-9", shortName: "DS", name: "Design System"),
        ProjectRef(id: "0-10", shortName: "DOCS", name: "Developer Docs"),
        ProjectRef(id: "0-11", shortName: "SUP", name: "Customer Support"),
        ProjectRef(id: "0-12", shortName: "GROW", name: "Growth Experiments"),
        // The originals from CommandParserTests, so those cases are covered too.
        ProjectRef(id: "1-1", shortName: "ROKU", name: "Roku App"),
        ProjectRef(id: "1-2", shortName: "APPLE", name: "Apple TV"),
    ]

    let inputs = [
        "", "   ", "a", "ap", "AP", "api", "API", "we", "We", "W", "i", "io", "an", "d", "da", "de", "s", "pa",
        "infra", "ex", "access", "plat", "x", "zz", "r", "R", "roku",
        "API-1", "api-42", " web-1042 ", "PAY-318", "ROKU-1234", "ROKU-", "A1-2", "1A-2", "API-12a", "-12",
        "?", "? ", "? rate limit", "?rate limit", "?  spaces  ", "? a+b c",
        "API ", "api ", "API  ", "API\n", "API ?", "API ? 429", "api?429", "API?  timeout  ",
        "API Rate limiter returns 500: should be 429", "API Crash: a: b",
        "PAY Refund rounding off by one cent\nSeen in EUR and SEK: twice",
        "API -", "API -2287", "api  -12", "PAY Fix - bug", "WEB -flag: x", "XYZ -1", "  WEB -9",
        "PAY Refund rounding:\n\nSteps\n1. Refund 10.005\n2. Boom\n",
        "WEB Fix footer", "WEB :leading colon", "WEB Title:", "WEB Title:   ",
        "XYZ foo", "XYZ", "XYZ ", "xyz? q", "ap foo", "DOCS? sdk", "SUP Customer can't log in: since 09:00",
        "ROKU Crash on start: Happens on 4K models", "roku ? player",
    ]

    func encode(_ c: Command) -> [String: Any] {
        switch c {
        case .empty: return ["type": "empty"]
        case .completingProject(let p): return ["type": "completingProject", "prefix": p]
        case .openIssue(let id): return ["type": "openIssue", "id": id]
        case .globalSearch(let q): return ["type": "globalSearch", "query": q]
        case .project(let p): return ["type": "project", "project": p.shortName]
        case .projectSearch(let p, let q): return ["type": "projectSearch", "project": p.shortName, "query": q]
        case .createIssue(let p, let s, let d):
            return ["type": "createIssue", "project": p.shortName, "summary": s, "description": d]
        case .unknownProject(let t, let r): return ["type": "unknownProject", "token": t, "rest": r]
        case .custom(let c, let q): return ["type": "custom", "keyword": c.keyword, "query": q]
        }
    }

    var cases: [[String: Any]] = []
    for input in inputs {
        let token = String(input.drop(while: \.isWhitespace).prefix(while: { !$0.isWhitespace && $0 != "?" && $0 != ":" }))
        let matches = CommandParser.matchProjects(token, in: projects)
        cases.append([
            "input": input,
            "command": encode(CommandParser.parse(input, projects: projects)),
            "isIssueID": CommandParser.isIssueID(input.trimmingCharacters(in: .whitespacesAndNewlines)),
            "matchToken": token,
            "matches": matches.map(\.shortName),
            "ghost": matches.first.map { CommandParser.ghostCompletion(typed: token, project: $0) } ?? "",
            "collapsed": CommandParser.collapseIssueIDSpace(input, projects: projects),
        ])
    }
    let queries: [[String: Any]] = [("API", "429"), (nil, "rate limit"), ("PAY", ""), ("WEB", "  safari  ")].map { p, t in
        ["project": p as Any, "text": t,
         "query": CommandParser.youTrackQuery(project: p.flatMap { s in projects.first { $0.shortName == s } }, text: t)]
    }

    let json: [String: Any] = [
        "generatedBy": "Tests/ZapTicketCoreTests/ParityFixtureExport.swift",
        "projects": projects.map { ["id": $0.id, "shortName": $0.shortName, "name": $0.name] },
        "cases": cases,
        "queries": queries,
    ]
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let out = root.appending(path: "site/tests/parser-fixtures.json")
    let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    try data.write(to: out)
}
