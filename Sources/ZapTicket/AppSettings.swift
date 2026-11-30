import Foundation
import ServiceManagement
import ZapTicketCore

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var baseURLString: String {
        didSet { UserDefaults.standard.set(baseURLString, forKey: "baseURL") }
    }
    @Published var createIssuesDirectly: Bool {
        didSet { UserDefaults.standard.set(createIssuesDirectly, forKey: "createDirectly") }
    }
    /// Bundle id of the browser to open links in; empty means the system default.
    @Published var browserBundleID: String {
        didSet { UserDefaults.standard.set(browserBundleID, forKey: "browser") }
    }
    /// User-defined keywords that open a URL (dashboards, boards, wikis…).
    @Published var customCommands: [CustomCommand] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(customCommands), forKey: "customCommands") }
    }

    @Published var hotkey: Hotkey {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(hotkey), forKey: "hotkey") }
    }
    /// True while the Settings recorder is listening, so the old shortcut doesn't fire.
    @Published var isRecordingHotkey = false
    /// What the monitor reports (active, needs permission, taken by another app).
    @Published var hotkeyState: HotkeyMonitor.State = .inactive

    /// Cached in memory so we only hit the Keychain once per launch.
    @Published private(set) var hasToken: Bool
    private var token: String?

    private init() {
        baseURLString = UserDefaults.standard.string(forKey: "baseURL") ?? ""
        createIssuesDirectly = UserDefaults.standard.object(forKey: "createDirectly") as? Bool ?? true
        customCommands = (UserDefaults.standard.data(forKey: "customCommands"))
            .flatMap { try? JSONDecoder().decode([CustomCommand].self, from: $0) } ?? []
        hotkey = (UserDefaults.standard.data(forKey: "hotkey")).flatMap { try? JSONDecoder().decode(Hotkey.self, from: $0) } ?? .default
        browserBundleID = UserDefaults.standard.string(forKey: "browser") ?? ""
        #if DEBUG
        // Debug snapshot, stress and update test runs never touch the Keychain (it would prompt for access).
        let testRun = CommandLine.arguments.contains("--snapshot-settings")
            || ProcessInfo.processInfo.environment["ZT_UPDATE_AUTOINSTALL"] != nil
        token = testRun ? nil : Keychain.read("token")
        #else
        token = Keychain.read("token")
        #endif
        hasToken = !(token ?? "").isEmpty
    }

    var baseURL: URL? { YouTrackConfig.normalizeBaseURL(baseURLString) }

    func setToken(_ value: String) {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.write(v, account: "token")
        token = v.isEmpty ? nil : v
        hasToken = !v.isEmpty
        _client = nil
    }

    private var _client: YouTrackClient?
    var client: YouTrackClient? {
        guard let baseURL, let token, !token.isEmpty else { return nil }
        let config = YouTrackConfig(baseURL: baseURL, token: token)
        if _client?.config != config { _client = YouTrackClient(config: config) }
        return _client
    }

    var isConfigured: Bool { client != nil }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("ZapTicket: launch at login change failed: \(error.localizedDescription)")
            }
        }
    }
}
