import AppKit
import UniformTypeIdentifiers
import ZapTicketCore

/// An image pasted into a new issue; uploaded as an attachment on create.
struct PastedImage: Identifiable {
    let id = UUID()
    let filename: String
    let data: Data
    let mimeType: String
    let thumbnail: NSImage
}

struct LauncherAction {
    let title: String
    let subtitle: String?
    let symbol: String
    let enabled: Bool
    let run: @MainActor () -> Void
}

struct LauncherRow: Identifiable {
    enum Kind {
        case project(ProjectRef)
        case custom(CustomCommand)
        case action(LauncherAction)
        case issue(Issue)
    }
    let id: String
    let kind: Kind

    static func project(_ p: ProjectRef) -> LauncherRow { .init(id: "p:\(p.id)", kind: .project(p)) }
    static func issue(_ i: Issue) -> LauncherRow { .init(id: "i:\(i.id)", kind: .issue(i)) }
    static func custom(_ c: CustomCommand) -> LauncherRow { .init(id: "c:\(c.id)", kind: .custom(c)) }
    static func action(_ key: String, _ a: LauncherAction) -> LauncherRow { .init(id: "a:\(key)", kind: .action(a)) }
}

@MainActor
final class LauncherModel: ObservableObject {
    @Published private(set) var text = ""
    @Published private(set) var command: Command = .empty
    @Published private(set) var rows: [LauncherRow] = [] {
        didSet { if rows.map(\.id) != oldValue.map(\.id) { pinPointer() } }
    }

    /// Where the mouse pointer was when the rows last changed or the keyboard moved the
    /// selection. Hovering only selects a row once the pointer has moved away from here,
    /// so a list appearing (or scrolling) under a resting pointer doesn't steal the selection.
    private var pointerPin: NSPoint?
    private func pinPointer() { pointerPin = NSEvent.mouseLocation }

    /// Called as the pointer moves over a row.
    func hover(_ index: Int) {
        if let pin = pointerPin {
            let now = NSEvent.mouseLocation
            guard hypot(now.x - pin.x, now.y - pin.y) >= 2 else { return }
            pointerPin = nil
        }
        select(index)
    }
    @Published var selection = 0
    @Published private(set) var ghost = ""
    @Published private(set) var isLoading = false
    @Published private(set) var hint: String?
    @Published private(set) var error: String?
    @Published private(set) var images: [PastedImage] = []
    /// Bumped whenever a command can't run; the view shakes the card on each change.
    @Published private(set) var shakeCount = 0
    /// Height the input needs; grows when the text has line breaks.
    @Published var editorHeight: CGFloat = CommandField.singleLineHeight

    /// The text has real line breaks: arrows move the caret instead of the selection.
    var isMultiline: Bool { text.contains("\n") }
    /// Set by the field when the text is wider than one line of input.
    @Published var overflowsLine = false
    /// Show the wrapping text editor instead of the single large line.
    var usesEditor: Bool { isMultiline || overflowsLine }

    /// Line breaks only make sense in an issue's title/description.
    var allowsLineBreaks: Bool {
        switch command {
        case .createIssue: return true
        default: return false
        }
    }

    var isCreating: Bool {
        if case .createIssue = command { return true }
        return false
    }

    /// Called to hide the panel (with animation).
    var dismiss: () -> Void = {}
    var openSettings: () -> Void = {}
    /// Set by the text field so we can focus it when the panel appears.
    var focusField: () -> Void = {}

    private let store = ProjectStore.shared
    private let settings = AppSettings.shared
    private var searchTask: Task<Void, Never>?
    private var issueCache: [String: [Issue]] = [:]
    private var issueCacheOrder: [String] = []

    // MARK: Input

    /// Set once a command actually runs, so a finished draft isn't restored.
    private var didExecute = false

    func reset() {
        searchTask?.cancel()
        images = []
        didExecute = false
        setText("")
    }

    /// Called each time the launcher appears. An unfinished new issue (text and
    /// pasted images) survives Esc / clicking away; everything else starts fresh.
    func prepareForShow() {
        if isCreating && !didExecute {
            recompute()
        } else {
            reset()
        }
    }

    /// "Can't do that": system beep plus a quick sideways shake of the launcher,
    /// the same motion as the web demo.
    func reject() {
        NSSound.beep()
        shakeCount &+= 1
    }

    /// Shows a hint briefly (until the next keystroke).
    func flashHint(_ message: String) { hint = message }

    // MARK: Pasted images

