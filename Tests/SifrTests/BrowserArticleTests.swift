import Foundation
import Testing
@testable import Sifr

struct BrowserArticleTests {
    @Test func verificationPagesCannotBecomeArticles() async throws {
        let extractor = ArticleExtractor()
        let pages = [
            "<html><title>Just a moment...</title><body><script>window._cf_chl_opt = {};</script><p>Enable JavaScript and cookies to continue</p></body></html>",
            "<html><title>Verify you are human</title><body><form id='challenge-form'>Verify you are human before continuing</form></body></html>"
        ]
        for html in pages {
            await #expect(throws: ArticleExtractionError.browserVerificationRequired) {
                _ = try await extractor.extractRenderedPage(html, url: URL(string: "https://example.com/article")!)
            }
        }
    }

    @Test func renderedArticleRemainsReadable() async throws {
        let html = "<html><title>مقال اختبار</title><body><article><h1>مقال اختبار</h1><p>" + String(repeating: "هذا نص المقال بعد اكتمال التحقق في المتصفح. ", count: 20) + "</p></article></body></html>"
        let result = try await ArticleExtractor().extractRenderedPage(html, url: URL(string: "https://example.com/article")!)
        #expect(result.title == "مقال اختبار")
        #expect(result.content.contains("بعد اكتمال التحقق"))
        #expect(!result.readerHTML.isEmpty)
    }
}
