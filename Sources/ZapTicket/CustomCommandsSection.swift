import SwiftUI
import ZapTicketCore

/// Settings section for user-defined commands: keyword → URL.
struct CustomCommandsSection: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var store = ProjectStore.shared

    /// Which command the editor is open for; nil when it's closed.
    /// The text lives in `draft`, which is never nil: the editor's fields stay bound to
    /// it while they animate away, so closing the editor can't leave them reading nothing.
    @State private var editing: Editing?
    @State private var draft = Draft()

    enum Editing: Equatable {
        case new
        case existing(UUID)
    }

    struct Draft: Equatable {
        var keyword = ""
        var title = ""
        var url = ""
    }

    init(initialEditing: Editing? = nil, initialDraft: Draft = Draft()) {
        _editing = State(initialValue: initialEditing)
        _draft = State(initialValue: initialDraft)
    }

    var body: some View {
        content
        #if DEBUG
            .task { if ProcessInfo.processInfo.environment["ZT_STRESS_COMMANDS"] != nil { await debugStress() } }
        #endif
    }

    #if DEBUG
    /// Runs the same state changes as the buttons (with their animations), over and over.
    private func debugStress() async {
        func pause() async { try? await Task.sleep(for: .milliseconds(120)) }
        for round in 1...15 {
            guard let first = settings.customCommands.first else { break }
            startEditing(first); await pause()
            draft.keyword += "x"; await pause()
            cancel(); await pause()                                   // the reported crash
            startEditing(first); await pause()
            save(); await pause()                                     // save also closes the editor
            draft = Draft(); withAnimation(.snappy(duration: 0.18)) { editing = .new }; await pause()
            draft = Draft(keyword: "tmp\(round)", url: "https://example.com/\(round)"); await pause()
            cancel(); await pause()
            if let last = settings.customCommands.last { startEditing(last); await pause(); delete(last); await pause() }
            settings.customCommands.append(CustomCommand(keyword: "re\(round)", url: "https://example.com"))
        }
        print("STRESS-DONE commands=\(settings.customCommands.count)")
        fflush(stdout)
        exit(0)
    }
    #endif

    private var content: some View {
        Section {
            if settings.customCommands.isEmpty && editing == nil {
                Text("No commands yet. Add the pages you open all the time — dashboards, boards, reports, a wiki search.")
                    .font(.callout).foregroundStyle(.secondary)
            }

            ForEach(settings.customCommands) { command in
                if editing == .existing(command.id) {
                    editor
                } else {
                    CommandRow(command: command, base: settings.baseURL,
                               onEdit: { startEditing(command) },
                               onDelete: { delete(command) })
                }
            }

            if editing == .new {
                editor
            } else if editing == nil {
                Button {
                    draft = Draft()
                    withAnimation(.snappy(duration: 0.18)) { editing = .new }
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
        TextField("Keyword", text: $draft.keyword, prompt: Text("dash"))
            .onSubmit(save)
        TextField("Name", text: $draft.title, prompt: Text("Team dashboard (optional)"))
            .onSubmit(save)
        TextField("URL", text: $draft.url, prompt: Text("https://… or /dashboard?id=…"))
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
            Button("Cancel", action: cancel)
                .keyboardShortcut(.cancelAction)
            Button(editing == .new ? "Add" : "Save", action: save)
                .buttonStyle(.borderedProminent)
                .disabled(problem != nil)
        }
    }

    /// "Type dash ↩ → grafana.example.com/d/abc"
    private var preview: some View {
        let command = CustomCommand(keyword: draft.keyword, title: draft.title, url: draft.url)
        return HStack(spacing: 6) {
            Text("Type").foregroundStyle(.secondary)
            KeyCap(command.keyword.trimmingCharacters(in: .whitespaces) + (command.takesQuery ? " …" : ""))
            KeyCap("↩")
            Image(systemName: "arrow.right").foregroundStyle(.tertiary)
            Text(command.displayURL(base: settings.baseURL)).foregroundStyle(.secondary).lineLimit(1)
        }
        .font(.callout)
    }

    // MARK: Validation

    private var editingID: UUID? {
        if case .existing(let id) = editing { return id }
        return nil
    }

    private var trimmedKeyword: String { draft.keyword.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var problem: String? {
        guard editing != nil else { return nil }
        if let p = CustomCommand.keywordProblem(draft.keyword) { return p }
        if settings.customCommands.contains(where: {
            $0.id != editingID && $0.keyword.caseInsensitiveCompare(trimmedKeyword) == .orderedSame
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
        draft = Draft(keyword: c.keyword, title: c.title, url: c.url)
        withAnimation(.snappy(duration: 0.18)) { editing = .existing(c.id) }
    }

    private func cancel() {
        withAnimation(.snappy(duration: 0.18)) { editing = nil }
    }

    private func save() {
        guard let editing, problem == nil else { return }
        let command = CustomCommand(
            id: editingID ?? UUID(),
            keyword: trimmedKeyword,
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            url: draft.url.trimmingCharacters(in: .whitespacesAndNewlines))
        withAnimation(.snappy(duration: 0.18)) {
            if editing != .new, let i = settings.customCommands.firstIndex(where: { $0.id == command.id }) {
                settings.customCommands[i] = command
            } else {
                settings.customCommands.append(command)
            }
            self.editing = nil
        }
    }

    private func delete(_ c: CustomCommand) {
        withAnimation(.snappy(duration: 0.18)) {
            if editing == .existing(c.id) { editing = nil }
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
