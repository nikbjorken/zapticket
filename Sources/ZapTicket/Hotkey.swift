import AppKit

/// The shortcut that summons the launcher.
enum Hotkey: Codable, Hashable {
    /// Left + right of the same modifier pressed together (e.g. both Shift keys).
    case modifierPair(ModifierKind)
    /// A regular shortcut like ⌥Space.
    case combo(keyCode: UInt16, modifiers: UInt, keyLabel: String)

    static let `default` = Hotkey.modifierPair(.shift)

    var needsInputMonitoring: Bool {
        if case .modifierPair = self { return true }
        return false
    }

    var modifierFlags: NSEvent.ModifierFlags {
        if case .combo(_, let m, _) = self { return NSEvent.ModifierFlags(rawValue: m) }
        return []
    }

    /// Key caps to draw, in order.
    var caps: [String] {
        switch self {
        case .modifierPair(let kind):
            return ["Left \(kind.symbol)", "Right \(kind.symbol)"]
        case .combo(_, _, let label):
            return Self.symbols(for: modifierFlags) + [label]
        }
    }

    /// Compact form for menus and tooltips, e.g. "⇧ + ⇧" or "⌥Space".
    var shortLabel: String {
        switch self {
        case .modifierPair(let kind): return "\(kind.symbol) + \(kind.symbol)"
        case .combo(_, _, let label): return Self.symbols(for: modifierFlags).joined() + label
        }
    }

    /// Plain-language description shown under the recorder.
    var explanation: String {
        switch self {
        case .modifierPair(let kind): return "Press both \(kind.name) keys at the same time."
        case .combo: return "Press \(caps.joined(separator: " ")) from any app."
        }
    }

    /// Shortcuts macOS itself already uses; we warn but still allow them.
    var systemConflict: String? {
        guard case .combo(let code, _, _) = self else { return nil }
        let m = modifierFlags.intersection([.command, .option, .control, .shift])
        if code == 49 && m == .command { return "⌘Space opens Spotlight unless you change it in System Settings → Keyboard → Keyboard Shortcuts." }
        if code == 49 && m == .control { return "⌃Space switches input sources on many Macs." }
        if code == 49 && m == [.command, .option] { return "⌥⌘Space opens a Finder search window." }
        return nil
    }

    static func symbols(for flags: NSEvent.ModifierFlags) -> [String] {
        var s: [String] = []   // Apple's canonical order: ⌃ ⌥ ⇧ ⌘
        if flags.contains(.control) { s.append("⌃") }
        if flags.contains(.option) { s.append("⌥") }
        if flags.contains(.shift) { s.append("⇧") }
        if flags.contains(.command) { s.append("⌘") }
        return s
    }

    /// Human label for a pressed key.
    static func keyLabel(for event: NSEvent) -> String {
        let special: [UInt16: String] = [
            49: "Space", 36: "↩", 76: "⌤", 48: "⇥", 51: "⌫", 117: "⌦", 53: "⎋",
            123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
            106: "F16", 64: "F17", 79: "F18", 80: "F19", 50: "`",
        ]
        if let s = special[event.keyCode] { return s }
        let chars = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers ?? "?"
        return chars.uppercased()
    }

    static func isFunctionKey(_ keyCode: UInt16) -> Bool {
        [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80].contains(keyCode)
    }
}

enum ModifierKind: String, Codable, CaseIterable {
    case shift, command, option, control

    var symbol: String {
        switch self { case .shift: "⇧"; case .command: "⌘"; case .option: "⌥"; case .control: "⌃" }
    }
    var name: String {
        switch self { case .shift: "Shift"; case .command: "Command"; case .option: "Option"; case .control: "Control" }
    }
    /// Device-dependent bits (NX_DEVICE*KEYMASK) that tell left from right.
    var sideMasks: (left: UInt64, right: UInt64) {
        switch self {
        case .shift: (0x02, 0x04)
        case .command: (0x08, 0x10)
        case .option: (0x20, 0x40)
        case .control: (0x01, 0x2000)
        }
    }
    var cgFlag: CGEventFlags {
        switch self { case .shift: .maskShift; case .command: .maskCommand; case .option: .maskAlternate; case .control: .maskControl }
    }
    var nsFlag: NSEvent.ModifierFlags {
        switch self { case .shift: .shift; case .command: .command; case .option: .option; case .control: .control }
    }
}