    /// Takes images from a paste or drop. Returns false to let the text view
    /// handle the pasteboard as text.
    func pasteImages(from pasteboard: NSPasteboard) -> Bool {
        let found = Self.readImages(from: pasteboard)
        guard !found.isEmpty else { return false }
        guard isCreating else {
            hint = "Images can be added while creating an issue: PROJ Title"
            reject()
            return true
        }
        guard settings.createIssuesDirectly else {
            hint = "Turn on “Create issues directly” in Settings to attach images"
            reject()
            return true
        }
        images.append(contentsOf: found)
        recompute()
        return true
    }

    func removeImage(_ id: UUID) {
        images.removeAll { $0.id == id }
        recompute()
    }

    private static func readImages(from pasteboard: NSPasteboard) -> [PastedImage] {
        let stamp = { () -> String in
            let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; return f.string(from: Date())
        }()
        var result: [PastedImage] = []

        // Image files copied in Finder keep their own name and format.
        let fileOptions: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: [UTType.image.identifier],
        ]
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: fileOptions) as? [URL] {
            for url in urls {
                guard let data = try? Data(contentsOf: url), let image = NSImage(data: data) else { continue }
                let type = UTType(filenameExtension: url.pathExtension) ?? .png
                result.append(PastedImage(filename: url.lastPathComponent, data: data,
                                          mimeType: type.preferredMIMEType ?? "image/png", thumbnail: image))
            }
            if !result.isEmpty { return result }
        }

        // Raw image data (screenshots, images copied from apps) → PNG.
        if let image = NSImage(pasteboard: pasteboard),
           let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            result.append(PastedImage(filename: "pasted-image-\(stamp).png", data: png,
                                      mimeType: "image/png", thumbnail: image))
        }
        return result
    }

    func setText(_ newValue: String) {
        // "XYZ " + "-" means an issue ID (XYZ-444), not a new issue: drop the space.
        text = CommandParser.collapseIssueIDSpace(newValue, projects: store.projects,
                                                  customCommands: settings.customCommands)
        recompute()
    }

    func move(_ delta: Int) {
        pinPointer()   // the keyboard is in charge until the mouse actually moves
        let selectable = rows.indices.filter { isSelectable(rows[$0]) }
        guard !selectable.isEmpty else { return }
        let pos = selectable.firstIndex(of: selection) ?? 0
        let next = min(max(pos + delta, 0), selectable.count - 1)
        selection = selectable[next]
        updateGhost()
    }

    func select(_ index: Int) {
        guard rows.indices.contains(index), isSelectable(rows[index]) else { return }
        selection = index
        updateGhost()
    }

    /// Space typed at the end of a half-typed project or command: complete it like Tab
    /// ("adm␣" → "ADMIN "). Returns false when there's nothing to complete, so the space is
    /// inserted as usual.
    func spaceCompletes() -> Bool {
        guard case .completingProject = command else { return false }
        switch rows[safe: selection]?.kind {
        case .project(let p)?: accept(p)
        case .custom(let c)?: setText(c.keyword + " ")
        default: return false
        }
        return true
    }

    /// Tab: complete the selected project or custom command, otherwise do nothing.
    func tab() {
        switch rows[safe: selection]?.kind {
        case .project(let p)?: accept(p)
        case .custom(let c)?: complete(c)
        default: break
        }
    }

    /// Enter: complete a project if one is offered, otherwise run the selected row.
    func submit() { activate(selection) }

    func activate(_ index: Int) {
        guard let row = rows[safe: index] else {
            reject()
            return
        }
        switch row.kind {
        case .project(let p): accept(p)
        case .custom(let c):
            // A command that takes text completes first; one that doesn't opens straight away.
            if c.takesQuery { complete(c) } else { openCustom(c, query: "") }
        case .issue(let issue): open(WebLinks.issue(baseURL, id: issue.idReadable))
        case .action(let a):
            if a.enabled { a.run() } else { reject() }
        }
    }

    // MARK: Command evaluation

    private var baseURL: URL { settings.baseURL ?? URL(string: "https://youtrack.jetbrains.com")! }

    private func recompute() {
        searchTask?.cancel()
        isLoading = false
        error = nil
        hint = nil
        ghost = ""
        selection = 0

        guard settings.isConfigured else {
            command = .empty
            hint = "Connect to YouTrack to get started"
            rows = [.action("settings", LauncherAction(
                title: "Open Settings…", subtitle: "Add your YouTrack URL and token",
                symbol: "gearshape", enabled: true, run: { [weak self] in self?.dismiss(); self?.openSettings() }))]
            return
        }

        let customs = settings.customCommands
        let cmd = CommandParser.parse(text, projects: store.projects, customCommands: customs)
        command = cmd

        switch cmd {
        case .empty:
            rows = []
            hint = store.projects.isEmpty
                ? "Loading projects…"
                : "Project name · Issue ID · ? to search everywhere"

        case .completingProject(let prefix):
            let commands = CommandParser.matchCustomCommands(prefix, in: customs)
            let matches = CommandParser.matchProjects(prefix, in: store.projects)
            rows = commands.map(LauncherRow.custom) + matches.map(LauncherRow.project)
            if rows.isEmpty {
                // "XYZ-" on its way to "XYZ-444": guide rather than report "no match".
                let key = String(prefix.dropLast())
                if prefix.hasSuffix("-"), let p = store.projects.first(where: { $0.shortName.caseInsensitiveCompare(key) == .orderedSame }) {
                    hint = "Type the issue number, like \(p.shortName)-123"
                } else {
                    hint = "No project or command matches “\(prefix)” · ? to search everywhere"
                }
            }
            updateGhost()

        case .unknownProject(let token, _):
            let commands = CommandParser.matchCustomCommands(token, in: customs)
            let matches = CommandParser.matchProjects(token, in: store.projects)
            rows = commands.map(LauncherRow.custom) + matches.map(LauncherRow.project)
            hint = "No project or command “\(token)”" + (rows.isEmpty ? "" : " · ⇥ to pick a suggestion")

        case .custom(let c, let query):
            let url = c.resolvedURL(base: settings.baseURL, query: query)
            rows = [.action("custom", LauncherAction(
                title: "Open \(c.displayTitle)",
                subtitle: url.map { _ in c.displayURL(base: settings.baseURL) + (c.takesQuery && !query.isEmpty ? " · “\(query)”" : "") }
                    ?? "This command's URL isn't valid — fix it in Settings",
                symbol: "link", enabled: url != nil,
                run: { [weak self] in self?.openCustom(c, query: query) }))]
            if c.takesQuery && query.isEmpty { hint = "Type what to fill in, or ↩ to open as is" }
            else if !c.takesQuery && !query.isEmpty { hint = "“\(c.keyword)” doesn't use extra text · add {query} to its URL in Settings" }

        case .openIssue(let id):
            let open = LauncherRow.action("open", LauncherAction(
                title: "Open \(id)", subtitle: nil, symbol: "arrow.up.forward.square", enabled: true,
                run: { [weak self] in guard let self else { return }; self.open(WebLinks.issue(self.baseURL, id: id)) }))
            rows = [open]
            lookupIssue(id, fallback: open)

        case .globalSearch(let q):
            if q.isEmpty {
                rows = []
                hint = "Search all issues"
            } else {
                rows = [searchAction(query: q, project: nil)]
                search(CommandParser.youTrackQuery(project: nil, text: q))
            }

        case .project(let p):
            rows = [.action("project", LauncherAction(
                title: "Open \(p.name)", subtitle: "\(p.shortName) project page", symbol: "folder", enabled: true,
                run: { [weak self] in guard let self else { return }
                    self.open(WebLinks.project(self.baseURL, project: p)) }))]
            hint = "? to search · Title: Description to create"
            search(CommandParser.youTrackQuery(project: p, text: ""))

        case .projectSearch(let p, let q):
            rows = [searchAction(query: q, project: p)]
            search(CommandParser.youTrackQuery(project: p, text: q))

        case .createIssue(let p, let summary, let description):
            let valid = !summary.isEmpty
            let firstLine = description.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? ""
            let attachmentNote = images.isEmpty ? "" : " · \(images.count) image\(images.count == 1 ? "" : "s")"
            rows = [.action("create", LauncherAction(
                title: valid ? "Create “\(summary)”" : "Create issue in \(p.shortName)",
                subtitle: (description.isEmpty
                    ? "New \(p.shortName) issue · add “: description” or ⌥↩ for details"
                    : firstLine + (description.contains("\n") ? " …" : "")) + attachmentNote,
                symbol: "plus.circle.fill", enabled: valid,
                run: { [weak self] in self?.create(p, summary: summary, description: description) }))]
            hint = valid ? "⌥↩ new line · paste text or images" : "Type a title first"
        }
    }

    private func searchAction(query: String, project: ProjectRef?) -> LauncherRow {
        let ytQuery = CommandParser.youTrackQuery(project: project, text: query)
        let title = query.isEmpty
            ? "Recent issues in \(project?.shortName ?? "YouTrack")"
            : "Search \(project.map { $0.shortName + " " } ?? "")for “\(query)”"
        return .action("search", LauncherAction(
            title: title, subtitle: "Open results in YouTrack", symbol: "magnifyingglass", enabled: true,
            run: { [weak self] in guard let self else { return }; self.open(WebLinks.search(self.baseURL, query: ytQuery)) }))
    }

    private func updateGhost() {
        guard case .completingProject(let prefix) = command else { ghost = ""; return }
        switch rows[safe: selection]?.kind {
        case .project(let p)?: ghost = CommandParser.ghostCompletion(typed: prefix, project: p)
        case .custom(let c)?: ghost = CommandParser.ghostCompletion(typed: prefix, command: c)
        default: ghost = ""
        }
    }

    /// Fills in a custom command's keyword (plus a space if it takes text).
    private func complete(_ c: CustomCommand) {
        var rest = ""
        if case .unknownProject(_, let r) = command { rest = r.trimmingCharacters(in: .whitespaces) }
        setText(c.keyword + (c.takesQuery || !rest.isEmpty ? " " : "") + rest)
    }

    private func openCustom(_ c: CustomCommand, query: String) {
        guard let url = c.resolvedURL(base: settings.baseURL, query: query) else {
            hint = "This command's URL isn't valid — fix it in Settings"
            reject()
            return
        }
        open(url)
    }

    private func accept(_ project: ProjectRef) {
        var rest = ""
        if case .unknownProject(_, let r) = command { rest = r.trimmingCharacters(in: .whitespaces) }
        setText(project.shortName + " " + rest)
    }

    private func isSelectable(_ row: LauncherRow) -> Bool {
        if case .action(let a) = row.kind { return a.enabled }
        return true
    }

    // MARK: Network

    private func search(_ query: String) {
        guard let client = settings.client else { return }
        let actions = rows

        if let cached = issueCache[query] {
            rows = actions + cached.map(LauncherRow.issue)
        }

        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled, let self else { return }
            self.isLoading = true
            defer { if !Task.isCancelled { self.isLoading = false } }
            do {
                let issues = try await client.searchIssues(query: query, top: 12)
                guard !Task.isCancelled else { return }
                self.remember(query, issues)
                self.rows = actions + issues.map(LauncherRow.issue)
                self.selection = min(self.selection, max(self.rows.count - 1, 0))
                if issues.isEmpty && self.hint == nil { self.hint = "No matching issues" }
            } catch is CancellationError {
            } catch let e as URLError where e.code == .cancelled {
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
        }
    }

    private func lookupIssue(_ id: String, fallback: LauncherRow) {
        guard let client = settings.client else { return }
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled, let self else { return }
            self.isLoading = true
            defer { if !Task.isCancelled { self.isLoading = false } }
            if let issue = try? await client.issue(id: id), !Task.isCancelled {
                self.rows = [.issue(issue)]
            }
        }
    }

    private func remember(_ query: String, _ issues: [Issue]) {
        if issueCache[query] == nil { issueCacheOrder.append(query) }
        issueCache[query] = issues
        if issueCacheOrder.count > 60 { issueCache[issueCacheOrder.removeFirst()] = nil }
    }

    // MARK: Actions

    private func open(_ url: URL) {
        didExecute = true
        dismiss()
        Browser.open(url)
    }

    private func create(_ project: ProjectRef, summary: String, description: String) {
        didExecute = true
        let base = baseURL
        let form = WebLinks.newIssue(base, project: project, summary: summary, description: description)
        guard settings.createIssuesDirectly, let client = settings.client else {
            open(form)
            return
        }
        // Pasted images become attachments, shown inline in the description.
        let uploads = images.map { YouTrackClient.Upload(filename: $0.filename, data: $0.data, mimeType: $0.mimeType) }
        var fullDescription = description
        if !uploads.isEmpty {
            let embeds = uploads.map { "![](\($0.filename))" }.joined(separator: "\n")
            fullDescription += (fullDescription.isEmpty ? "" : "\n\n") + embeds
        }
        dismiss()
        Task {
            do {
                let issue = try await client.createIssue(projectID: project.id, summary: summary, description: fullDescription)
                do {
                    try await client.uploadAttachments(issueID: issue.idReadable, files: uploads)
                } catch {
                    NSLog("ZapTicket: attachment upload failed: \(error.localizedDescription)")
                }
                Browser.open(WebLinks.issue(base, id: issue.idReadable))
            } catch {
                // Nothing is lost: fall back to the prefilled form in the browser.
                NSLog("ZapTicket: create failed (\(error.localizedDescription)); opening form")
                Browser.open(form)
            }
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
