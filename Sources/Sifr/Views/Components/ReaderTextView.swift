import AppKit
import SwiftUI

struct ReaderTextView: NSViewRepresentable {
    let text: String
    let fontSize: Double
    let typeface: ReaderTypeface
    let lineSpacing: Double
    let foreground: NSColor
    let background: NSColor
    let direction: ReadingDirection
    @Binding var selectedText: String
    let onScrollOffset: (Double) -> Void
    let onProgress: (Double) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.contentView.postsBoundsChangedNotifications = true
        QuietScrolling.configure(scrollView, allowsHorizontalScrolling: false)

        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 28, height: 36)
        textView.textContainer?.widthTracksTextView = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.delegate = context.coordinator
        scrollView.documentView = textView
        context.coordinator.textView = textView
        context.coordinator.observe(scrollView.contentView)
        update(textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        scrollView.backgroundColor = background
        QuietScrolling.configure(scrollView, allowsHorizontalScrolling: false)
        if let textView = scrollView.documentView as? NSTextView { update(textView) }
    }

    private func update(_ textView: NSTextView) {
        textView.backgroundColor = background
        textView.textColor = foreground
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.paragraphSpacing = max(10, lineSpacing * 1.5)
        paragraph.baseWritingDirection = direction == .rightToLeft ? .rightToLeft : .leftToRight
        paragraph.alignment = direction == .rightToLeft ? .right : .left
        let font = typeface.nsFont(size: fontSize)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: foreground,
            .paragraphStyle: paragraph
        ]
        if textView.string != text || textView.typingAttributes[.font] as? NSFont != font {
            let previousRange = textView.selectedRange()
            textView.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: attributes))
            if previousRange.location <= text.utf16.count { textView.setSelectedRange(NSRange(location: previousRange.location, length: 0)) }
        } else {
            textView.textStorage?.setAttributes(attributes, range: NSRange(location: 0, length: textView.string.utf16.count))
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ReaderTextView
        weak var textView: NSTextView?
        private weak var observedClipView: NSClipView?

        init(parent: ReaderTextView) { self.parent = parent }

        func observe(_ clipView: NSClipView) {
            observedClipView = clipView
            NotificationCenter.default.addObserver(self, selector: #selector(boundsChanged), name: NSView.boundsDidChangeNotification, object: clipView)
        }

        @objc private func boundsChanged() {
            guard let clipView = observedClipView, let document = textView else { return }
            let scrollable = max(document.bounds.height - clipView.bounds.height, 1)
            let progress = min(max(clipView.bounds.minY / scrollable, 0), 1)
            parent.onScrollOffset(clipView.bounds.minY)
            parent.onProgress(progress)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView, textView.selectedRange().length > 0,
                  let range = Range(textView.selectedRange(), in: textView.string) else {
                parent.selectedText = ""
                return
            }
            parent.selectedText = String(textView.string[range])
        }

        deinit { NotificationCenter.default.removeObserver(self) }
    }
}
