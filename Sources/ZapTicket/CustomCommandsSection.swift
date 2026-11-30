import SwiftUI
import ZapTicketCore

/// Settings section for user-defined commands: keyword → URL.
struct CustomCommandsSection: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var store = ProjectStore.shared
    @State private var draft: Draft?

    init(initialDraft: Draft? = nil) { _draft = State(initialValue: initialDraft) }

    struct Draft: Equatable {
        var id: UUID?          // nil while adding a new command
        var keyword = ""
        var title = ""
        var url = ""
    }

    var body: some View {
        Section {
            if settings.customCommands.isEmpty && draft == nil {
                Text("No commands yet. Add the pages you open all the time — dashboards, boards, reports, a wiki search.")
                    .font(.callout).foregroundStyle(.secondary)
            }

            ForEach(settings.customCommands) { command in
                if draft?.id == command.id {
                    editor
                } else {
                    CommandRow(command: command, base: settings.baseURL,
                               onEdit: { startEditing(command) },
                               onDelete: { delete(command) })
                }
            }

            if let draft, draft.id == nil {
                editor
            } else if draft == nil {
                Button {
                    withAnimation(.snappy(duration: 0.18)) { self.draft = Draft() }
                } label: {
                    Label("Add command", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderless)
            }
        } header: {
            Text("Custom commands")
        } footer: {
            Text(verbatim: "Type a keyword in ZapTicket and press ↩ to open its URL. Put {query} in the URL to pass along what you type after the keyword — e.g. wiki → https://wiki.example.com/search?q={query}. URLs starting with / open on your YouTrack, like /dashboard?id=….")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Editor

    @ViewBuilder private var editor: some View {
        if let binding = Binding($draft) {
            TextField("Keyword", text: binding.keyword, prompt: Text("dash"))
                .onSubmit(save)
            TextField("Name", text: binding.title, prompt: Text("Team dashboard (optional)"))
                .onSubmit(save)
            TextField("URL", text: binding.url, prompt: Text("https://… or /dashboard?id=…"))
                .onSubmit(save)

            if let problem {
                Label(problem, systemImage: "exclamationmark.circle.fill")
                    .font(.callout).foregroundStyle(.red)
            } else {
                if let warning {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(.orange)
                }
                preview
            }

            HStack {
                Spacer()
                Button("Cancel") { withAnimation(.snappy(duration: 0.18)) { draft = nil } }
                Button(draft?.id == nil ? "Add" : "Save", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(problem != nil)
            }
        }
    }

    /// "Type dash ↩ → grafana.example.com/d/abc"
    @ViewBuilder private var preview: some View {
        if let draft {
            let command = CustomCommand(keyword: draft.keyword, title: draft.title, url: draft.url)
            HStack(spacing: 6) {
                Text("Type").foregroundStyle(.secondary)
                KeyCap(command.keyword.trimmingCharacters(in: .whitespaces) + (command.takesQuery ? " …" : ""))
                KeyCap("↩")
                Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                Text(command.displayURL(base: settings.baseURL)).foregroundStyle(.secondary).lineLimit(1)
            }
            .font(.callout)
        }
    }

    // MARK: Validation

    private var trimmedKeyword: String { (draft?.keyword ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    private var problem: String? {
        guard let draft else { return nil }
        if let p = CustomCommand.keywordProblem(draft.keyword) { return p }
        if settings.customCommands.contains(where: {
            $0.id != draft.id && $0.keyword.caseInsensitiveCompare(trimmedKeyword) == .orderedSame
        }) { return "You already have a “\(trimmedKeyword)” command" }
        return CustomCommand.urlProblem(draft.url, base: settings.baseURL)
    }

    private var warning: String? {
        guard let project = store.projects.first(where: {
            $0.shortName.caseInsensitiveCompare(trimmedKeyword) == .orderedSame
        }) else { return nil }
        return "Project \(project.shortName) has the same key — this command takes priority in the launcher."
    }

    // MARK: Actions

    private func startEditing(_ c: CustomCommand) {
        withAnimation(.snappy(duration: 0.18)) {
            draft = Draft(id: c.id, keyword: c.keyword, title: c.title, url: c.url)
        }
    }

    private func save() {
        guard let draft, problem == nil else { return }
        let command = CustomCommand(
            id: draft.id ?? UUID(),
            keyword: trimmedKeyword,
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            url: draft.url.trimmingCharacters(in: .whitespacesAndNewlines))
        withAnimation(.snappy(duration: 0.18)) {
            if let i = settings.customCommands.firstIndex(where: { $0.id == command.id }) {
                settings.customCommands[i] = command
            } else {
                settings.customCommands.append(command)
            }
            self.draft = nil
        }
    }

    private func delete(_ c: CustomCommand) {
        withAnimation(.snappy(duration: 0.18)) {
            settings.customCommands.removeAll { $0.id == c.id }
        }
    }
}

/// One saved command: keyword chip, name and destination, with edit/delete on hover.
private struct CommandRow: View {
    let command: CustomCommand
    let base: URL?
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(command.displayTitle).lineLimit(1)
                Text(command.displayURL(base: base) + (command.takesQuery ? "  ·  takes text" : ""))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Text(command.keyword)
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .foregroundStyle(Color.accentColor)
                .help("Type “\(command.keyword)” in ZapTicket")
            HStack(spacing: 2) {
                Button(action: onEdit) { Image(systemName: "pencil") }
                    .help("Edit")
                Button(role: .destructive, action: onDelete) { Image(systemName: "trash") }
                    .help("Delete")
            }
            .buttonStyle(.borderless)
            .opacity(hovering ? 1 : 0.35)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(count: 2, perform: onEdit)
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}
