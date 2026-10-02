import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class LibraryStore {
    private(set) var articles: [Article] = []
    var isFetching = false
    var statusMessage: String?
    var lastError: String?
    var browserArticleID: Article.ID?

    private let fileURL: URL
    private let extractor = ArticleExtractor()
    private var loadFailed = false
    private var recoveredFromBackup = false

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultLibraryURL()
        load()
    }

    var tags: [String] {
        Array(Set(articles.filter { $0.trashedAt == nil }.flatMap(\.tags))).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    var folders: [String] {
        let builtInFolders = ["", "unread", "archive", "starred", "liked"]
        return Array(Set(articles.filter { $0.trashedAt == nil }.map(\.folder).filter { !builtInFolders.contains($0.lowercased()) }))
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func articles(in section: LibrarySection, search: String = "") -> [Article] {
        let sectionFiltered = articles.filter { article in
            if article.trashedAt != nil { return section == .trash }
            return switch section {
            case .inbox: !article.isArchived && !article.isCompleted
            case .reading: !article.isArchived && !article.isCompleted && article.readingProgress > 0
            case .completed: article.isCompleted
            case .favorites: article.isFavorite
            case .archive: article.isArchived
            case .trash: false
            case .all: true
            case .tag(let tag): article.tags.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
            case .folder(let folder): article.folder.caseInsensitiveCompare(folder) == .orderedSame
            }
        }
        let searchPool = search.isEmpty ? sectionFiltered : articles.filter { $0.trashedAt == nil }
        let searched = search.isEmpty ? searchPool : searchPool.filter {
            $0.title.localizedCaseInsensitiveContains(search) ||
            $0.author.localizedCaseInsensitiveContains(search) ||
            $0.domain.localizedCaseInsensitiveContains(search) ||
            $0.folder.localizedCaseInsensitiveContains(search) ||
            $0.tags.contains { $0.localizedCaseInsensitiveContains(search) } ||
            $0.content.localizedCaseInsensitiveContains(search) ||
            $0.notes.contains { $0.text.localizedCaseInsensitiveContains(search) } ||
            $0.highlights.contains {
                $0.text.localizedCaseInsensitiveContains(search) ||
                $0.note.localizedCaseInsensitiveContains(search)
            }
        }
        return searched.sorted { lhs, rhs in
            if lhs.savedAt != rhs.savedAt { return lhs.savedAt > rhs.savedAt }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    func article(id: Article.ID?) -> Article? {
        guard let id else { return nil }
        return articles.first { $0.id == id }
    }

    func add(url: URL, tags: [String] = []) async -> Article.ID {
        if let existing = articles.first(where: { normalizedURL($0.url) == normalizedURL(url) }) {
            if !tags.isEmpty {
                setTags(existing.id, tags: existing.tags + tags)
            }
            statusMessage = "Already in your library"
            return existing.id
        }
        var article = Article(url: url, title: url.host ?? url.absoluteString, tags: tags)
        article.normalize()
        articles.insert(article, at: 0)
        persist()
        await refresh(article.id)
        return article.id
    }

    func refresh(_ id: Article.ID) async {
        guard let article = article(id: id) else { return }
        isFetching = true
        lastError = nil
        defer { isFetching = false }
        do {
            let result = try await extractor.extract(from: article.url)
            mutate(id) { updated in
                if !result.title.isEmpty { updated.title = result.title }
                updated.author = result.author
                updated.excerpt = result.excerpt
                updated.content = result.content
                updated.sourceHTML = result.html
                updated.readerHTML = result.readerHTML
                if let data = result.documentData, let fileExtension = result.documentExtension {
                    updated.localDocumentName = saveDocument(data, id: id, fileExtension: fileExtension)
                }
            }
            statusMessage = "Saved for offline reading"
        } catch ArticleExtractionError.browserVerificationRequired {
            browserArticleID = id
        } catch {
            lastError = error.localizedDescription
        }
    }

    func saveBrowserArticle(_ id: Article.ID, html: String, loadedURL: URL) async throws {
        guard article(id: id) != nil else { return }
        let result = try await extractor.extractRenderedPage(html, url: loadedURL)
        mutate(id) { updated in
            if !result.title.isEmpty { updated.title = result.title }
            updated.author = result.author
            updated.excerpt = result.excerpt
            updated.content = result.content
            updated.sourceHTML = result.html
            updated.readerHTML = result.readerHTML
        }
        statusMessage = "Saved for offline reading"
        browserArticleID = nil
    }

    @discardableResult
    func importInstapaperCSV(at url: URL, limit: Int? = nil) throws -> Int {
        let records = try CSVImporter().readInstapaperExport(at: url, limit: limit)
        return importRecords(records)
    }

    private func importRecords(_ records: [InstapaperRecord]) -> Int {
        var added = 0
        for record in records where !articles.contains(where: { normalizedURL($0.url) == normalizedURL(record.url) }) {
            var article = Article(
                url: record.url,
                title: record.title,
                excerpt: record.selection,
                content: record.selection,
                savedAt: record.timestamp,
                tags: record.tags,
                folder: record.folder,
                isFavorite: record.folder.localizedCaseInsensitiveContains("liked") || record.folder.localizedCaseInsensitiveContains("starred"),
                isArchived: record.folder.localizedCaseInsensitiveContains("archive"),
                completedAt: nil
            )
            if !record.selection.isEmpty {
                article.highlights = [ArticleHighlight(text: record.selection)]
            }
            article.normalize()
            articles.append(article)
            added += 1
        }
        persist()
        statusMessage = "Imported \(added) article\(added == 1 ? "" : "s")"
        return added
    }

    func toggleFavorite(_ id: Article.ID) { mutate(id) { $0.isFavorite.toggle() } }
    func toggleArchive(_ id: Article.ID) { mutate(id) { $0.isArchived.toggle() } }
    func markCompleted(_ id: Article.ID, completed: Bool) {
        mutate(id) {
            $0.completedAt = completed ? Date() : nil
            if completed { $0.readingProgress = 1 }
            else if $0.readingProgress >= 1 { $0.readingProgress = 0 }
            if completed && UserDefaults.standard.bool(forKey: "reader.autoArchiveCompleted") { $0.isArchived = true }
        }
    }
    func setProgress(_ id: Article.ID, progress: Double) {
        let clamped = min(max(progress, 0), 1)
        if let current = article(id: id)?.readingProgress,
           abs(current - clamped) < 0.01 { return }
        mutate(id) {
            $0.readingProgress = clamped
            $0.lastReadAt = Date()
        }
    }
    func setDirection(_ id: Article.ID, direction: ReadingDirection) { mutate(id) { $0.direction = direction } }
    func setTags(_ id: Article.ID, tags: [String]) { mutate(id) { $0.tags = tags; $0.normalize() } }
    func setFolder(_ id: Article.ID, folder: String) {
        let clean = folder.trimmingCharacters(in: .whitespacesAndNewlines)
        mutate(id) { $0.folder = clean.isEmpty ? "Unread" : clean }
    }
    func addNote(_ id: Article.ID, text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        mutate(id) { $0.notes.append(ArticleNote(text: clean)) }
    }
    func deleteNote(_ id: Article.ID, noteID: ArticleNote.ID) { mutate(id) { $0.notes.removeAll { $0.id == noteID } } }
    func updateNote(_ id: Article.ID, noteID: ArticleNote.ID, text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        mutate(id) { article in
            guard let index = article.notes.firstIndex(where: { $0.id == noteID }) else { return }
            article.notes[index].text = clean
        }
    }
    func addHighlight(_ id: Article.ID, text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        mutate(id) { $0.highlights.append(ArticleHighlight(text: clean)) }
    }
    func deleteHighlight(_ id: Article.ID, highlightID: ArticleHighlight.ID) { mutate(id) { $0.highlights.removeAll { $0.id == highlightID } } }
    func updateHighlightNote(_ id: Article.ID, highlightID: ArticleHighlight.ID, note: String) {
        mutate(id) { article in
            guard let index = article.highlights.firstIndex(where: { $0.id == highlightID }) else { return }
            article.highlights[index].note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
    func delete(_ id: Article.ID) { mutate(id) { $0.trashedAt = Date() } }
    func restoreFromTrash(_ id: Article.ID) { mutate(id) { $0.trashedAt = nil } }
    func permanentlyDelete(_ id: Article.ID) {
        if let name = article(id: id)?.localDocumentName {
            try? FileManager.default.removeItem(at: assetsDirectory.appendingPathComponent(name))
        }
        articles.removeAll { $0.id == id }
        persist()
        statusMessage = "Article permanently deleted"
    }

    func exportBackup(to url: URL) throws {
        let data = try encoder.encode(articles)
        if url.pathExtension.lowercased() == "sifrbackup" {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try data.write(to: url.appendingPathComponent("library.json"), options: .atomic)
            if FileManager.default.fileExists(atPath: assetsDirectory.path) {
                try FileManager.default.copyItem(at: assetsDirectory, to: url.appendingPathComponent("Assets", isDirectory: true))
            }
        } else {
            try data.write(to: url, options: .atomic)
        }
    }

    func localDocumentURL(for article: Article) -> URL? {
        guard let name = article.localDocumentName else { return nil }
        let url = assetsDirectory.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func restoreBackup(from url: URL) throws {
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
        let isPackage = exists && isDirectory.boolValue && url.pathExtension.lowercased() == "sifrbackup"
        let libraryURL = isPackage ? url.appendingPathComponent("library.json") : url
        let data = try Data(contentsOf: libraryURL)
        var restored = try decoder.decode([Article].self, from: data)
        for index in restored.indices { restored[index].normalize() }
        let duplicateCount = Dictionary(grouping: restored, by: { normalizedURL($0.url) }).values.filter { $0.count > 1 }.count
        guard duplicateCount == 0 else {
            throw LibraryRestoreError.duplicateURLs(duplicateCount)
        }
        articles = restored
        loadFailed = false
        recoveredFromBackup = true
        if isPackage {
            let packagedAssets = url.appendingPathComponent("Assets", isDirectory: true)
            if FileManager.default.fileExists(atPath: packagedAssets.path) {
                try FileManager.default.createDirectory(at: assetsDirectory, withIntermediateDirectories: true)
                for source in try FileManager.default.contentsOfDirectory(at: packagedAssets, includingPropertiesForKeys: nil) {
                    let destination = assetsDirectory.appendingPathComponent(source.lastPathComponent)
                    if FileManager.default.fileExists(atPath: destination.path) {
                        try FileManager.default.removeItem(at: destination)
                    }
                    try FileManager.default.copyItem(at: source, to: destination)
                }
            }
        }
        persist()
        statusMessage = "Restored \(restored.count) articles"
    }

    private func mutate(_ id: Article.ID, _ operation: (inout Article) -> Void) {
        guard let index = articles.firstIndex(where: { $0.id == id }) else { return }
        operation(&articles[index])
        articles[index].normalize()
        persist()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            articles = try decoder.decode([Article].self, from: Data(contentsOf: fileURL))
        } catch {
            let backupURL = backupFileURL
            if let backupData = try? Data(contentsOf: backupURL),
               let recovered = try? decoder.decode([Article].self, from: backupData) {
                articles = recovered
                recoveredFromBackup = true
                lastError = "The library file was damaged. Sifr recovered the previous local version."
                statusMessage = "Recovered library backup"
            } else {
                loadFailed = true
                lastError = "The library could not be opened, so Sifr left it untouched. Restore a backup before making changes."
            }
        }
    }

    private func persist() {
        guard !loadFailed else {
            lastError = "Sifr did not overwrite the unreadable library. Restore a valid backup first."
            return
        }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: fileURL.path), !recoveredFromBackup {
                _ = try? FileManager.default.removeItem(at: backupFileURL)
                try FileManager.default.copyItem(at: fileURL, to: backupFileURL)
            }
            try encoder.encode(articles).write(to: fileURL, options: .atomic)
            recoveredFromBackup = false
        } catch {
            lastError = "Could not save the library: \(error.localizedDescription)"
        }
    }

    private func normalizedURL(_ url: URL) -> String {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.fragment = nil
        return components?.string?.trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? url.absoluteString
    }

    private static func defaultLibraryURL() -> URL {
        // Explicit developer override for isolated demos and testing.
        if let path = ProcessInfo.processInfo.environment["SIFR_LIBRARY_PATH"], path.hasPrefix("/") {
            return URL(fileURLWithPath: path)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("Sifr", isDirectory: true).appendingPathComponent("library.json")
    }

    private var backupFileURL: URL {
        fileURL.deletingLastPathComponent().appendingPathComponent("library.previous.json")
    }

    private var assetsDirectory: URL {
        fileURL.deletingLastPathComponent().appendingPathComponent("Assets", isDirectory: true)
    }

    private func saveDocument(_ data: Data, id: Article.ID, fileExtension: String) -> String? {
        do {
            try FileManager.default.createDirectory(at: assetsDirectory, withIntermediateDirectories: true)
            let name = "\(id.uuidString).\(fileExtension)"
            try data.write(to: assetsDirectory.appendingPathComponent(name), options: .atomic)
            return name
        } catch {
            lastError = "The article text was saved, but its document file could not be stored: \(error.localizedDescription)"
            return nil
        }
    }

    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

enum LibraryRestoreError: LocalizedError {
    case duplicateURLs(Int)

    var errorDescription: String? {
        switch self {
        case .duplicateURLs(let count): "The backup contains \(count) duplicate URL group\(count == 1 ? "" : "s"). It was not restored."
        }
    }
}
