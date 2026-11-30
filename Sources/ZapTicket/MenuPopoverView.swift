import SwiftUI

/// What the menu bar icon shows: status header, the full settings, and quick actions.
struct MenuPopoverView: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var store = ProjectStore.shared
    var openLauncher: () -> Void = {}
    var requestPermission: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            settingsView
                .frame(maxHeight: .infinity)
            Divider()
            footer
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
    }

    static let width: CGFloat = 460
    static let idealHeight: CGFloat = 640

    private var settingsView: SettingsView {
        var view = SettingsView()
        view.onPermissionRequest = requestPermission
        return view
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("ZapTicket").font(.system(size: 14, weight: .semibold))
                statusLine.font(.system(size: 11.5)).lineLimit(1)
            }
            Spacer()
            Button(action: { store.refresh() }) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Refresh projects")
            .disabled(!settings.isConfigured)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder private var statusLine: some View {
        if !settings.isConfigured {
            Text("Not connected — add your YouTrack details below").foregroundStyle(.orange)
        } else if let error = store.lastError {
            Text(error).foregroundStyle(.red)
        } else {
            Text("\(store.projects.count) projects ready").foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        HStack {
            Button(action: openLauncher) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                    Text("Open ZapTicket")
                    Text(settings.hotkey.shortLabel).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.borderless)
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.borderless)
                .keyboardShortcut("q")
        }
        .font(.system(size: 12.5))
        .padding(.horizontal, 16)
        .frame(height: 40)
    }
}
