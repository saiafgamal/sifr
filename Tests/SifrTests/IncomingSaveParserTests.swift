import Foundation
import Testing
@testable import Sifr

struct IncomingSaveParserTests {
    @Test func parsesEncodedSaveDeepLink() throws {
        let article = URL(string: "https://example.com/read?id=42&lang=ar")!
        let deepLink = try #require(IncomingSaveParser.deepLink(
            for: IncomingSaveRequest(url: article, title: "A useful article")
        ))

        let request = try #require(IncomingSaveParser.request(from: deepLink))
        #expect(request.url == article)
        #expect(request.title == "A useful article")
    }

    @Test func findsURLInsideSharedMessageText() throws {
        let request = try #require(IncomingSaveParser.request(
            fromSharedText: "اقرأ هذا لاحقاً: https://example.com/ar/article شكراً"
        ))
        #expect(request.url.absoluteString == "https://example.com/ar/article")
    }

    @Test func rejectsUnsafeAndMalformedInputs() {
        #expect(IncomingSaveParser.request(from: URL(string: "sifr://save?url=file:///tmp/private")!) == nil)
        #expect(IncomingSaveParser.request(from: URL(string: "sifr://save?text=no-link-here")!) == nil)
        #expect(IncomingSaveParser.request(from: URL(string: "https://example.com")!) == nil)
    }
}
