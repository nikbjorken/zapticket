import AppKit
import SwiftUI

/// Borderless floating panel that can take keyboard focus without activating the app,
/// so the frontmost app doesn't flicker when the launcher appears.
final class LauncherPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .modalPanel
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false   // SwiftUI draws the shadow
        hidesOnDeactivate = false
        isMovable = false
        animationBehavior = .none
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// A menu-bar-only app has no Edit menu, so ⌘A/C/V/X/Z would do nothing.
    /// Route them to the text field ourselves.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard mods == .command || mods == [.command, .shift],
              let key = event.charactersIgnoringModifiers?.lowercased()
        else { return super.performKeyEquivalent(with: event) }

        let action: Selector?
        switch (key, mods.contains(.shift)) {
        case ("a", false): action = #selector(NSText.selectAll(_:))
        case ("c", false): action = #selector(NSText.copy(_:))
        case ("v", false): action = #selector(NSText.paste(_:))
        case ("x", false): action = #selector(NSText.cut(_:))
        case ("z", false): action = Selector(("undo:"))
        case ("z", true): action = Selector(("redo:"))
        default: action = nil
        }
        if let action, NSApp.sendAction(action, to: nil, from: self) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class LauncherController: NSObject, NSWindowDelegate {
    let model = LauncherModel()
    private let presentation = PresentationState()
    private let panel: LauncherPanel
    private var hideGeneration = 0
    private(set) var isShown = false

    private static let size = NSSize(width: LauncherView.width + 2 * LauncherView.shadowMargin,
                                     height: 600 + 2 * LauncherView.shadowMargin)

    override init() {
        panel = LauncherPanel(contentRect: NSRect(origin: .zero, size: Self.size))
        super.init()
        let host = NSHostingView(rootView: LauncherView(model: model, presentation: presentation))
        host.sizingOptions = []
        panel.contentView = host
        panel.delegate = self
        model.dismiss = { [weak self] in self?.hide() }
    }

    func toggle() { isShown ? hide() : show() }

    func show() {
        hideGeneration += 1
        isShown = true
        ProjectStore.shared.refresh(maxAge: 300)
        model.prepareForShow()

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        if let vf = screen?.visibleFrame {
            // Card top 24pt below the 18% line (as before); the panel extends above it by the shadow margin.
            let top = vf.maxY - vf.height * 0.18 - 24 + LauncherView.shadowMargin
            panel.setFrame(NSRect(x: vf.midX - Self.size.width / 2, y: top - Self.size.height,
                                  width: Self.size.width, height: Self.size.height), display: false)
        }

        presentation.visible = false
        panel.alphaValue = 1
        panel.makeKeyAndOrderFront(nil)
        model.focusField()
        withAnimation(.snappy(duration: 0.2, extraBounce: 0.04)) { presentation.visible = true }
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        hideGeneration += 1
        let generation = hideGeneration
        withAnimation(.easeIn(duration: 0.09)) { presentation.visible = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, self.hideGeneration == generation else { return }
            self.panel.orderOut(nil)
        }
    }

    // Clicking anywhere else dismisses, like Spotlight.
    func windowDidResignKey(_ notification: Notification) { hide() }
}
