import AppKit
import SwiftUI

/// Click-to-record shortcut field with key caps, live feedback and quick picks.
struct HotkeyRecorder: View {
    @ObservedObject var settings = AppSettings.shared
    @State private var recording = false
    @State private var liveFlags: NSEvent.ModifierFlags = []
    @State private var nudge: String?
    @State private var eventMonitor: Any?
    @State private var pulse = false
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            field
            Text(nudge ?? (recording
                           ? "Hold a key combo, or press both Shift (or ⌘, ⌥, ⌃) keys together."
                           : settings.hotkey.explanation))
                .font(.callout)
                .foregroundStyle(nudge == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.orange))
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.15), value: nudge)
        }
        .padding(.vertical, 4)
        .onDisappear {
            stopRecording()
            // Don't leave the hand cursor behind if the popover closes mid-hover.
            if hovering { NSCursor.pop(); hovering = false }
        }
    }

    // MARK: Field

    private var field: some View {
        Button(action: { recording ? stopRecording() : startRecording() }) {
            HStack(spacing: 10) {
                if recording {
                    if liveCaps.isEmpty {
                        Image(systemName: "record.circle")
                            .foregroundStyle(.red)
                            .opacity(pulse ? 0.35 : 1)
                        Text("Press your shortcut…")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.secondary)
                    } else {
                        CapsRow(caps: liveCaps, dimmed: true)
                    }
                } else {
                    CapsRow(caps: settings.hotkey.caps, dimmed: false)
                }
                Spacer(minLength: 8)
                Text(recording ? "esc to cancel" : "Click to change")
                    .font(.caption)
                    .foregroundStyle(hovering && !recording ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(recording ? Color.accentColor.opacity(0.10)
                          : hovering ? Color.accentColor.opacity(0.07) : Color.primary.opacity(0.045)))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(recording ? Color.accentColor
                                  : hovering ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.08),
                                  lineWidth: recording ? 2 : hovering ? 1.5 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .onHover { inside in
            hovering = inside
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(.snappy(duration: 0.18), value: recording)
        .animation(.snappy(duration: 0.12), value: liveCaps)
    }

    /// Modifiers currently held while recording, e.g. ["⌥", "⌘"].
    private var liveCaps: [String] { Hotkey.symbols(for: liveFlags) }

    // MARK: Recording

    private func startRecording() {
        recording = true
        settings.isRecordingHotkey = true   // silence the current shortcut meanwhile
        liveFlags = []
        nudge = nil
        withAnimation(.easeInOut(duration: 0.7).repeatForever()) { pulse = true }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            handle(event)
            return nil  // swallow everything while recording
        }
    }

    private func stopRecording() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
        recording = false
        pulse = false
        liveFlags = []
        settings.isRecordingHotkey = false
    }

    private func handle(_ event: NSEvent) {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch event.type {
        case .flagsChanged:
            liveFlags = mods
            // Both sides of one modifier, nothing else held → modifier-pair shortcut.
            let raw = UInt64(event.modifierFlags.rawValue)
            for kind in ModifierKind.allCases where mods == kind.nsFlag {
                let (l, r) = kind.sideMasks
                if raw & l != 0 && raw & r != 0 { finish(.modifierPair(kind)); return }
            }
        case .keyDown:
            if event.keyCode == 53 && mods.isEmpty { stopRecording(); return }   // esc
            let hasRealModifier = !mods.intersection([.command, .option, .control]).isEmpty
            guard hasRealModifier || Hotkey.isFunctionKey(event.keyCode) else {
                nudge = "Add ⌘, ⌥ or ⌃ so normal typing isn't captured."
                NSSound.beep()
                return
            }
            finish(.combo(keyCode: event.keyCode, modifiers: mods.rawValue, keyLabel: Hotkey.keyLabel(for: event)))
        default:
            break
        }
    }

    private func finish(_ hotkey: Hotkey) {
        stopRecording()
        withAnimation(.snappy(duration: 0.2)) { settings.hotkey = hotkey }
    }
}

/// Key caps joined by "+" for modifier pairs, or side by side for combos.
private struct CapsRow: View {
    let caps: [String]
    let dimmed: Bool

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(caps.enumerated()), id: \.offset) { index, cap in
                if index > 0 && caps.count == 2 && cap.hasPrefix("Right") {
                    Text("+").font(.system(size: 14, weight: .medium)).foregroundStyle(.tertiary)
                }
                BigKeyCap(label: cap)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .opacity(dimmed ? 0.7 : 1)
    }
}

private struct BigKeyCap: View {
    let label: String

    var body: some View {
        let parts = label.split(separator: " ", maxSplits: 1).map(String.init)
        let isSided = parts.count == 2 && (parts[0] == "Left" || parts[0] == "Right")
        HStack(spacing: 4) {
            if isSided {
                Text(parts[0].lowercased()).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                Text(parts[1]).font(.system(size: 16, weight: .semibold, design: .rounded))
            } else {
                Text(label).font(.system(size: label.count > 2 ? 13 : 16, weight: .semibold, design: .rounded))
            }
        }
        .padding(.horizontal, 10)
        .frame(minWidth: 34, minHeight: 32)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .shadow(color: .black.opacity(0.18), radius: 0, y: 1.5))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
    }
}
