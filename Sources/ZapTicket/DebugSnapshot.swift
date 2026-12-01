#if DEBUG
import AppKit
import SwiftUI
import ZapTicketCore

/// Debug builds only: `ZapTicket --snapshot-settings <out.png> [dark]` renders the
/// Settings view to a PNG and exits, so the UI can be checked without a screen.
enum DebugSnapshot {
    @MainActor
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot-settings"), i + 1 < args.count else { return }
        NSApplication.shared.setActivationPolicy(.prohibited)
        if args.contains("seed-commands") {   // sample custom commands (debug defaults domain only)
            AppSettings.shared.customCommands = [
                CustomCommand(keyword: "dash", title: "Team dashboard", url: "https://grafana.example.com/d/abc123/team"),
                CustomCommand(keyword: "wiki", title: "Wiki search", url: "https://wiki.example.com/search?q={query}"),
                CustomCommand(keyword: "board", title: "Sprint board", url: "/agiles/123-4/current"),
            ]
        }
        if let j = args.firstIndex(of: "commands-editor"), j + 1 < args.count {
            if AppSettings.shared.baseURLString.isEmpty { AppSettings.shared.baseURLString = "https://example.youtrack.cloud" }
            let view = Form {
                CustomCommandsSection(initialEditing: .new, initialDraft: .init(keyword: "grow", title: "Growth dashboard", url: "/dashboard?id=91-7"))
            }.formStyle(.grouped).frame(width: 460, height: 560)
            render(AnyView(view), out: args[i + 1]); exit(0)
        }
        if args.contains("update-banner") || args.contains("update-failed") || args.contains("update-current") {
            let update = AvailableUpdate(version: "1.1", notesURL: URL(string: "https://github.com/nikbjorken/zapticket/releases/tag/v1.1")!,
                                         archiveURL: URL(string: "https://github.com/x")!, checksumURL: nil, archiveSize: nil)
            if args.contains("update-current") {
                Updater.shared.debugSetAvailable(nil)
            } else {
                Updater.shared.debugSetAvailable(update, phase: args.contains("update-failed")
                    ? .failed("The update isn't signed by the same developer as this copy of ZapTicket, so it wasn't installed.") : .idle)
            }
            let view = Form { UpdateBanner(); Section("About") { UpdateStatusRow() } }
                .formStyle(.grouped).frame(width: 460, height: 300)
            render(AnyView(view), out: args[i + 1]); exit(0)
        }
        if args.contains("update-dot") {
            let button = NSButton(frame: NSRect(x: 0, y: 0, width: 26, height: 24))
            button.isBordered = false
            let image = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))
            image?.isTemplate = true
            button.image = image
            let dot = UpdateDotView()   // same constraints as AppDelegate.setUpStatusItem
            dot.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(dot)
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 7), dot.heightAnchor.constraint(equalToConstant: 7),
                dot.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -2),
                dot.topAnchor.constraint(equalTo: button.topAnchor, constant: 3),
            ])
            let bar = NSView(frame: NSRect(x: 0, y: 0, width: 26, height: 24))
            bar.wantsLayer = true
            bar.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
            bar.addSubview(button)
            let window = NSWindow(contentRect: bar.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = bar
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            let rep = bar.bitmapImageRepForCachingDisplay(in: bar.bounds)!
            bar.cacheDisplay(in: bar.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[i + 1]))
            exit(0)
        }
        if args.contains("commands-stress") {
            // Hosts the real section in a (nearly invisible) on-screen window so SwiftUI renders and animates.
            if AppSettings.shared.baseURLString.isEmpty { AppSettings.shared.baseURLString = "https://example.youtrack.cloud" }
            let host = NSHostingView(rootView: Form { CustomCommandsSection() }.formStyle(.grouped).frame(width: 460, height: 520))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 520), styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            window.alphaValue = 0.02
            window.orderFrontRegardless()
            let deadline = Date().addingTimeInterval(30)
            while Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            print("STRESS-TIMEOUT"); exit(2)
        }
        if args.contains("commands-list") {
            if AppSettings.shared.baseURLString.isEmpty { AppSettings.shared.baseURLString = "https://example.youtrack.cloud" }
            let view = Form { CustomCommandsSection() }.formStyle(.grouped).frame(width: 460, height: 420)
            render(AnyView(view), out: args[i + 1]); exit(0)
        }
        if let j = args.firstIndex(of: "launcher"), j + 1 < args.count {
            snapshotLauncher(text: args[j + 1].replacingOccurrences(of: "\\n", with: "\n"), out: args[i + 1])
        }
        if args.contains("dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        // "about" renders only the bottom of Settings so the new section is visible.
        let host = args.contains("about")
            ? NSHostingView(rootView: AnyView(SettingsView().frame(width: 460, height: 1250)))
            : NSHostingView(rootView: AnyView(MenuPopoverView().frame(height: 640)))
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[i + 1]))
        exit(0)
    }

    @MainActor
    private static func render(_ view: AnyView, out: String) {
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
    }

    /// Renders the launcher card with the given input text (dummy server and projects).
    @MainActor
    private static func snapshotLauncher(text: String, out: String) {
        if AppSettings.shared.baseURLString.isEmpty { AppSettings.shared.baseURLString = "https://example.youtrack.cloud" }
        ProjectStore.shared.debugSetProjects([
            ProjectRef(id: "0-1", shortName: "IOS", name: "iOS App"),
            ProjectRef(id: "0-2", shortName: "PAY", name: "Payments"),
        ])
        let model = LauncherModel()
        let presentation = PresentationState()
        presentation.visible = true
        let host = NSHostingView(rootView: LauncherView(model: model, presentation: presentation))
        host.frame = NSRect(x: 0, y: 0, width: LauncherView.width + 2 * LauncherView.shadowMargin, height: 560)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.backgroundColor = .windowBackgroundColor
        model.setText(text)
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
        exit(0)
    }
}
#endif
