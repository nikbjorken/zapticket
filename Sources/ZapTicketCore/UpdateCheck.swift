import Foundation

/// A dotted version like "1.0", "1.10.2" or "v1.1" (leading v ignored).
public struct AppVersion: Comparable, CustomStringConvertible, Sendable {
    public let components: [Int]

    public init?(_ string: String) {
        var s = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.first == "v" || s.first == "V" { s.removeFirst() }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.count <= 4 else { return nil }
        var nums: [Int] = []
        for p in parts {
            guard !p.isEmpty, p.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(p) else { return nil }
            nums.append(n)
        }
        components = nums
    }

    public var description: String { components.map(String.init).joined(separator: ".") }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        let n = max(a.components.count, b.components.count)
        for i in 0..<n {
            let x = i < a.components.count ? a.components[i] : 0
            let y = i < b.components.count ? b.components[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    public static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }
}

/// The parts of GitHub's "latest release" response the updater needs.
public struct GitHubRelease: Decodable, Sendable {
    public let tagName: String
    public let htmlURL: URL
    public let draft: Bool
    public let prerelease: Bool
    public let assets: [Asset]

    public struct Asset: Decodable, Sendable {
        public let name: String
        public let browserDownloadURL: URL
        public let size: Int?
        enum CodingKeys: String, CodingKey { case name, size, browserDownloadURL = "browser_download_url" }
    }

    enum CodingKeys: String, CodingKey {
        case draft, prerelease, assets
        case tagName = "tag_name"
        case htmlURL = "html_url"
    }
}

/// An update the app can install in place.
public struct AvailableUpdate: Equatable, Sendable {
    public let version: String
    public let notesURL: URL
    public let archiveURL: URL
    public let checksumURL: URL?
    public let archiveSize: Int?

    public init(version: String, notesURL: URL, archiveURL: URL, checksumURL: URL?, archiveSize: Int?) {
        self.version = version
        self.notesURL = notesURL
        self.archiveURL = archiveURL
        self.checksumURL = checksumURL
        self.archiveSize = archiveSize
    }
}

public enum UpdateCheck {
    /// The zipped app attached to each release (not the DMG).
    public static let archiveName = "ZapTicket.app.zip"
    public static let checksumName = "ZapTicket.app.zip.sha256"

    /// The update to offer, or nil when the release isn't newer or can't be installed in place.
    public static func evaluate(_ release: GitHubRelease, currentVersion: String) -> AvailableUpdate? {
        guard !release.draft, !release.prerelease,
              let latest = AppVersion(release.tagName),
              let current = AppVersion(currentVersion),
              current < latest,
              let archive = release.assets.first(where: { $0.name == archiveName })
        else { return nil }
        return AvailableUpdate(
            version: latest.description,
            notesURL: release.htmlURL,
            archiveURL: archive.browserDownloadURL,
            checksumURL: release.assets.first(where: { $0.name == checksumName })?.browserDownloadURL,
            archiveSize: archive.size)
    }

    /// The SHA-256 hex digest in a `shasum -a 256` line.
    public static func parseChecksum(_ text: String) -> String? {
        text.split(whereSeparator: { $0.isWhitespace })
            .map { $0.lowercased() }
            .first { $0.count == 64 && $0.allSatisfy(\.isHexDigit) }
    }
}
