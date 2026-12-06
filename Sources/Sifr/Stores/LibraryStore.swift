import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class LibraryStore {
    private(set) var articles: [Article] = []
    /// Download state per article; an article with no entry is `.idle`.
    private(set) var downloads: [Article.ID: DownloadState] = [:]
    var statusMessage: String?
    var lastError: String?
    /// The article whose "Download Using Browser" sheet is open.
    private(set) var browserArticleID: Article.ID?
    private(set) var storage: LibraryStorageState = .healthy

    private let fileURL: URL
    private let extractor = ArticleExtractor()
    private var autoDownloadAttempted: Set<Article.ID> = []
    private var persistTask: Task<Void, Never>?

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultLibraryURL()
        load()
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.flushPendingPersist() }
        }
    }

    var tags: [String] {
        dedupedCaseInsensitively(articles.filter { !$0.isInTrash }.flatMap(\.tags))
    }

    var folders: [String] {
        let builtInFolders = ["", "unread", "archive", "starred", "liked"]
        return dedupedCaseInsensitively(articles.filter { !$0.isInTrash }.map(\.folder).filter { !builtInFolders.contains($0.lowercased()) })
    }

    private func dedupedCaseInsensitively(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .filter { seen.insert($0.lowercased()).inserted }
    }

    func articles(in section: LibrarySection, search: String = "") -> [Article] {
        let search = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let sectionFiltered = articles.filter { article in
            section.contains(article)
        }
        let searchPool = search.isEmpty ? sectionFiltered : articles.filter { $0.isInTrash == (section == .trash) }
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
        func sortDate(_ article: Article) -> Date {
            switch section {
            case .trash: article.trashedAt ?? article.savedAt
            case .completed: article.completedAt ?? article.savedAt
            default: article.savedAt
            }
        }
        return searched.sorted { lhs, rhs in
            let lhsDate = sortDate(lhs), rhsDate = sortDate(rhs)
            if lhsDate != rhsDate { return lhsDate > rhsDate }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    func article(id: Article.ID?) -> Article? {
        guard let id else { return nil }
        return articles.first { $0.id == id }
    }

    func add(url: URL, title: String? = nil, tags: [String] = []) -> Article.ID {
        let key = duplicateKey(url)
        if let existing = articles.first(where: { duplicateKey($0.url) == key }) {
            if !tags.isEmpty {
                setTags(existing.id, tags: existing.tags + tags)
            }
            if existing.isInTrash {
                mutate(existing.id) { $0.apply(.restoreFromTrash); $0.savedAt = Date() }
                statusMessage = "Restored from Trash"
            } else {
                statusMessage = "Already in your library"
            }
            return existing.id
        }
        var seedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if seedTitle.isEmpty { seedTitle = url.host ?? url.absoluteString }
        var article = Article(url: url, title: seedTitle, tags: tags)
        article.normalize()
        articles.insert(article, at: 0)
        persist()
        let id = article.id
        Task { await self.refresh(id) }
        return id
    }

    func downloadState(for id: Article.ID) -> DownloadState { downloads[id] ?? .idle }

    private func setDownload(_ state: DownloadState, for id: Article.ID) {
        downloads[id] = state == .idle ? nil : state
    }

    /// The content the reader pane should show for an article.
    func readerContent(for article: Article) -> ReaderContent {
        .resolve(article: article, localDocument: localDocumentURL(for: article), download: downloadState(for: article.id))
    }

    func presentBrowserDownload(for id: Article.ID) { browserArticleID = id }
    func dismissBrowserDownload() { browserArticleID = nil }

    /// Downloads a reader copy the first time an article without one is
    /// opened in this session. Later attempts are the reader's choice.
    func downloadIfNeverTried(_ id: Article.ID) async {
        guard let article = article(id: id), article.readerHTML == nil, !article.requiresInteractiveSource,
              autoDownloadAttempted.insert(id).inserted else { return }
        await refresh(id)
    }

    func refresh(_ id: Article.ID) async {
        guard let article = article(id: id), downloadState(for: id) != .downloading else { return }
        setDownload(.downloading, for: id)
        do {
            let result = try await extractor.extract(from: article.url)
            let finalKey = duplicateKey(result.finalURL)
            let resolvedURL: URL? = finalKey != duplicateKey(article.url)
                && !articles.contains(where: { $0.id != id && duplicateKey($0.url) == finalKey }) ? result.finalURL : nil
            mutate(id) { updated in
                if let resolvedURL { updated.url = resolvedURL }
                if !result.title.isEmpty { updated.title = result.title }
                updated.author = result.author
                updated.excerpt = result.excerpt
                updated.content = result.content
                updated.sourceHTML = ""
                updated.readerHTML = result.readerHTML
                if let data = result.documentData, let fileExtension = result.documentExtension {
                    updated.localDocumentName = saveDocument(data, id: id, fileExtension: fileExtension)
                }
            }
            setDownload(.idle, for: id)
            statusMessage = "Saved for offline reading"
        } catch ArticleExtractionError.browserVerificationRequired {
            setDownload(.needsBrowser, for: id)
            presentBrowserDownload(for: id)
        } catch is CancellationError {
            setDownload(.idle, for: id)
        } catch let error as URLError where error.code == .cancelled {
            setDownload(.idle, for: id)
        } catch {
            setDownload(.failed(error.localizedDescription), for: id)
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
            updated.sourceHTML = ""
            updated.readerHTML = result.readerHTML
        }
        setDownload(.idle, for: id)
        statusMessage = "Saved for offline reading"
        dismissBrowserDownload()
    }

    @discardableResult
    func importInstapaperCSV(at url: URL, limit: Int? = nil) throws -> Int {
        let records = try CSVImporter().readInstapaperExport(at: url, limit: limit)
        return importRecords(records)
    }

    private func importRecords(_ records: [InstapaperRecord]) -> Int {
        var added = 0
        var seen = Set(articles.map { duplicateKey($0.url) })
        for record in records {
            guard seen.insert(duplicateKey(record.url)).inserted else { continue }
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

    func toggleFavorite(_ id: Article.ID) { mutate(id) { $0.apply(.toggleFavorite) } }
    func toggleArchive(_ id: Article.ID) { mutate(id) { $0.apply(.toggleArchive) } }
    func markCompleted(_ id: Article.ID, completed: Bool) {
        let autoArchive = UserDefaults.standard.bool(forKey: "reader.autoArchiveCompleted")
        mutate(id) { $0.apply(completed ? .markCompleted(autoArchive: autoArchive) : .markUnread(autoArchive: autoArchive)) }
    }
    func setProgress(_ id: Article.ID, progress: Double) {
        let clamped = min(max(progress, 0), 1)
        guard let index = articles.firstIndex(where: { $0.id == id }) else { return }
        if abs(articles[index].readingProgress - clamped) < 0.01 { return }
        articles[index].apply(.read(progress: clamped))
        articles[index].normalize()
        schedulePersist()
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
        if article(id: id)?.highlights.contains(where: { $0.text == clean }) == true {
            statusMessage = "Already highlighted"
            return
        }
        mutate(id) { $0.highlights.append(ArticleHighlight(text: clean)) }
    }
    func deleteHighlight(_ id: Article.ID, highlightID: ArticleHighlight.ID) { mutate(id) { $0.highlights.removeAll { $0.id == highlightID } } }
    func updateHighlightNote(_ id: Article.ID, highlightID: ArticleHighlight.ID, note: String) {
        mutate(id) { article in
            guard let index = article.highlights.firstIndex(where: { $0.id == highlightID }) else { return }
            article.highlights[index].note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
    func delete(_ id: Article.ID) { mutate(id) { $0.apply(.moveToTrash) } }
    func restoreFromTrash(_ id: Article.ID) { mutate(id) { $0.apply(.restoreFromTrash) } }
    func permanentlyDelete(_ id: Article.ID) {
        if let name = article(id: id)?.localDocumentName {
            try? FileManager.default.removeItem(at: assetsDirectory.appendingPathComponent(name))
        }
        articles.removeAll { $0.id == id }
        setDownload(.idle, for: id)
        persist()
        statusMessage = "Article permanently deleted"
    }
    func emptyTrash() {
        let trashed = articles.filter(\.isInTrash)
        guard !trashed.isEmpty else { return }
        for name in trashed.compactMap(\.localDocumentName) {
            try? FileManager.default.removeItem(at: assetsDirectory.appendingPathComponent(name))
        }
        articles.removeAll(where: \.isInTrash)
        for article in trashed { setDownload(.idle, for: article.id) }
        persist()
        statusMessage = "Emptied Trash (\(trashed.count) article\(trashed.count == 1 ? "" : "s"))"
    }

    func exportBackup(to url: URL) throws {
        guard storage != .unreadable else { throw LibraryExportError.libraryUnreadable }
        flushPendingPersist()
        let data = try encoder.encode(articles)
        if url.pathExtension.lowercased() == "sifrbackup" {
            let fm = FileManager.default
            let staging = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
            defer { try? fm.removeItem(at: staging) }
            let staged = staging.appendingPathComponent(url.lastPathComponent, isDirectory: true)
            try fm.createDirectory(at: staged, withIntermediateDirectories: true)
            try data.write(to: staged.appendingPathComponent("library.json"), options: .atomic)
            if fm.fileExists(atPath: assetsDirectory.path) {
                try fm.copyItem(at: assetsDirectory, to: staged.appendingPathComponent("Assets", isDirectory: true))
            }
            _ = try fm.replaceItemAt(url, withItemAt: staged)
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
        storage = .recovered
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

    private func schedulePersist() {
        persistTask?.cancel()
        persistTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.persist()
        }
    }

    func flushPendingPersist() {
        if persistTask != nil { persist() }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            articles = try decoder.decode([Article].self, from: Data(contentsOf: fileURL))
            for index in articles.indices { articles[index].normalize() }
        } catch {
            let backupURL = backupFileURL
            if let backupData = try? Data(contentsOf: backupURL),
               let recovered = try? decoder.decode([Article].self, from: backupData) {
                articles = recovered
                for index in articles.indices { articles[index].normalize() }
                storage = .recovered
                lastError = "The library file was damaged. Sifr recovered the previous local version."
                statusMessage = "Recovered library backup"
            } else {
                storage = .unreadable
                lastError = "The library could not be opened, so Sifr left it untouched. Restore a backup before making changes."
            }
        }
    }

    private func persist() {
        persistTask?.cancel()
        persistTask = nil
        guard storage != .unreadable else {
            lastError = "Sifr did not overwrite the unreadable library. Restore a valid backup first."
            return
        }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: fileURL.path), storage == .healthy {
                _ = try? FileManager.default.removeItem(at: backupFileURL)
                try FileManager.default.copyItem(at: fileURL, to: backupFileURL)
            }
            try encoder.encode(articles).write(to: fileURL, options: .atomic)
            storage = .healthy
        } catch {
            lastError = "Could not save the library: \(error.localizedDescription)"
        }
    }

    private func normalizedURL(_ url: URL) -> String {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.fragment = nil
        return components?.string?.trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? url.absoluteString
    }

    private func duplicateKey(_ url: URL) -> String {
        guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.absoluteString }
        c.scheme = "https"
        c.fragment = nil
        c.user = nil; c.password = nil
        c.host = c.host?.lowercased().replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
        if c.path.hasSuffix("/") { c.path.removeLast() }
        let tracking: Set<String> = ["fbclid", "gclid", "mc_cid", "mc_eid"]
        let items = (c.queryItems ?? [])
            .filter { !($0.name.lowercased().hasPrefix("utm_") || tracking.contains($0.name.lowercased())) }
            .sorted { ($0.name, $0.value ?? "") < ($1.name, $1.value ?? "") }
        c.queryItems = items.isEmpty ? nil : items
        return c.string ?? url.absoluteString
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

enum LibraryExportError: LocalizedError {
    case libraryUnreadable
    var errorDescription: String? { "The library could not be opened, so there is nothing to export. Restore a backup first." }
}

enum LibraryRestoreError: LocalizedError {
    case duplicateURLs(Int)

    var errorDescription: String? {
        switch self {
        case .duplicateURLs(let count): "The backup contains \(count) duplicate URL group\(count == 1 ? "" : "s"). It was not restored."
        }
    }
}
