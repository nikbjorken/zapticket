import Testing
import Foundation
@testable import ZapTicketCore

private let base = URL(string: "https://acme.youtrack.cloud")!
private let dash = CustomCommand(keyword: "dash", title: "Team dashboard", url: "https://grafana.example.com/d/abc")
private let wiki = CustomCommand(keyword: "wiki", title: "Wiki search", url: "https://wiki.example.com/search?q={query}")
private let board = CustomCommand(keyword: "board", title: "Sprint board", url: "/agiles/123-4")
private let commands = [dash, wiki, board]
private let projects = [ProjectRef(id: "0-1", shortName: "ROKU", name: "Roku App"),
                        ProjectRef(id: "0-2", shortName: "DASHX", name: "Dashboards")]

@Test func customKeywordParsing() {
    #expect(CommandParser.parse("dash", projects: projects, customCommands: commands) == .custom(dash, query: ""))
    #expect(CommandParser.parse("DASH", projects: projects, customCommands: commands) == .custom(dash, query: ""))
    #expect(CommandParser.parse("wiki onboarding guide", projects: projects, customCommands: commands)
            == .custom(wiki, query: "onboarding guide"))
    #expect(CommandParser.parse("wiki   ", projects: projects, customCommands: commands) == .custom(wiki, query: ""))
    // Partial keyword still completes like a project.
    #expect(CommandParser.parse("da", projects: projects, customCommands: commands) == .completingProject(prefix: "da"))
    // Issue IDs and search keep working.
    #expect(CommandParser.parse("ROKU-12", projects: projects, customCommands: commands) == .openIssue(id: "ROKU-12"))
    #expect(CommandParser.parse("? dash", projects: projects, customCommands: commands) == .globalSearch(query: "dash"))
    // Without custom commands nothing changes.
    #expect(CommandParser.parse("dash", projects: projects) == .completingProject(prefix: "dash"))
}

@Test func customCommandWinsOverSameNamedProject() {
    let roku = CustomCommand(keyword: "roku", url: "https://roku.example.com")
    #expect(CommandParser.parse("ROKU Crash: x", projects: projects, customCommands: [roku]) == .custom(roku, query: "Crash: x"))
}

@Test func customMatching() {
    #expect(CommandParser.matchCustomCommands("d", in: commands).map(\.keyword) == ["dash"])
    #expect(CommandParser.matchCustomCommands("sp", in: commands).map(\.keyword) == ["board"])   // by name word
    #expect(CommandParser.matchCustomCommands("x", in: commands).isEmpty)
    #expect(CommandParser.ghostCompletion(typed: "wi", command: wiki) == "ki")
    #expect(CommandParser.ghostCompletion(typed: "wiki", command: wiki) == "")
}

@Test func customURLResolution() {
    #expect(dash.resolvedURL(base: base)?.absoluteString == "https://grafana.example.com/d/abc")
    #expect(wiki.resolvedURL(base: base, query: "a&b c/d")?.absoluteString == "https://wiki.example.com/search?q=a%26b%20c%2Fd")
    #expect(wiki.resolvedURL(base: base, query: "")?.absoluteString == "https://wiki.example.com/search?q=")
    #expect(board.resolvedURL(base: base)?.absoluteString == "https://acme.youtrack.cloud/agiles/123-4")
    #expect(board.resolvedURL(base: nil) == nil)
    #expect(CustomCommand(keyword: "x", url: "obsidian://open?vault=work").resolvedURL(base: base) != nil)
    #expect(CustomCommand(keyword: "x", url: "not a url").resolvedURL(base: base) == nil)
    #expect(CustomCommand(keyword: "x", url: "https://").resolvedURL(base: base) == nil)
    #expect(board.displayURL(base: base) == "acme.youtrack.cloud/agiles/123-4")
}

@Test func customValidation() {
    #expect(CustomCommand.keywordProblem("dash") == nil)
    #expect(CustomCommand.keywordProblem("on-call") == nil)
    #expect(CustomCommand.keywordProblem("") != nil)
    #expect(CustomCommand.keywordProblem("two words") != nil)
    #expect(CustomCommand.keywordProblem("why?") != nil)
    #expect(CustomCommand.keywordProblem("API-12") != nil)
    #expect(CustomCommand.urlProblem("https://grafana.example.com", base: base) == nil)
    #expect(CustomCommand.urlProblem("/dashboard?id=1", base: base) == nil)
    #expect(CustomCommand.urlProblem("/dashboard", base: nil) != nil)
    #expect(CustomCommand.urlProblem("grafana.example.com", base: base) != nil)
}
