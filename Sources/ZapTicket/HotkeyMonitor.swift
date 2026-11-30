import AppKit
import Carbon.HIToolbox
import CoreGraphics

/// Fires `onTrigger` for the configured hotkey.
/// - Modifier pairs use a listen-only event tap (needs Input Monitoring).
/// - Key combos use RegisterEventHotKey (no permission; the keystroke is consumed).
final class HotkeyMonitor {
    enum State: Equatable { case inactive, active, needsPermission, conflict }

    var onTrigger: () -> Void = {}
    private(set) var state: State = .inactive

    // Event tap (modifier pairs)
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var pairKind: ModifierKind?
    private var armed = true
    private var tainted = false

    // Carbon (combos)
    private var hotKeyRef: EventHotKeyRef?
    private var carbonHandler: EventHandlerRef?

    static var hasInputMonitoring: Bool { CGPreflightListenEventAccess() }
    static func requestInputMonitoring() { CGRequestListenEventAccess() }

    /// Switches to `hotkey`; nil turns everything off (e.g. while recording a new one).
    @discardableResult
    func apply(_ hotkey: Hotkey?) -> State {
        unregisterCombo()
        pairKind = nil
        switch hotkey {
        case nil:
            stopTap()
            state = .inactive
        case .modifierPair(let kind)?:
            pairKind = kind
            armed = true; tainted = false
            state = startTap() ? .active : .needsPermission
        case .combo(let code, let mods, _)?:
            stopTap()
            state = registerCombo(keyCode: code, modifiers: NSEvent.ModifierFlags(rawValue: mods)) ? .active : .conflict
        }
        return state
    }

    // MARK: Modifier pair via event tap

    private func startTap() -> Bool {
        if tap != nil { return true }
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            if let refcon { Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue().handleTap(type, event) }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: CGEventMask(mask), callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        self.tap = tap
        tapSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func stopTap() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tap = nil; tapSource = nil
    }

    private func handleTap(_ type: CGEventType, _ event: CGEvent) {
        guard let kind = pairKind else { return }
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .keyDown:
            if event.flags.contains(kind.cgFlag) { tainted = true }
        case .flagsChanged:
            let raw = event.flags.rawValue
            let (l, r) = kind.sideMasks
            let left = raw & l != 0, right = raw & r != 0
            if !left && !right { armed = true; tainted = false; return }
            let others = event.flags
                .intersection([.maskShift, .maskCommand, .maskControl, .maskAlternate])
                .subtracting(kind.cgFlag)
            if left && right && armed && !tainted && others.isEmpty {
                armed = false
                DispatchQueue.main.async { [onTrigger] in onTrigger() }
            }
        default: break
        }
    }

    // MARK: Key combo via Carbon

    private func registerCombo(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
        if carbonHandler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
                if let userData {
                    let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(userData).takeUnretainedValue()
                    DispatchQueue.main.async { monitor.onTrigger() }
                }
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &carbonHandler)
        }
        var carbonMods: UInt32 = 0
        if modifiers.contains(.command) { carbonMods |= UInt32(cmdKey) }
        if modifiers.contains(.option) { carbonMods |= UInt32(optionKey) }
        if modifiers.contains(.control) { carbonMods |= UInt32(controlKey) }
        if modifiers.contains(.shift) { carbonMods |= UInt32(shiftKey) }
        let id = EventHotKeyID(signature: OSType(0x5A41_5054) /* 'ZAPT' */, id: 1)
        let status = RegisterEventHotKey(UInt32(keyCode), carbonMods, id, GetApplicationEventTarget(), 0, &hotKeyRef)
        return status == noErr
    }

    private func unregisterCombo() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
    }
}
