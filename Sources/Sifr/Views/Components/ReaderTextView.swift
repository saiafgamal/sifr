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
    let initialProgress: Double
    let highlightTexts: [String]
    let highlightBackground: NSColor
    let highlightForeground: NSColor
    let findQuery: String
    let findRequestID: Int
    let findBackwards: Bool
    @Binding var selectedText: String
    let onScrollOffset: (Double) -> Void
    let onProgress: (Double) -> Void
    let onFindResult: (Bool) -> Void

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
        update(textView, coordinator: context.coordinator)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        scrollView.backgroundColor = background
        QuietScrolling.configure(scrollView, allowsHorizontalScrolling: false)
        if let textView = scrollView.documentView as? NSTextView {
            update(textView, coordinator: context.coordinator)
            context.coordinator.findIfNeeded(textView)
        }
    }

    private func update(_ textView: NSTextView, coordinator: Coordinator) {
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
        let textChanged = textView.string != text
        if textChanged || textView.typingAttributes[.font] as? NSFont != font {
            if textChanged { coordinator.isRestoring = true }
            let previousRange = textView.selectedRange()
            textView.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: attributes))
            if previousRange.location <= text.utf16.count { textView.setSelectedRange(NSRange(location: previousRange.location, length: 0)) }
            if textChanged { coordinator.restoreScroll(progress: initialProgress) }
        } else {
            textView.textStorage?.setAttributes(attributes, range: NSRange(location: 0, length: textView.string.utf16.count))
        }
        guard let storage = textView.textStorage, !highlightTexts.isEmpty else { return }
        for phrase in highlightTexts where !phrase.isEmpty {
            for range in text.ranges(of: phrase) {
                storage.addAttributes(
                    [.backgroundColor: highlightBackground, .foregroundColor: highlightForeground],
                    range: NSRange(range, in: text)
                )
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ReaderTextView
        weak var textView: NSTextView?
        private weak var observedClipView: NSClipView?
        private var handledFindRequestID: Int
        var isRestoring = false

        init(parent: ReaderTextView) {
            self.parent = parent
            handledFindRequestID = parent.findRequestID
        }

        func observe(_ clipView: NSClipView) {
            observedClipView = clipView
            NotificationCenter.default.addObserver(self, selector: #selector(boundsChanged), name: NSView.boundsDidChangeNotification, object: clipView)
        }

        @objc private func boundsChanged() {
            guard !isRestoring, let clipView = observedClipView, let document = textView else { return }
            parent.onScrollOffset(clipView.bounds.minY)
            let scrollable = document.bounds.height - clipView.bounds.height
            guard scrollable > 0 else { return }
            parent.onProgress(min(max(clipView.bounds.minY / scrollable, 0), 1))
        }

        func restoreScroll(progress: Double) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { isRestoring = false }
                for _ in 0..<10 where (observedClipView?.bounds.height ?? 0) <= 0 {
                    try? await Task.sleep(for: .milliseconds(16))
                }
                guard let textView, let clipView = observedClipView, clipView.bounds.height > 0 else { return }
                let scrollable = max(textView.bounds.height - clipView.bounds.height, 0)
                clipView.scroll(to: NSPoint(x: 0, y: scrollable * min(max(progress, 0), 1)))
                textView.enclosingScrollView?.reflectScrolledClipView(clipView)
                parent.onScrollOffset(clipView.bounds.minY)
            }
        }

        func findIfNeeded(_ textView: NSTextView) {
            guard parent.findRequestID != handledFindRequestID, !parent.findQuery.isEmpty else { return }
            handledFindRequestID = parent.findRequestID
            let text = textView.string as NSString
            let selected = textView.selectedRange()
            var options: NSString.CompareOptions = [.caseInsensitive]
            if parent.findBackwards { options.insert(.backwards) }
            let searchRange = parent.findBackwards
                ? NSRange(location: 0, length: selected.location)
                : NSRange(location: NSMaxRange(selected), length: text.length - NSMaxRange(selected))
            var found = text.range(of: parent.findQuery, options: options, range: searchRange)
            if found.location == NSNotFound { found = text.range(of: parent.findQuery, options: options) }
            let hit = found.location != NSNotFound
            if hit {
                textView.setSelectedRange(found)
                textView.scrollRangeToVisible(found)
                textView.showFindIndicator(for: found)
            }
            Task { @MainActor [weak self] in self?.parent.onFindResult(hit) }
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
