import AppKit
import UniformTypeIdentifiers

/// An installed app that can open web links.
struct Browser: Identifiable, Hashable {
    let id: String   // bundle identifier
    let name: String
    let url: URL

    var icon: NSImage {
        let image = NSWorkspace.shared.icon(forFile: url.path)
        image.size = NSSize(width: 16, height: 16)
        return image
    }

    /// Installed apps that open both https links and HTML files (i.e. real browsers,
    /// not apps that merely claim links), sorted by name.
    static func installed() -> [Browser] {
        guard let probe = URL(string: "https://example.com") else { return [] }
        let opensHTML = Set(NSWorkspace.shared.urlsForApplications(toOpen: UTType.html))
        var seen = Set<String>()
        return NSWorkspace.shared.urlsForApplications(toOpen: probe)
            .filter { opensHTML.contains($0) && !$0.path.contains("/Library/Caches/") }
            .compactMap { appURL -> Browser? in
                guard let bundle = Bundle(url: appURL), let id = bundle.bundleIdentifier,
                      seen.insert(id).inserted else { return nil }
                let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? appURL.deletingPathExtension().lastPathComponent
                return Browser(id: id, name: name, url: appURL)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static var systemDefault: Browser? {
        guard let probe = URL(string: "https://example.com"),
              let appURL = NSWorkspace.shared.urlForApplication(toOpen: probe) else { return nil }
        return installed().first { $0.url == appURL }
    }

    /// Opens a link in the browser chosen in Settings, or the system default.
    @MainActor
    static func open(_ url: URL) {
        let id = AppSettings.shared.browserBundleID
        guard !id.isEmpty,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        else {
            NSWorkspace.shared.open(url)
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: config) { _, error in
            // Chosen browser vanished or refused: don't lose the link.
            if error != nil { DispatchQueue.main.async { NSWorkspace.shared.open(url) } }
        }
    }
}
