import Foundation

enum ReadingDirection: String, Codable, CaseIterable, Identifiable, Sendable {
    case automatic
    case leftToRight
    case rightToLeft

    var id: Self { self }

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .leftToRight: "Left to right"
        case .rightToLeft: "Right to left"
        }
    }
}

struct ArticleNote: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var text: String
    var createdAt = Date()
}

struct ArticleHighlight: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var text: String
    var note: String = ""
    var createdAt = Date()
}

struct Article: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var url: URL
    var title: String
    var author: String = ""
    var excerpt: String = ""
    var content: String = ""
    var sourceHTML: String = ""
    var readerHTML: String?
    var localDocumentName: String?
    var savedAt = Date()
    var publishedAt: Date?
    var tags: [String] = []
    var folder: String = "Unread"
    var isFavorite = false
    var isArchived = false
    var trashedAt: Date?
    var completedAt: Date?
    var readingProgress = 0.0
    var lastReadAt: Date?
    var direction: ReadingDirection = .automatic
    var notes: [ArticleNote] = []
    var highlights: [ArticleHighlight] = []

    var isCompleted: Bool { completedAt != nil }
    var domain: String { url.host?.replacingOccurrences(of: "www.", with: "") ?? url.absoluteString }
    var wordCount: Int { content.split(whereSeparator: \Character.isWhitespace).count }
    var readingMinutes: Int { max(1, Int(ceil(Double(wordCount) / 220.0))) }
    var speechLanguage: String { resolvedDirection == .rightToLeft ? "ar-SA" : "en-US" }
    var isPDF: Bool { localDocumentName?.lowercased().hasSuffix(".pdf") == true || url.pathExtension.lowercased() == "pdf" }
    var isFacebookLink: Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "facebook.com"
            || host.hasSuffix(".facebook.com")
            || host == "fb.watch"
            || host.hasSuffix(".fb.watch")
    }
    var requiresInteractiveSource: Bool {
        isFacebookLink && content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var resolvedDirection: ReadingDirection {
        guard direction == .automatic else { return direction }
        let sample = (title + " " + content.prefix(800)).unicodeScalars
        let rtl = sample.filter { scalar in
            (0x0590...0x08FF).contains(Int(scalar.value)) ||
            (0xFB1D...0xFDFF).contains(Int(scalar.value)) ||
            (0xFE70...0xFEFF).contains(Int(scalar.value))
        }.count
        let letters = sample.filter { CharacterSet.letters.contains($0) }.count
        return letters > 0 && Double(rtl) / Double(letters) > 0.25 ? .rightToLeft : .leftToRight
    }

    mutating func normalize() {
        tags = Array(Set(tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty })).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        readingProgress = min(max(readingProgress, 0), 1)
        sourceHTML = ""
    }
}
