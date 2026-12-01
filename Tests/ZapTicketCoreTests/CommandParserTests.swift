import Testing
import Foundation
@testable import ZapTicketCore

let ios = ProjectRef(id: "0-1", shortName: "IOS", name: "iOS App")
let pay = ProjectRef(id: "0-2", shortName: "PAY", name: "Payments")
let web = ProjectRef(id: "0-3", shortName: "WEB", name: "Web App")
let all = [ios, pay, web]

@Test func emptyInput() {
    #expect(CommandParser.parse("", projects: all) == .empty)
    #expect(CommandParser.parse("   ", projects: all) == .empty)
}

@Test func projectCompletion() {
    #expect(CommandParser.parse("I", projects: all) == .completingProject(prefix: "I"))
    #expect(CommandParser.matchProjects("I", in: all).first == ios)
    #expect(CommandParser.matchProjects("pa", in: all).first == pay)
    #expect(CommandParser.matchProjects("We", in: all).first == web)
    #expect(CommandParser.ghostCompletion(typed: "pa", project: pay) == "Y")
    #expect(CommandParser.ghostCompletion(typed: "PAY", project: pay) == "")
}

@Test func issueID() {
    #expect(CommandParser.parse("IOS-1234", projects: all) == .openIssue(id: "IOS-1234"))
    #expect(CommandParser.parse(" ios-12 ", projects: all) == .openIssue(id: "IOS-12"))
    #expect(CommandParser.parse("IOS-", projects: all) == .completingProject(prefix: "IOS-"))
}

@Test func globalSearch() {
    #expect(CommandParser.parse("? login crash", projects: all) == .globalSearch(query: "login crash"))
    #expect(CommandParser.parse("?", projects: all) == .globalSearch(query: ""))
}

@Test func projectCommands() {
    #expect(CommandParser.parse("IOS ", projects: all) == .project(ios))
    #expect(CommandParser.parse("ios ? login", projects: all) == .projectSearch(ios, query: "login"))
    #expect(CommandParser.parse("IOS?login", projects: all) == .projectSearch(ios, query: "login"))
    #expect(CommandParser.parse("IOS Crash on start: Happens on iPad only", projects: all)
            == .createIssue(ios, summary: "Crash on start", description: "Happens on iPad only"))
    #expect(CommandParser.parse("IOS Crash: a: b", projects: all)
            == .createIssue(ios, summary: "Crash", description: "a: b"))
    #expect(CommandParser.parse("WEB Fix footer", projects: all)
            == .createIssue(web, summary: "Fix footer", description: ""))
    #expect(CommandParser.parse("XYZ foo", projects: all) == .unknownProject(token: "XYZ", rest: " foo"))
}

@Test func multilineCreate() {
    #expect(CommandParser.parse("IOS Crash: Steps\n1. Open\n2. Boom", projects: all)
            == .createIssue(ios, summary: "Crash", description: "Steps\n1. Open\n2. Boom"))
    #expect(CommandParser.parse("IOS Crash on start\nSeen on iPad: twice", projects: all)
            == .createIssue(ios, summary: "Crash on start", description: "Seen on iPad: twice"))
    #expect(CommandParser.parse("IOS Title:\n\nBody\n", projects: all)
            == .createIssue(ios, summary: "Title", description: "Body"))
    #expect(CommandParser.parse("IOS \n", projects: all) == .project(ios))
}

@Test func queries() {
    #expect(CommandParser.youTrackQuery(project: nil, text: "foo") == "foo")
    #expect(CommandParser.youTrackQuery(project: ios, text: "foo") == "project: IOS foo")
    #expect(CommandParser.youTrackQuery(project: ios, text: "") == "project: IOS sort by: updated desc")
}

@Test func urls() {
    let base = YouTrackConfig.normalizeBaseURL("acme.youtrack.cloud/issues?q=x")!
    #expect(base.absoluteString == "https://acme.youtrack.cloud")
    #expect(WebLinks.issue(base, id: "IOS-1").absoluteString == "https://acme.youtrack.cloud/issue/IOS-1")
    #expect(WebLinks.project(base, project: ios).absoluteString == "https://acme.youtrack.cloud/projects/IOS")
    #expect(WebLinks.search(base, query: "a+b c").absoluteString == "https://acme.youtrack.cloud/issues?q=a%2Bb%20c")
}

@Test func dashAfterProjectStartsAnIssueID() {
    let c = CommandParser.collapseIssueIDSpace
    #expect(c("IOS -", all, []) == "IOS-")                  // Tab-completed "IOS " then "-"
    #expect(c("IOS -444", all, []) == "IOS-444")            // or pasted
    #expect(c("IOS  -4", all, []) == "IOS-4")               // several spaces
    #expect(c("ios -12", all, []) == "ios-12")              // any case; parse() uppercases the ID
    #expect(CommandParser.parse(c("IOS -444", all, []), projects: all) == .openIssue(id: "IOS-444"))
    // Left alone:
    #expect(c("IOS Fix - bug", all, []) == "IOS Fix - bug")  // dash isn't the first thing after the key
    #expect(c("IOS -flag: x", all, []) == "IOS-flag: x")     // still collapses (dash first); parse decides
    #expect(c("XYZ -1", all, []) == "XYZ -1")                  // not a project
    #expect(c("IOS ", all, []) == "IOS ")
    #expect(c("IOS-12", all, []) == "IOS-12")
    #expect(c("? IOS -1", all, []) == "? IOS -1")
    let custom = CustomCommand(keyword: "ios", url: "https://example.com/?q={query}")
    #expect(c("IOS -x", all, [custom]) == "IOS -x")         // custom command owns the keyword
}
