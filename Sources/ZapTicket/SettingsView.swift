import SwiftUI
import ZapTicketCore

struct SettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var store = ProjectStore.shared
    @State private var url = AppSettings.shared.baseURLString
    @State private var token = ""
    @State private var status: Status = .idle
    @State private var browsers = Browser.installed()
    @State private var hasInputMonitoring = HotkeyMonitor.hasInputMonitoring
    var onPermissionRequest: () -> Void = {}

    enum Status: Equatable { case idle, testing, ok(Int), failed(String) }

    var body: some View {
        Form {
            UpdateBanner()

            Section {
                TextField("YouTrack URL", text: $url, prompt: Text("https://yourcompany.youtrack.cloud"))
                SecureField("Permanent token", text: $token,
                            prompt: Text(settings.hasToken ? "Saved in Keychain — paste to replace" : "perm:…"))
                HStack {
                    statusView
                    Spacer()
                    Button("Save & Connect", action: save)
                        .keyboardShortcut(.defaultAction)
                        .disabled(status == .testing)
                }
            } header: {
                Text("YouTrack")
            } footer: {
                Text("Create a token in YouTrack under Profile → Account Security → Tokens (scope: YouTrack). Keep it in a secure password manager and paste it here; it's stored only in your macOS Keychain.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Behavior") {
                Picker("Open tickets in", selection: $settings.browserBundleID) {
                    Text("System Default" + (Browser.systemDefault.map { " (\($0.name))" } ?? "")).tag("")
                    Divider()
                    ForEach(browsers) { browser in
                        Label { Text(browser.name) } icon: { Image(nsImage: browser.icon) }
                            .tag(browser.id)
                    }
                    // Keep a saved choice visible even if that browser was uninstalled.
                    if !settings.browserBundleID.isEmpty,
                       !browsers.contains(where: { $0.id == settings.browserBundleID }) {
                        Text("\(settings.browserBundleID) (not installed)").tag(settings.browserBundleID)
                    }
                }
                Toggle("Create issues directly", isOn: $settings.createIssuesDirectly)
                Text(settings.createIssuesDirectly
                     ? "“PROJ Title: Description” creates the issue, then opens it."
                     : "“PROJ Title: Description” opens a prefilled New Issue form.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Launch at login", isOn: Binding(
                    get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
            }

            CustomCommandsSection()

            Section("Shortcut") {
                HotkeyRecorder()
                if settings.hotkeyState == .conflict && !settings.isRecordingHotkey {
                    Label("Another app already uses \(settings.hotkey.shortLabel). Pick a different shortcut.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red).font(.callout)
                } else if let warning = settings.hotkey.systemConflict {
                    Label(warning, systemImage: "info.circle").foregroundStyle(.orange).font(.callout)
                }
                if settings.hotkey.needsInputMonitoring {
                    SubtitledRow("Input Monitoring", subtitle: "Needed to tell left and right modifier keys apart.") {
                        if hasInputMonitoring {
                            Label("Granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Button("Grant Access…") { onPermissionRequest() }
                        }
                    }
                }
            }

            Section("About") {
                VStack(alignment: .leading, spacing: 2) {
                    Text("ZapTicket").font(.system(size: 14, weight: .semibold))
                    Text(AppInfo.versionLine).font(.callout).foregroundStyle(.secondary)
                }
                LabeledContent("Author") {
                    Button {
                        Browser.open(AppInfo.authorURL)
                    } label: {
                        HStack(spacing: 4) {
                            Text(AppInfo.author)
                            Image(systemName: "arrow.up.right.square")
                        }
                    }
                    .buttonStyle(.link)
                }
                UpdateStatusRow()
                LabeledContent("Website") {
                    Button {
                        Browser.open(AppInfo.repository)
                    } label: {
                        HStack(spacing: 4) {
                            Text(AppInfo.repository.host().map { $0 + AppInfo.repository.path() } ?? AppInfo.repository.absoluteString)
                            Image(systemName: "arrow.up.right.square")
                        }
                    }
                    .buttonStyle(.link)
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            hasInputMonitoring = HotkeyMonitor.hasInputMonitoring
        }
        .onAppear {
            browsers = Browser.installed()
            if settings.isConfigured { status = .ok(store.projects.count) }
        }
    }

    @ViewBuilder private var statusView: some View {
        switch status {
        case .idle: EmptyView()
        case .testing: ProgressView().controlSize(.small)
        case .ok(let n): Label("Connected · \(n) projects", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed(let m): Label(m, systemImage: "xmark.octagon.fill").foregroundStyle(.red).lineLimit(2)
        }
    }

    private func save() {
        guard let normalized = YouTrackConfig.normalizeBaseURL(url) else {
            status = .failed("That doesn't look like a URL")
            return
        }
        url = normalized.absoluteString
        if settings.baseURLString != url {
            settings.baseURLString = url
            store.clear()
        }
        if !token.isEmpty {
            settings.setToken(token)
            token = ""
        }
        guard let client = settings.client else {
            status = .failed("Add a token")
            return
        }
        status = .testing
        Task {
            do {
                let projects = try await client.fetchProjects()
                status = .ok(projects.count)
                store.refresh()
            } catch {
                status = .failed(error.localizedDescription)
            }
        }
    }
}

enum AppInfo {
    static let author = "OK, Nice!"
    static let authorURL = URL(string: "https://oknice.dev")!
    static let repository = URL(string: "https://github.com/nikbjorken/zapticket")!

    static var versionLine: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info["CFBundleVersion"] as? String
        return "Version \(version)" + (build.map { " (\($0))" } ?? "")
    }
}
