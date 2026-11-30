import Testing
import Foundation
@testable import ZapTicketCore

@Test func versionComparison() {
    #expect(AppVersion("1.0")! < AppVersion("1.1")!)
    #expect(AppVersion("1.9")! < AppVersion("1.10")!)
    #expect(AppVersion("v1.1")! == AppVersion("1.1.0")!)
    #expect(!(AppVersion("2.0")! < AppVersion("1.99")!))
    #expect(AppVersion("1.0-beta") == nil)
    #expect(AppVersion("") == nil)
    #expect(AppVersion("1..2") == nil)
}

private func release(tag: String, assets: [String] = ["ZapTicket-1.1.dmg", "ZapTicket.dmg", "ZapTicket.app.zip", "ZapTicket.app.zip.sha256"],
                     draft: Bool = false, prerelease: Bool = false) throws -> GitHubRelease {
    let json: [String: Any] = [
        "tag_name": tag, "html_url": "https://github.com/nikbjorken/zapticket/releases/tag/\(tag)",
        "draft": draft, "prerelease": prerelease,
        "assets": assets.map { ["name": $0, "size": 1234, "browser_download_url": "https://github.com/nikbjorken/zapticket/releases/download/\(tag)/\($0)"] },
    ]
    return try JSONDecoder().decode(GitHubRelease.self, from: JSONSerialization.data(withJSONObject: json))
}

@Test func evaluatesNewerReleaseWithArchive() throws {
    let u = try #require(UpdateCheck.evaluate(try release(tag: "v1.1"), currentVersion: "1.0"))
    #expect(u.version == "1.1")
    #expect(u.archiveURL.lastPathComponent == "ZapTicket.app.zip")
    #expect(u.checksumURL?.lastPathComponent == "ZapTicket.app.zip.sha256")
    #expect(u.archiveSize == 1234)
}

@Test func ignoresReleasesItCannotOrShouldNotInstall() throws {
    #expect(UpdateCheck.evaluate(try release(tag: "v1.0"), currentVersion: "1.0") == nil)          // same
    #expect(UpdateCheck.evaluate(try release(tag: "v0.9"), currentVersion: "1.0") == nil)          // older
    #expect(UpdateCheck.evaluate(try release(tag: "v1.1", assets: ["ZapTicket.dmg"]), currentVersion: "1.0") == nil) // DMG only
    #expect(UpdateCheck.evaluate(try release(tag: "v1.1", draft: true), currentVersion: "1.0") == nil)
    #expect(UpdateCheck.evaluate(try release(tag: "v1.1", prerelease: true), currentVersion: "1.0") == nil)
    #expect(UpdateCheck.evaluate(try release(tag: "nightly"), currentVersion: "1.0") == nil)
}

@Test func parsesShasumOutput() {
    let hash = String(repeating: "ab", count: 32)
    #expect(UpdateCheck.parseChecksum("\(hash)  ZapTicket.app.zip\n") == hash)
    #expect(UpdateCheck.parseChecksum(hash.uppercased()) == hash)
    #expect(UpdateCheck.parseChecksum("not a hash") == nil)
}
