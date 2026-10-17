import PDFKit
import SwiftUI

struct PDFReaderView: NSViewRepresentable {
    let url: URL
    let background: NSColor
    let initialProgress: Double
    let findQuery: String
    let findRequestID: Int
    let findBackwards: Bool
    let onProgress: (Double) -> Void
    let onFindResult: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.backgroundColor = background
        context.coordinator.load(pdfView)
        QuietScrolling.configureRecursively(in: pdfView, allowsHorizontalScrolling: true)
        DispatchQueue.main.async {
            QuietScrolling.configureRecursively(in: pdfView, allowsHorizontalScrolling: true)
        }
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.pageChanged),
            name: .PDFViewPageChanged,
            object: pdfView
        )
        return pdfView
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        context.coordinator.parent = self
        pdfView.backgroundColor = background
        QuietScrolling.configureRecursively(in: pdfView, allowsHorizontalScrolling: true)
        context.coordinator.findIfNeeded(pdfView)
    }

    static func dismantleNSView(_ pdfView: PDFView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: PDFReaderView
        private var handledFindRequestID = 0
        private var matches: [PDFSelection] = []
        private var matchQuery = ""
        private var matchIndex = 0

        init(parent: PDFReaderView) { self.parent = parent }

        func load(_ pdfView: PDFView) {
            guard let document = PDFDocument(url: parent.url) else { return }
            pdfView.document = document
            let pageIndex = min(max(Int(Double(document.pageCount) * parent.initialProgress), 0), max(document.pageCount - 1, 0))
            if let page = document.page(at: pageIndex) { pdfView.go(to: page) }
        }

        func findIfNeeded(_ pdfView: PDFView) {
            guard parent.findRequestID != handledFindRequestID, !parent.findQuery.isEmpty,
                  let document = pdfView.document else { return }
            handledFindRequestID = parent.findRequestID
            if parent.findQuery != matchQuery {
                matchQuery = parent.findQuery
                matches = document.findString(parent.findQuery, withOptions: [.caseInsensitive])
                matchIndex = parent.findBackwards ? max(matches.count - 1, 0) : 0
            } else if !matches.isEmpty {
                let step = parent.findBackwards ? -1 : 1
                matchIndex = (matchIndex + step + matches.count) % matches.count
            }
            if !matches.isEmpty {
                let selection = matches[matchIndex]
                pdfView.setCurrentSelection(selection, animate: true)
                pdfView.go(to: selection)
            }
            parent.onFindResult(!matches.isEmpty)
        }

        @objc func pageChanged(_ notification: Notification) {
            guard let pdfView = notification.object as? PDFView,
                  let document = pdfView.document,
                  let page = pdfView.currentPage else { return }
            let index = document.index(for: page)
            parent.onProgress(Double(index) / Double(max(document.pageCount - 1, 1)))
        }
    }
}
