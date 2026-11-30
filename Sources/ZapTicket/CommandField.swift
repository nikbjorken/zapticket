import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The launcher's input. One line with a large font normally; when the text contains
/// line breaks (⌥↩ or a multi-line paste) it becomes a small, scrolling text editor.
struct CommandField: NSViewRepresentable {
    @ObservedObject var model: LauncherModel

    static let singleLineFont = NSFont.systemFont(ofSize: 22, weight: .regular)
    static let editorFont = NSFont.systemFont(ofSize: 15, weight: .regular)
    static let singleLineHeight: CGFloat = 62
    static let maxEditorHeight: CGFloat = 300
    static let placeholder = "Project, issue ID, or ? to search"

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = CommandTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.textContainer?.lineFragmentPadding = 0
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.onPaste = { [weak model] pasteboard in
            MainActor.assumeIsolated { model?.pasteImages(from: pasteboard) ?? false }
        }

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = false
        scroll.hasHorizontalScroller = false
        scroll.scrollerStyle = .overlay
        scroll.documentView = textView

        context.coordinator.textView = textView
        model.focusField = { [weak textView] in
            guard let textView, let window = textView.window else { return }
            window.makeFirstResponder(textView)
            textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        }
        configure(textView, scroll: scroll, coordinator: context.coordinator)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let textView = scroll.documentView as? CommandTextView else { return }
        if textView.string != model.text {
            textView.string = model.text
            textView.setSelectedRange(NSRange(location: (model.text as NSString).length, length: 0))
        }
        configure(textView, scroll: scroll, coordinator: context.coordinator)
    }

    /// Applies single-line vs. editor layout and reports the needed height.
    private func configure(_ textView: CommandTextView, scroll: NSScrollView, coordinator: Coordinator) {
        let multiline = model.isMultiline
        let font = multiline ? Self.editorFont : Self.singleLineFont
        if textView.font != font { textView.font = font }
        textView.typingAttributes[.font] = font
        textView.ghost = multiline ? "" : model.ghost
        textView.placeholder = Self.placeholder
        textView.placeholderFont = font

        guard let container = textView.textContainer, let layout = textView.layoutManager else { return }
        let lineHeight = layout.defaultLineHeight(for: font)
        if multiline {
            // Wrap at the editor's width and scroll vertically.
            textView.isHorizontallyResizable = false
            container.widthTracksTextView = true
            container.containerSize = NSSize(width: scroll.contentSize.width, height: .greatestFiniteMagnitude)
            textView.textContainerInset = NSSize(width: 0, height: 16)
            scroll.hasVerticalScroller = true
        } else {
            // One line that scrolls sideways, vertically centred in the input row.
            textView.isHorizontallyResizable = true
            container.widthTracksTextView = false
            container.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
            textView.textContainerInset = NSSize(width: 0, height: max(0, (Self.singleLineHeight - lineHeight) / 2))
            scroll.hasVerticalScroller = false
        }
        textView.needsDisplay = true

        layout.ensureLayout(for: container)
        let used = layout.usedRect(for: container).height
        let height = multiline
            ? min(max(used + 32, lineHeight * 3 + 32), Self.maxEditorHeight)
            : Self.singleLineHeight
        if abs(model.editorHeight - height) > 0.5 {
            DispatchQueue.main.async { model.editorHeight = height }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let model: LauncherModel
        weak var textView: CommandTextView?
        init(model: LauncherModel) { self.model = model }

        func textDidChange(_ note: Notification) {
            guard let textView = note.object as? NSTextView else { return }
            MainActor.assumeIsolated { model.setText(textView.string) }
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            MainActor.assumeIsolated {
                let multiline = model.isMultiline
                switch selector {
                // In the editor, arrows move the caret; otherwise they move the selection.
                case #selector(NSResponder.moveUp(_:)) where !multiline: model.move(-1)
                case #selector(NSResponder.moveDown(_:)) where !multiline: model.move(1)
                case #selector(NSResponder.insertTab(_:)): model.tab()
                case #selector(NSResponder.insertNewline(_:)): model.submit()
                case #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)),   // ⌥↩
                     #selector(NSResponder.insertLineBreak(_:)):                     // ⌃↩
                    if model.allowsLineBreaks {
                        textView.insertText("\n", replacementRange: textView.selectedRange())
                    } else {
                        model.flashHint("Line breaks work when creating an issue: PROJ Title")
                        model.reject()
                    }
                case #selector(NSResponder.cancelOperation(_:)): model.dismiss()
                default: return false
                }
                return true
            }
        }
    }
}

/// NSTextView that draws a placeholder and the inline project completion,
/// and lets the model take pasted images.
final class CommandTextView: NSTextView {
    var ghost = "" { didSet { if ghost != oldValue { needsDisplay = true } } }
    var placeholder = ""
    var placeholderFont = CommandField.singleLineFont
    var onPaste: (NSPasteboard) -> Bool = { _ in false }

    override func paste(_ sender: Any?) {
        if onPaste(.general) { return }
        pasteAsPlainText(sender)
    }

    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        if onPaste(pboard) { return true }
        return super.readSelection(from: pboard, type: type)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let origin = textContainerOrigin
        if string.isEmpty {
            NSAttributedString(string: placeholder, attributes: [
                .font: placeholderFont, .foregroundColor: NSColor.placeholderTextColor,
            ]).draw(at: origin)
        } else if !ghost.isEmpty, let layout = layoutManager, let container = textContainer {
            let glyphs = layout.glyphRange(for: container)
            let rect = layout.boundingRect(forGlyphRange: glyphs, in: container)
            NSAttributedString(string: ghost, attributes: [
                .font: font ?? placeholderFont, .foregroundColor: NSColor.tertiaryLabelColor,
            ]).draw(at: NSPoint(x: origin.x + rect.maxX, y: origin.y + rect.minY))
        }
    }
}
