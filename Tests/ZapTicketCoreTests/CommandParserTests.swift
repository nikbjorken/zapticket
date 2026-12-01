import Testing
import Foundation
@testable import ZapTicketCore

let roku = ProjectRef(id: "0-1", shortName: "ROKU", name: "Roku App")
let apple = ProjectRef(id: "0-2", shortName: "APPLE", name: "Apple TV")
let web = ProjectRef(id: "0-3", shortName: "WEB", name: "Website")
let all = [roku, apple, web]

@Test func emptyInput() {
    #expect(CommandParser.parse("", projects: all) == .empty)
    #expect(CommandParser.parse("   ", projects: all) == .empty)
}

@Test func projectCompletion() {
    #expect(CommandParser.parse("R", projects: all) == .completingProject(prefix: "R"))
    #expect(CommandParser.matchProjects("R", in: all).first == roku)
    #expect(CommandParser.matchProjects("ap", in: all).first == apple)
    #expect(CommandParser.matchProjects("We", in: all).first == web)
    #expect(CommandParser.ghostCompletion(typed: "ap", project: apple) == "PLE")
    #expect(CommandParser.ghostCompletion(typed: "APPLE", project: apple) == "")
}

@Test func issueID() {
    #expect(CommandParser.parse("ROKU-1234", projects: all) == .openIssue(id: "ROKU-1234"))
    #expect(CommandParser.parse(" roku-12 ", projects: all) == .openIssue(id: "ROKU-12"))
    #expect(CommandParser.parse("ROKU-", projects: all) == .completingProject(prefix: "ROKU-"))
}

@Test func globalSearch() {
    #expect(CommandParser.parse("? login crash", projects: all) == .globalSearch(query: "login crash"))
    #expect(CommandParser.parse("?", projects: all) == .globalSearch(query: ""))
}

@Test func projectCommands() {
    #expect(CommandParser.parse("ROKU ", projects: all) == .project(roku))
    #expect(CommandParser.parse("roku ? player", projects: all) == .projectSearch(roku, query: "player"))
    #expect(CommandParser.parse("ROKU?player", projects: all) == .projectSearch(roku, query: "player"))
    #expect(CommandParser.parse("ROKU Crash on start: Happens on 4K models", projects: all)
            == .createIssue(roku, summary: "Crash on start", description: "Happens on 4K models"))
    #expect(CommandParser.parse("ROKU Crash: a: b", projects: all)
            == .createIssue(roku, summary: "Crash", description: "a: b"))
    #expect(CommandParser.parse("WEB Fix footer", projects: all)
            == .createIssue(web, summary: "Fix footer", description: ""))
    #expect(CommandParser.parse("XYZ foo", projects: all) == .unknownProject(token: "XYZ", rest: " foo"))
}

@Test func multilineCreate() {
    #expect(CommandParser.parse("ROKU Crash: Steps\n1. Open\n2. Boom", projects: all)
            == .createIssue(roku, summary: "Crash", description: "Steps\n1. Open\n2. Boom"))
    #expect(CommandParser.parse("ROKU Crash on start\nSeen on 4K: twice", projects: all)
            == .createIssue(roku, summary: "Crash on start", description: "Seen on 4K: twice"))
    #expect(CommandParser.parse("ROKU Title:\n\nBody\n", projects: all)
            == .createIssue(roku, summary: "Title", description: "Body"))
    #expect(CommandParser.parse("ROKU \n", projects: all) == .project(roku))
}

@Test func queries() {
    #expect(CommandParser.youTrackQuery(project: nil, text: "foo") == "foo")
    #expect(CommandParser.youTrackQuery(project: roku, text: "foo") == "project: ROKU foo")
    #expect(CommandParser.youTrackQuery(project: roku, text: "") == "project: ROKU sort by: updated desc")
}

@Test func urls() {
    let base = YouTrackConfig.normalizeBaseURL("acme.youtrack.cloud/issues?q=x")!
    #expect(base.absoluteString == "https://acme.youtrack.cloud")
    #expect(WebLinks.issue(base, id: "ROKU-1").absoluteString == "https://acme.youtrack.cloud/issue/ROKU-1")
    #expect(WebLinks.project(base, project: roku).absoluteString == "https://acme.youtrack.cloud/projects/ROKU")
    #expect(WebLinks.search(base, query: "a+b c").absoluteString == "https://acme.youtrack.cloud/issues?q=a%2Bb%20c")
}

@Test func dashAfterProjectStartsAnIssueID() {
    let c = CommandParser.collapseIssueIDSpace
    #expect(c("ROKU -", all, []) == "ROKU-")                  // Tab-completed "ROKU " then "-"
    #expect(c("ROKU -444", all, []) == "ROKU-444")            // or pasted
    #expect(c("ROKU  -4", all, []) == "ROKU-4")               // several spaces
    #expect(c("roku -12", all, []) == "roku-12")              // any case; parse() uppercases the ID
    #expect(CommandParser.parse(c("ROKU -444", all, []), projects: all) == .openIssue(id: "ROKU-444"))
    // Left alone:
    #expect(c("ROKU Fix - bug", all, []) == "ROKU Fix - bug")  // dash isn't the first thing after the key
    #expect(c("ROKU -flag: x", all, []) == "ROKU-flag: x")     // still collapses (dash first); parse decides
    #expect(c("XYZ -1", all, []) == "XYZ -1")                  // not a project
    #expect(c("ROKU ", all, []) == "ROKU ")
    #expect(c("ROKU-12", all, []) == "ROKU-12")
    #expect(c("? ROKU -1", all, []) == "? ROKU -1")
    let custom = CustomCommand(keyword: "roku", url: "https://example.com/?q={query}")
    #expect(c("ROKU -x", all, [custom]) == "ROKU -x")         // custom command owns the keyword
}
