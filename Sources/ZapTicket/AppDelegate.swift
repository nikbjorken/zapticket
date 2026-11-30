import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let launcher = LauncherController()
    private let hotkey = HotkeyMonitor()
    private var hotkeyObserver: AnyCancellable?
    private var updateObserver: AnyCancellable?
    private let updateDot = UpdateDotView()
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        EditMenu.install()   // ⌘C/⌘V/⌘X/⌘A/⌘Z in Settings' text fields
        setUpStatusItem()
        launcher.model.openSettings = { [weak self] in self?.openSettings() }

        hotkey.onTrigger = { [weak self] in self?.launcher.toggle() }
        let settings = AppSettings.shared
        #if DEBUG
        // Update end-to-end tests run a throwaway copy: no shortcut, no permission prompts.
        let updateTest = ProcessInfo.processInfo.environment["ZT_UPDATE_AUTOINSTALL"] != nil
        #else
        let updateTest = false
        #endif
        if !updateTest { applyHotkey(prompt: true) }
        // Re-register whenever the shortcut changes, and pause it while recording a new one.
        hotkeyObserver = settings.$hotkey.combineLatest(settings.$isRecordingHotkey)
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applyHotkey(prompt: true) }

        ProjectStore.shared.refresh()

        // Red dot on the menu bar icon while an update is waiting.
        Updater.shared.start()
        updateObserver = Updater.shared.$available
            .receive(on: RunLoop.main)
            .sink { [weak self] update in self?.showUpdateDot(update != nil) }
        // Keep the project list warm.
        Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { _ in
            MainActor.assumeIsolated { ProjectStore.shared.refresh() }
        }

        if !AppSettings.shared.isConfigured && !updateTest { openSettings() }
    }

    // MARK: Hotkey

    private func applyHotkey(prompt: Bool) {
        let settings = AppSettings.shared
        permissionTimer?.invalidate()
        if settings.isRecordingHotkey {
            hotkey.apply(nil)
            return
        }
        let state = hotkey.apply(settings.hotkey)
        settings.hotkeyState = state
        guard state == .needsPermission else { return }
        if prompt { HotkeyMonitor.requestInputMonitoring() }
        // Poll until the user grants Input Monitoring, then start without a relaunch.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self, HotkeyMonitor.hasInputMonitoring else { return }
                t.invalidate()
                self.applyHotkey(prompt: false)
            }
        }
    }

    private func requestInputMonitoring() {
        HotkeyMonitor.requestInputMonitoring()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
        applyHotkey(prompt: false)
    }

    // MARK: Menu bar

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: "ZapTicket")
            image?.isTemplate = true
            button.image = image?.withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))
            button.target = self
            button.action = #selector(togglePopover)
            updateDot.translatesAutoresizingMaskIntoConstraints = false
            updateDot.isHidden = true
            button.addSubview(updateDot)
            NSLayoutConstraint.activate([
                updateDot.widthAnchor.constraint(equalToConstant: 7),
                updateDot.heightAnchor.constraint(equalToConstant: 7),
                updateDot.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -2),
                updateDot.topAnchor.constraint(equalTo: button.topAnchor, constant: 3),
            ])
        }

        let view = MenuPopoverView(
            openLauncher: { [weak self] in self?.popover.performClose(nil); self?.launcher.show() },
            requestPermission: { [weak self] in self?.requestInputMonitoring() })
        let host = NSHostingController(rootView: view)
        // The popover owns the size; letting SwiftUI resize it after showing
        // makes the popover jump and spill past the top of the screen.
        host.sizingOptions = []
        popover.contentViewController = host
        popover.contentSize = NSSize(width: MenuPopoverView.width, height: MenuPopoverView.idealHeight)
        popover.behavior = .transient
        popover.animates = true
    }

    @objc private func togglePopover() {
        popover.isShown ? popover.performClose(nil) : showPopover()
    }

    private func showUpdateDot(_ show: Bool) {
        updateDot.isHidden = !show
        statusItem.button?.setAccessibilityLabel(show ? "ZapTicket — update available" : "ZapTicket")
        statusItem.button?.toolTip = show ? "A new version of ZapTicket is available" : nil
    }

    private func showPopover() {
        Updater.shared.checkIfStale()
        guard let button = statusItem.button else { return }
        launcher.hide()
        // Activate so text fields and the shortcut recorder get keystrokes.
        NSApp.activate()
        // Fit below the menu bar on small screens; the settings list scrolls.
        let available = (button.window?.screen ?? NSScreen.main)?.visibleFrame.height ?? MenuPopoverView.idealHeight
        popover.contentSize = NSSize(width: MenuPopoverView.width,
                                     height: min(MenuPopoverView.idealHeight, available - 24))
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    /// "Settings" now lives in the menu bar popover.
    @objc func openSettings() {
        DispatchQueue.main.async { [weak self] in self?.showPopover() }
    }
}

/// Small red badge drawn over the menu bar icon.
final class UpdateDotView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.systemRed.cgColor
        layer?.cornerRadius = 3.5
        // A thin ring in the menu bar's colour keeps the dot crisp over the bolt.
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.windowBackgroundColor.withAlphaComponent(0.6).cgColor
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }   // clicks go to the button
}
