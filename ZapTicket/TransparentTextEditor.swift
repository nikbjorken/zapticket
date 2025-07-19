// MARK: - Transparent Multi-line Text Editor

import SwiftUI
struct TransparentTextEditor: NSViewRepresentable {
    @Binding var text: String
    var isFocused: Bool = true // To manage focus state
    var font: NSFont = .systemFont(ofSize: 22) // Allow custom font
    var textColor: NSColor = .labelColor // Allow custom text color
    var onCommit: () -> Void // For handling Enter key
    var onTab: () -> Void // For handling Tab key

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView

        textView.delegate = context.coordinator
        textView.font = font
        textView.textColor = textColor
        textView.isRichText = false
        textView.textContainerInset = NSSize(width: 0, height: 0) // Adjust if needed

        // --- Crucial transparency settings ---
        textView.drawsBackground = false
        textView.backgroundColor = .clear // Ensure background color is clear
        // REMOVED: textView.isOpaque = false // This caused the error

        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear // Ensure scroll view background color is clear
        // REMOVED: scrollView.isOpaque = false // This caused the error

        // This is often also needed for the content view within the scroll view
        if let clipView = scrollView.contentView as? NSClipView {
            clipView.drawsBackground = false
            clipView.backgroundColor = .clear
            // REMOVED: clipView.isOpaque = false // This caused the error
        }
        // --- End crucial transparency settings ---

        // Set the text
        textView.string = text

        // Set the focus
        if isFocused {
            DispatchQueue.main.async {
                textView.window?.makeFirstResponder(textView)
            }
        }
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        let textView = nsView.documentView as! NSTextView
        // Only update if the text has changed externally to prevent cursor jumps
        if textView.string != text {
            textView.string = text
        }

        // Apply focus state changes
        if isFocused {
            DispatchQueue.main.async { // Ensure focus operation is on main thread after view hierarchy is ready
                textView.window?.makeFirstResponder(textView)
            }
        } else {
            // Remove focus if it was focused and now needs to be unfocused
            if textView.window?.firstResponder == textView {
                textView.window?.makeFirstResponder(nil)
            }
        }
        context.coordinator.parent = self
        // Ensure font and text color are updated if they change
        textView.font = font
        textView.textColor = textColor
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: TransparentTextEditor

        init(_ parent: TransparentTextEditor) {
            self.parent = parent
        }

        // Keep SwiftUI's @Binding in sync with NSTextView's text
        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
        }
        
        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onCommit()
                return true
            } else if commandSelector == #selector(NSResponder.insertTab(_:)) {
                parent.onTab()
                return true
            }
            return false
        }
    }
}
