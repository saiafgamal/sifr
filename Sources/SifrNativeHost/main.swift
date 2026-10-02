import Foundation

private struct SaveMessage: Decodable {
    let url: String
    let title: String?
}

private struct HostResponse: Encodable {
    let ok: Bool
    let message: String
}

@main
struct SifrNativeHost {
    static func main() {
        do {
            let payload = try readMessage()
            let message = try JSONDecoder().decode(SaveMessage.self, from: payload)
            let articleURL = try validatedWebURL(message.url)
            let deepLink = try makeDeepLink(articleURL: articleURL, title: message.title)

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            process.arguments = [deepLink.absoluteString]
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw HostError.openFailed
            }
            try writeResponse(HostResponse(ok: true, message: "Sent to Sifr"))
        } catch {
            try? writeResponse(HostResponse(ok: false, message: error.localizedDescription))
        }
    }

    private static func readMessage() throws -> Data {
        let header = FileHandle.standardInput.readData(ofLength: 4)
        guard header.count == 4 else { throw HostError.invalidMessage }
        let length = header.withUnsafeBytes { raw in
            UInt32(littleEndian: raw.loadUnaligned(as: UInt32.self))
        }
        guard length > 0, length <= 1_048_576 else { throw HostError.invalidMessage }
        let body = FileHandle.standardInput.readData(ofLength: Int(length))
        guard body.count == Int(length) else { throw HostError.invalidMessage }
        return body
    }

    private static func writeResponse(_ response: HostResponse) throws {
        let body = try JSONEncoder().encode(response)
        var length = UInt32(body.count).littleEndian
        let header = withUnsafeBytes(of: &length) { Data($0) }
        FileHandle.standardOutput.write(header)
        FileHandle.standardOutput.write(body)
    }

    private static func validatedWebURL(_ rawValue: String) throws -> URL {
        guard rawValue.utf8.count <= 16_384,
              let url = URL(string: rawValue),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host?.isEmpty == false
        else { throw HostError.invalidURL }
        return url
    }

    private static func makeDeepLink(articleURL: URL, title: String?) throws -> URL {
        var components = URLComponents()
        components.scheme = "sifr"
        components.host = "save"
        var items = [URLQueryItem(name: "url", value: articleURL.absoluteString)]
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            items.append(URLQueryItem(name: "title", value: String(title.prefix(500))))
        }
        components.queryItems = items
        guard let url = components.url else { throw HostError.invalidURL }
        return url
    }
}

private enum HostError: LocalizedError {
    case invalidMessage
    case invalidURL
    case openFailed

    var errorDescription: String? {
        switch self {
        case .invalidMessage: "Chrome sent an invalid message."
        case .invalidURL: "Only valid HTTP and HTTPS article links can be saved."
        case .openFailed: "Sifr could not be opened."
        }
    }
}
