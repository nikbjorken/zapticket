import Foundation
import ZapTicketCore

/// Keeps the project list warm: loaded from disk at launch, refreshed in the background.
@MainActor
final class ProjectStore: ObservableObject {
    static let shared = ProjectStore()

    @Published private(set) var projects: [ProjectRef] = []
    @Published private(set) var lastError: String?
    @Published private(set) var lastRefresh: Date?
    private var refreshing = false

    private let cacheURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "ZapTicket", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "projects.json")
    }()

    private init() {
        if let data = try? Data(contentsOf: cacheURL),
           let cached = try? JSONDecoder().decode([ProjectRef].self, from: data) {
            projects = cached
        }
    }

    /// Refreshes unless a refresh happened within `maxAge`.
    func refresh(maxAge: TimeInterval = 0) {
        if let last = lastRefresh, Date().timeIntervalSince(last) < maxAge { return }
        guard !refreshing, let client = AppSettings.shared.client else { return }
        refreshing = true
        Task {
            defer { refreshing = false }
            do {
                let fresh = try await client.fetchProjects()
                projects = fresh
                lastError = nil
                lastRefresh = Date()
                if let data = try? JSONEncoder().encode(fresh) { try? data.write(to: cacheURL, options: .atomic) }
            } catch {
                lastError = error.localizedDescription
            }
        }
    }

    #if DEBUG
    func debugSetProjects(_ list: [ProjectRef]) { projects = list }
    #endif

    func clear() {
        projects = []
        lastRefresh = nil
        try? FileManager.default.removeItem(at: cacheURL)
    }
}
