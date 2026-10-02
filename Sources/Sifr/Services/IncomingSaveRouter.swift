import Foundation

struct IncomingSaveRequest: Equatable, Sendable {
    let url: URL
    let title: String?
}

enum IncomingSaveParser {
    static func request(from deepLink: URL) -> IncomingSaveRequest? {
        guard deepLink.scheme?.lowercased() == "sifr",
              deepLink.host?.lowercased() == "save",
              let components = URLComponents(url: deepLink, resolvingAgainstBaseURL: false)
        else { return nil }

        let values = Dictionary(
            components.queryItems?.map { ($0.name.lowercased(), $0.value ?? "") } ?? [],
            uniquingKeysWith: { first, _ in first }
        )
        let title = cleaned(values["title"])

        if let rawURL = cleaned(values["url"]), let url = webURL(from: rawURL) {
            return IncomingSaveRequest(url: url, title: title)
        }
        if let text = cleaned(values["text"]), let url = firstWebURL(in: text) {
            return IncomingSaveRequest(url: url, title: title)
        }
        return nil
    }

    static func request(fromSharedText text: String, title: String? = nil) -> IncomingSaveRequest? {
        guard let url = firstWebURL(in: text) else { return nil }
        return IncomingSaveRequest(url: url, title: cleaned(title))
    }

    static func deepLink(for request: IncomingSaveRequest) -> URL? {
        var components = URLComponents()
        components.scheme = "sifr"
        components.host = "save"
        var items = [URLQueryItem(name: "url", value: request.url.absoluteString)]
        if let title = cleaned(request.title) {
            items.append(URLQueryItem(name: "title", value: title))
        }
        components.queryItems = items
        return components.url
    }

    private static func firstWebURL(in text: String) -> URL? {
        if let direct = webURL(from: text) { return direct }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return detector.matches(in: text, options: [], range: range)
            .compactMap(\.url)
            .first(where: isWebURL)
    }

    private static func webURL(from string: String) -> URL? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), isWebURL(url) else { return nil }
        return url
    }

    private static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return false }
        return url.host?.isEmpty == false
    }

    private static func cleaned(_ value: String?) -> String? {
        guard let value else { return nil }
        let result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
}

@MainActor
final class IncomingSaveRouter {
    static let shared = IncomingSaveRouter()

    private var pending: [IncomingSaveRequest] = []

    private init() {}

    @discardableResult
    func enqueue(deepLink: URL) -> Bool {
        guard let request = IncomingSaveParser.request(from: deepLink) else { return false }
        enqueue(request)
        return true
    }

    @discardableResult
    func enqueue(sharedText: String, title: String? = nil) -> Bool {
        guard let request = IncomingSaveParser.request(fromSharedText: sharedText, title: title) else { return false }
        enqueue(request)
        return true
    }

    func drain() -> [IncomingSaveRequest] {
        defer { pending.removeAll() }
        return pending
    }

    private func enqueue(_ request: IncomingSaveRequest) {
        pending.append(request)
        NotificationCenter.default.post(name: .sifrIncomingSave, object: nil)
    }
}
