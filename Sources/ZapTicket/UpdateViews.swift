import SwiftUI
import ZapTicketCore

/// Shown at the top of Settings while a newer version is waiting.
struct UpdateBanner: View {
    @ObservedObject var updater = Updater.shared

    var body: some View {
        if let update = updater.available {
            Section {
                HStack(alignment: .center, spacing: 12) {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(Color.accentColor)
                        Circle().fill(.red).frame(width: 9, height: 9)
                            .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
                            .offset(x: 2, y: -2)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ZapTicket \(update.version) is available").font(.system(size: 13.5, weight: .semibold))
                        HStack(spacing: 6) {
                            Text("You have \(updater.currentVersion)").foregroundStyle(.secondary)
                            Text("·").foregroundStyle(.tertiary)
                            Button("What's new") { Browser.open(update.notesURL) }
                                .buttonStyle(.link)
                        }
                        .font(.caption)
                    }
                    Spacer(minLength: 8)
                    action(update)
                }
                .padding(.vertical, 2)

                if case .failed(let message) = updater.phase {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !updater.canUpdateInPlace {
                    Text("Run ZapTicket from Applications to update it in place.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private func action(_ update: AvailableUpdate) -> some View {
        switch updater.phase {
        case .downloading:
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Downloading…").foregroundStyle(.secondary) }
                .font(.callout)
        case .installing:
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Restarting…").foregroundStyle(.secondary) }
                .font(.callout)
        case .failed:
            Button("Try Again") { updater.installAndRestart() }
                .buttonStyle(.borderedProminent)
        default:
            Button("Install & Restart") { updater.installAndRestart() }
                .buttonStyle(.borderedProminent)
                .disabled(!updater.canUpdateInPlace)
        }
    }
}

/// "Updates" row in the About section: status plus a manual check.
struct UpdateStatusRow: View {
    @ObservedObject var updater = Updater.shared

    var body: some View {
        SubtitledRow("Updates", subtitle: status,
                     subtitleStyle: statusIsProblem ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.secondary)) {
            if updater.phase == .checking {
                ProgressView().controlSize(.small)
            } else {
                Button("Check Now") { Task { await updater.check() } }
                    .buttonStyle(.link)
                    .disabled(!updater.canUpdateInPlace)
            }
        }
    }

    private var statusIsProblem: Bool { updater.lastCheckError != nil && updater.available == nil }

    private var status: String {
        if !updater.canUpdateInPlace { return "Available when running from Applications" }
        if let update = updater.available { return "Version \(update.version) is available — see the top of Settings" }
        if updater.phase == .checking { return "Checking…" }
        if let error = updater.lastCheckError { return error }
        guard let date = updater.lastChecked else { return "Not checked yet" }
        let rel = RelativeDateTimeFormatter()
        rel.unitsStyle = .full
        let when = Date().timeIntervalSince(date) < 60 ? "just now" : rel.localizedString(for: date, relativeTo: Date())
        return "Up to date · checked \(when)"
    }
}

/// A settings row with a title, a secondary line under it, and a trailing control
/// centred against both lines. (LabeledContent lines the control up with the title only.)
struct SubtitledRow<Trailing: View>: View {
    let title: String
    let subtitle: String
    var subtitleStyle: AnyShapeStyle = AnyShapeStyle(.secondary)
    @ViewBuilder var trailing: Trailing

    init(_ title: String, subtitle: String, subtitleStyle: AnyShapeStyle = AnyShapeStyle(.secondary),
         @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.subtitleStyle = subtitleStyle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(subtitleStyle)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}
