import Foundation
import SwiftUI
import Testing
@preconcurrency import WebKit
@testable import Sifr

@MainActor
private final class LoadCountingWebView: WKWebView {
    var documentLoads = 0

    override func loadHTMLString(_ string: String, baseURL: URL?) -> WKNavigation? {
        documentLoads += 1
        return nil
    }
}

struct ReaderUpdateTests {
    @Test @MainActor func highlightsPaintInPlaceAndPreserveScrollPosition() async throws {
        var reader = StructuredReaderWebView(
            bodyHTML: String(repeating: "<p>A passage to highlight.</p>", count: 80),
            baseURL: URL(string: "https://example.com/article")!,
            theme: .paper, typeface: ReaderTypeface(rawValue: "Helvetica Neue"),
            fontSize: 21, lineSpacing: 7, direction: .leftToRight,
            initialProgress: 0, highlightTexts: [],
            findQuery: "", findRequestID: 0, findBackwards: false,
            selectedText: .constant(""), onScrollOffset: { _ in },
            onProgress: { _ in }, onFindResult: { _ in }
        )
        let coordinator = reader.makeCoordinator()
        let configuration = WKWebViewConfiguration()
        for name in ["sifrProgress", "sifrScrollOffset", "sifrSelection"] {
            configuration.userContentController.add(coordinator, name: name)
        }
        defer { configuration.userContentController.removeAllScriptMessageHandlers() }
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 700, height: 500), configuration: configuration)
        webView.navigationDelegate = coordinator
        coordinator.loadIfNeeded(webView)
        for _ in 0..<100 {
            if !webView.isLoading,
               (try? await webView.evaluateJavaScript("typeof window.sifrSetHighlights === 'function'")) as? Bool == true { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        try await Task.sleep(for: .milliseconds(250))
        _ = try await webView.evaluateJavaScript("window.scrollTo(0, 600); window.originalArticle = document.querySelector('article'); true;")
        let before = try await webView.evaluateJavaScript("window.scrollY") as? Double
        // Represent the parent update caused by saving a highlight.
        reader = StructuredReaderWebView(
            bodyHTML: reader.bodyHTML, baseURL: reader.baseURL, theme: reader.theme,
            typeface: reader.typeface, fontSize: reader.fontSize, lineSpacing: reader.lineSpacing,
            direction: reader.direction, initialProgress: 0, highlightTexts: ["passage"],
            findQuery: "", findRequestID: 0, findBackwards: false,
            selectedText: .constant(""), onScrollOffset: { _ in },
            onProgress: { _ in }, onFindResult: { _ in }
        )
        coordinator.parent = reader
        coordinator.loadIfNeeded(webView)
        let sameDocument = try await webView.evaluateJavaScript("window.originalArticle === document.querySelector('article')") as? Bool
        let count = try await webView.evaluateJavaScript("CSS.highlights.get('sifr-saved').size") as? Int
        let after = try await webView.evaluateJavaScript("window.scrollY") as? Double
        #expect(sameDocument == true)
        #expect(count == 80)
        #expect(before == 600)
        #expect(after == before)
    }

    @Test @MainActor func savingAndRemovingHighlightsDoesNotReloadArticle() {
        func reader(_ highlights: [String]) -> StructuredReaderWebView {
            StructuredReaderWebView(
                bodyHTML: "<p>A passage to highlight.</p>",
                baseURL: URL(string: "https://example.com/article")!,
                theme: .paper, typeface: ReaderTypeface(rawValue: "Helvetica Neue"),
                fontSize: 21, lineSpacing: 7, direction: .leftToRight,
                initialProgress: 0.4, highlightTexts: highlights,
                findQuery: "", findRequestID: 0, findBackwards: false,
                selectedText: .constant(""), onScrollOffset: { _ in },
                onProgress: { _ in }, onFindResult: { _ in }
            )
        }
        let coordinator = reader([]).makeCoordinator()
        let webView = LoadCountingWebView()
        coordinator.loadIfNeeded(webView)
        #expect(webView.documentLoads == 1)
        coordinator.parent = reader(["passage"])
        coordinator.loadIfNeeded(webView)
        #expect(webView.documentLoads == 1)
        coordinator.parent = reader([])
        coordinator.loadIfNeeded(webView)
        #expect(webView.documentLoads == 1)
    }
}
