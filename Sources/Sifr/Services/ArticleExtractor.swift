import Foundation
import PDFKit
import Readability
import SwiftSoup

struct ExtractedArticle: Sendable {
    let title: String
    let author: String
    let excerpt: String
    let content: String
    let html: String
    let readerHTML: String
    let documentData: Data?
    let documentExtension: String?
    let finalURL: URL
}

enum ArticleExtractionError: LocalizedError, Equatable {
    case invalidResponse
    case emptyPage
    case browserVerificationRequired

    var errorDescription: String? {
        switch self {
        case .invalidResponse: "The page did not return a readable web response."
        case .emptyPage: "No readable article text was found. The link was saved and can be refreshed later."
        case .browserVerificationRequired: "This site needs browser verification. Complete the check in the browser, then save the loaded article."
        }
    }
}

actor ArticleExtractor {
    func extract(from url: URL) async throws -> ExtractedArticle {
        var request = URLRequest(url: url)
        request.timeoutInterval = 25
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Version/18.0 Safari/605.1.15 Sifr/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse,
           http.value(forHTTPHeaderField: "cf-mitigated")?.lowercased() == "challenge" || [401, 403].contains(http.statusCode) {
            throw ArticleExtractionError.browserVerificationRequired
        }
        guard let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode) else {
            throw ArticleExtractionError.invalidResponse
        }
        let finalURL = http.url ?? url
        let html = Self.decodeHTML(data, headerCharset: http.textEncodingName)
        guard !html.isEmpty else { throw ArticleExtractionError.emptyPage }

        let isPDF = http.mimeType?.lowercased() == "application/pdf" || data.starts(with: Data("%PDF".utf8))
        if isPDF {
            guard let document = PDFDocument(data: data) else { throw ArticleExtractionError.emptyPage }
            let content = (0..<document.pageCount).compactMap { document.page(at: $0)?.string }.joined(separator: "\n\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !content.isEmpty else { throw ArticleExtractionError.emptyPage }
            let attributes = document.documentAttributes ?? [:]
            let title = (attributes[PDFDocumentAttribute.titleAttribute] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let author = (attributes[PDFDocumentAttribute.authorAttribute] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let fallbackTitle = humanizedDocumentName(url.deletingPathExtension().lastPathComponent)
            return ExtractedArticle(
                title: title?.isEmpty == false ? title! : fallbackTitle,
                author: author,
                excerpt: String(content.prefix(280)),
                content: content,
                html: "",
                readerHTML: "",
                documentData: data,
                documentExtension: "pdf",
                finalURL: finalURL
            )
        }

        return try await extractRenderedPage(html, url: finalURL)
    }

    nonisolated static func decodeHTML(_ data: Data, headerCharset: String?) -> String {
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        var names: [String] = []
        if let headerCharset { names.append(headerCharset) }
        let head = String(data: data.prefix(2048), encoding: .isoLatin1) ?? ""
        if let match = head.range(of: #"charset=["']?([A-Za-z0-9._-]+)"#, options: [.regularExpression, .caseInsensitive]) {
            names.append(String(head[match].drop(while: { $0 != "=" }).dropFirst()).trimmingCharacters(in: CharacterSet(charactersIn: "\"'")))
        }
        for name in names {
            let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            guard cf != kCFStringEncodingInvalidId else { continue }
            let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
            if let decoded = String(data: data, encoding: encoding) { return decoded }
        }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }

    func extractRenderedPage(_ html: String, url: URL) async throws -> ExtractedArticle {
        guard !Self.isVerificationPage(html) else { throw ArticleExtractionError.browserVerificationRequired }
        let cleaned = HTMLTextExtractor.extractReadable(html, baseURL: url)
        guard !cleaned.content.isEmpty else { throw ArticleExtractionError.emptyPage }
        let offlineReaderHTML = await cacheReaderImages(in: cleaned.readerHTML, baseURL: url)
        return ExtractedArticle(
            title: cleaned.title,
            author: cleaned.author,
            excerpt: String(cleaned.content.prefix(280)),
            content: cleaned.content,
            html: html,
            readerHTML: offlineReaderHTML,
            documentData: nil,
            documentExtension: nil,
            finalURL: url
        )
    }

    nonisolated static func isVerificationPage(_ html: String) -> Bool {
        let lowered = html.lowercased()
        if lowered.contains("window._cf_chl_opt") || lowered.contains("id=\"challenge-form\"") || lowered.contains("id='challenge-form'") { return true }
        let title = (try? SwiftSoup.parse(html).title().lowercased()) ?? ""
        return ["just a moment", "verify you are human", "attention required! | cloudflare", "access denied", "security verification"].contains { title.contains($0) }
    }

    private func humanizedDocumentName(_ filename: String) -> String {
        let words = filename
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .split(whereSeparator: \Character.isWhitespace)
            .joined(separator: " ")
        guard !words.isEmpty else { return "Untitled Document" }
        return words == words.lowercased() ? words.capitalized : words
    }

    private func cacheReaderImages(in html: String, baseURL: URL) async -> String {
        guard let document = try? SwiftSoup.parseBodyFragment(html),
              let body = document.body(),
              let imageElements = try? body.select("img[src]") else { return html }

        var urls: [URL] = []
        for element in imageElements.prefix(48) {
            guard let source = try? element.attr("src"),
                  let url = URL(string: source, relativeTo: baseURL)?.absoluteURL,
                  ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { continue }
            if !urls.contains(url) { urls.append(url) }
        }

        let cached: [String: String] = await withTaskGroup(of: (String, String?).self, returning: [String: String].self) { group in
            for url in urls {
                group.addTask {
                    var request = URLRequest(url: url)
                    request.timeoutInterval = 15
                    request.setValue("Mozilla/5.0 Sifr/0.2", forHTTPHeaderField: "User-Agent")
                    do {
                        let (data, response) = try await URLSession.shared.data(for: request)
                        guard data.count >= 256, data.count <= 8_000_000,
                              let http = response as? HTTPURLResponse,
                              (200..<300).contains(http.statusCode),
                              let mime = http.mimeType, mime.lowercased().hasPrefix("image/") else {
                            return (url.absoluteString, nil)
                        }
                        return (url.absoluteString, "data:\(mime);base64,\(data.base64EncodedString())")
                    } catch {
                        return (url.absoluteString, nil)
                    }
                }
            }
            var results: [String: String] = [:]
            var totalBytes = 0
            for await (url, dataURL) in group {
                guard let dataURL else { continue }
                totalBytes += dataURL.utf8.count
                if totalBytes <= 24_000_000 { results[url] = dataURL }
            }
            return results
        }

        for element in imageElements {
            if (try? element.attr("src"))?.lowercased().hasPrefix("data:image/") == true { continue }
            guard let source = try? element.attr("src"),
                  let url = URL(string: source, relativeTo: baseURL)?.absoluteURL else {
                _ = try? element.remove()
                continue
            }
            if let dataURL = cached[url.absoluteString] {
                _ = try? element.attr("src", dataURL)
            } else {
                _ = try? element.remove()
            }
        }
        return (try? body.html()) ?? html
    }
}

enum HTMLTextExtractor {
    static func extractReadable(_ html: String, baseURL: URL?) -> (title: String, author: String, content: String, readerHTML: String) {
        do {
            var options = ReadabilityOptions()
            options.keepClasses = false
            let preparedHTML = removingObviousPageChrome(from: html)
            let result = try Readability(html: preparedHTML, baseURL: baseURL, options: options).parse()
            let title = decodeEntities(stripTags(result.title)).trimmingCharacters(in: .whitespacesAndNewlines)
            let author = decodeEntities(stripTags(result.byline ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
            let focusedHTML = trimmingNewsletterPreamble(from: result.content)
            let structuredHTML = repairingStandaloneBrandHeadings(in: focusedHTML)
            let focusedText = (try? SwiftSoup.parseBodyFragment(structuredHTML).text()) ?? result.textContent
            let content = normalizedText(focusedText, title: title)
            let readerHTML = sanitizeReaderHTML(structuredHTML, title: title)

            if !content.isEmpty, !readerHTML.isEmpty {
                return (title.isEmpty ? "Untitled Article" : title, author, content, readerHTML)
            }
        } catch {
            // Some pages are too short or too script-dependent for Readability.
            // Retain the lightweight extractor so saving the URL still succeeds.
        }
        return extract(html)
    }

    private static func removingObviousPageChrome(from html: String) -> String {
        guard let document = try? SwiftSoup.parse(html) else { return html }
        let selectors = [
            "nav", "footer", "form", "dialog", "[role=navigation]", "[role=dialog]",
            "[aria-modal=true]", "[class*=cookie]", "[id*=cookie]", "[class*=consent]",
            "[id*=consent]", "[class*=breadcrumb]", "[id*=breadcrumb]",
            "[id*=newsletter]", "[class*=subscribe]", "[id*=subscribe]"
        ]
        for selector in selectors {
            _ = try? document.select(selector).remove()
        }
        return (try? document.outerHtml()) ?? html
    }

    private static func trimmingNewsletterPreamble(from html: String) -> String {
        let lowered = html.lowercased()
        let markers = ["to the main topic:", "main topic:"]
        guard let markerRange = markers.compactMap({ lowered.range(of: $0) }).min(by: { $0.lowerBound < $1.lowerBound }) else {
            return html
        }

        let markerOffset = lowered.distance(from: lowered.startIndex, to: markerRange.lowerBound)
        guard markerOffset < min(8_000, max(lowered.count / 3, 1_500)) else { return html }

        let suffix = lowered[markerRange.upperBound...]
        let closingRanges = ["</p>", "</div>", "</h1>", "</h2>", "</h3>"]
            .compactMap { suffix.range(of: $0) }
        guard let closingRange = closingRanges.min(by: { $0.lowerBound < $1.lowerBound }) else { return html }
        let cutOffset = lowered.distance(from: lowered.startIndex, to: closingRange.upperBound)
        let cutIndex = html.index(html.startIndex, offsetBy: cutOffset)
        return String(html[cutIndex...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func repairingStandaloneBrandHeadings(in html: String) -> String {
        guard let document = try? SwiftSoup.parseBodyFragment(html),
              let body = document.body(),
              (try? body.select("h2, h3").count) ?? 0 >= 2,
              let paragraphs = try? body.select("p") else { return html }

        for paragraph in paragraphs {
            guard let rawLabel = try? paragraph.text() else { continue }
            let label = rawLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            let words = label.split(whereSeparator: \.isWhitespace)
            let isCompactLatinLabel = !label.isEmpty
                && label.count <= 48
                && words.count <= 5
                && label.range(of: "^[A-Za-z0-9&+.-]+(?: [A-Za-z0-9&+.-]+)*$", options: .regularExpression) != nil
                && words.allSatisfy { word in
                    guard let first = word.first else { return false }
                    return !first.isLetter || first.isUppercase
                }
            guard isCompactLatinLabel,
                  let previous = try? paragraph.previousElementSibling(), previous.tagName() == "p",
                  let next = try? paragraph.nextElementSibling(), next.tagName() == "p",
                  ((try? previous.text().count) ?? 0) > 70,
                  ((try? next.text().count) ?? 0) > 70 else { continue }
            _ = try? paragraph.tagName("h2")
        }
        return (try? body.html()) ?? html
    }

    static func extract(_ html: String) -> (title: String, author: String, content: String, readerHTML: String) {
        let title = metaContent(in: html, property: "og:title")
            ?? firstMatch("<title[^>]*>(.*?)</title>", in: html)
            ?? "Untitled Article"
        let author = metaContent(in: html, property: "author")
            ?? metaContent(in: html, property: "article:author")
            ?? ""

        var body = firstMatch("<article[^>]*>(.*?)</article>", in: html)
            ?? firstMatch("<main[^>]*>(.*?)</main>", in: html)
            ?? firstMatch("<body[^>]*>(.*?)</body>", in: html)
            ?? html
        let cleanTitle = decodeEntities(stripTags(title)).trimmingCharacters(in: .whitespacesAndNewlines)
        let readerHTML = sanitizeReaderHTML(body, title: cleanTitle)
        body = replacing("<(script|style|svg|nav|footer|form|aside)[^>]*>.*?</\\1>", in: body, with: " ")
        body = replacing("<(br|/p|/div|/li|/h[1-6]|/blockquote)[^>]*>", in: body, with: "\n")
        body = replacing("<[^>]+>", in: body, with: " ")
        body = decodeEntities(body)
        let content = normalizedText(body, title: cleanTitle)
        return (cleanTitle, decodeEntities(stripTags(author)), content, readerHTML)
    }

    private static func normalizedText(_ source: String, title: String) -> String {
        let lines = decodeEntities(source).components(separatedBy: .newlines)
            .map { $0.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 1 }
        var contentLines = lines
        if let first = contentLines.first,
           first.compare(title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
            contentLines.removeFirst()
        }
        return contentLines.joined(separator: "\n\n")
            .replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func sanitizeReaderHTML(_ source: String, title: String) -> String {
        var result = source
        result = replacing("<!--[\\s\\S]*?-->", in: result, with: "")
        result = replacing("<(script|style|svg|nav|footer|form|aside|noscript|iframe|canvas|button)[^>]*>[\\s\\S]*?</\\1>", in: result, with: "")
        result = replacing("<(input|select|textarea|video|audio|source|link|meta)[^>]*>", in: result, with: "")
        result = replacing("\\s(?:class|id|style|role|tabindex|srcset|sizes|loading|decoding|data-[A-Za-z0-9_-]+|aria-[A-Za-z0-9_-]+|on[A-Za-z]+)=(?:\"[^\"]*\"|'[^']*'|[^\\s>]+)", in: result, with: "")
        result = replacing("<div(?:\\s[^>]*)?>", in: result, with: "<section>")
        result = replacing("</div>", in: result, with: "</section>")
        result = replacing("<(span|font)(?:\\s[^>]*)?>", in: result, with: "")
        result = replacing("</(span|font)>", in: result, with: "")

        if let firstHeading = firstMatch("<h1[^>]*>(.*?)</h1>", in: result) {
            let headingText = decodeEntities(stripTags(firstHeading)).trimmingCharacters(in: .whitespacesAndNewlines)
            if headingText.compare(title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
                result = replacing("<h1[^>]*>[\\s\\S]*?</h1>", in: result, with: "")
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func metaContent(in html: String, property: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: property)
        return firstMatch("<meta[^>]+(?:property|name)=[\\\"']\(escaped)[\\\"'][^>]+content=[\\\"'](.*?)[\\\"'][^>]*>", in: html)
            ?? firstMatch("<meta[^>]+content=[\\\"'](.*?)[\\\"'][^>]+(?:property|name)=[\\\"']\(escaped)[\\\"'][^>]*>", in: html)
    }

    private static func firstMatch(_ pattern: String, in source: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: source) else { return nil }
        return String(source[range])
    }

    private static func replacing(_ pattern: String, in source: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return source }
        return regex.stringByReplacingMatches(in: source, range: NSRange(source.startIndex..., in: source), withTemplate: replacement)
    }

    private static func stripTags(_ source: String) -> String { replacing("<[^>]+>", in: source, with: "") }

    private static func decodeEntities(_ source: String) -> String {
        var result = source
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'"]
        for (entity, value) in entities { result = result.replacingOccurrences(of: entity, with: value) }
        if let regex = try? NSRegularExpression(pattern: "&#(x?[0-9A-Fa-f]+);") {
            let matches = regex.matches(in: result, range: NSRange(result.startIndex..., in: result))
            for match in matches.reversed() {
                guard let wholeRange = Range(match.range(at: 0), in: result),
                      let valueRange = Range(match.range(at: 1), in: result) else { continue }
                let raw = String(result[valueRange])
                let radix = raw.lowercased().hasPrefix("x") ? 16 : 10
                let digits = radix == 16 ? String(raw.dropFirst()) : raw
                guard let value = UInt32(digits, radix: radix), let scalar = UnicodeScalar(value) else { continue }
                result.replaceSubrange(wholeRange, with: String(Character(scalar)))
            }
        }
        return result
    }
}
