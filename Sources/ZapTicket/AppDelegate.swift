import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let launcher = LauncherController()
    private let hotkey = HotkeyMonitor()
    private var hotkeyObserver: AnyCancellable?
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpStatusItem()
        launcher.model.openSettings = { [weak self] in self?.openSettings() }

        hotkey.onTrigger = { [weak self] in self?.launcher.toggle() }
        let settings = AppSettings.shared
        applyHotkey(prompt: true)
        // Re-register whenever the shortcut changes, and pause it while recording a new one.
        hotkeyObserver = settings.$hotkey.combineLatest(settings.$isRecordingHotkey)
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applyHotkey(prompt: true) }

        ProjectStore.shared.refresh()
        // Keep the project list warm.
        Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { _ in
            MainActor.assumeIsolated { ProjectStore.shared.refresh() }
        }

        if !AppSettings.shared.isConfigured { openSettings() }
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

    private func showPopover() {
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
