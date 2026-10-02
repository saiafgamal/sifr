import Foundation
import Testing
@testable import Sifr

@MainActor
struct LibraryStoreTests {
    @Test func browserDownloadPreservesMetadataAndRejectsChallengeWithoutOverwriting() async throws {
        let fixture = try makeStore(rows: ["https://example.com/article,Original,,Archive,1700000000,[]"])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let id = try #require(fixture.store.articles.first?.id)
        fixture.store.addNote(id, text: "Keep this note")
        fixture.store.addHighlight(id, text: "Keep this highlight")
        fixture.store.setProgress(id, progress: 0.42)
        let original = try #require(fixture.store.article(id: id))
        let html = "<html><title>Loaded article</title><body><article><p>" + String(repeating: "Verified readable article content. ", count: 30) + "</p></article></body></html>"
        try await fixture.store.saveBrowserArticle(id, html: html, loadedURL: original.url)
        let saved = try #require(fixture.store.article(id: id))
        #expect(saved.id == original.id)
        #expect(saved.url == original.url)
        #expect(saved.savedAt == original.savedAt)
        #expect(saved.notes.map(\.text) == original.notes.map(\.text))
        #expect(saved.highlights.map(\.text) == original.highlights.map(\.text))
        #expect(saved.isArchived == original.isArchived)
        #expect(saved.readingProgress == original.readingProgress)
        #expect(!saved.content.isEmpty)
        await #expect(throws: ArticleExtractionError.browserVerificationRequired) {
            try await fixture.store.saveBrowserArticle(id, html: "<title>Just a moment...</title>", loadedURL: original.url)
        }
        #expect(fixture.store.article(id: id)?.content == saved.content)
        let reopened = LibraryStore(fileURL: fixture.directory.appendingPathComponent("library.json"))
        #expect(reopened.article(id: id)?.content == saved.content)
    }

    @Test func restoringUnchangedReaderProgressDoesNotReorderTheLibrary() throws {
        let fixture = try makeStore(rows: [
            "https://example.com/newer,Newer article,,Unread,1700000001,[]",
            "https://example.com/older,Older article,,Unread,1700000000,[]"
        ])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let olderID = try #require(fixture.store.articles.first(where: { $0.title == "Older article" })?.id)
        let orderBeforeRestore = fixture.store.articles(in: .inbox).map(\.id)

        fixture.store.setProgress(olderID, progress: 0)

        #expect(fixture.store.article(id: olderID)?.lastReadAt == nil)
        #expect(fixture.store.articles(in: .inbox).map(\.id) == orderBeforeRestore)

        fixture.store.setProgress(olderID, progress: 0.42)

        #expect(fixture.store.article(id: olderID)?.lastReadAt != nil)
        #expect(fixture.store.articles(in: .inbox).map(\.id) == orderBeforeRestore)
    }

    @Test func inboxKeepsPartiallyReadArticlesAndUnreadResetsCompletedProgress() throws {
        let fixture = try makeStore(rows: [
            "https://example.com/one,One,,Unread,1700000000,[]"
        ])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let id = try #require(fixture.store.articles.first?.id)

        fixture.store.setProgress(id, progress: 0.42)
        #expect(fixture.store.articles(in: .inbox).map(\.id).contains(id))
        #expect(fixture.store.articles(in: .reading).map(\.id).contains(id))

        fixture.store.markCompleted(id, completed: true)
        #expect(fixture.store.article(id: id)?.readingProgress == 1)
        fixture.store.markCompleted(id, completed: false)
        #expect(fixture.store.article(id: id)?.readingProgress == 0)
        #expect(fixture.store.articles(in: .inbox).map(\.id).contains(id))
    }

    @Test func searchIsLibraryWideAndIncludesPersonalMetadata() throws {
        let fixture = try makeStore(rows: [
            "https://example.com/archive,Archived article,,Archive,1700000000,[]",
            "https://example.com/current,Current article,,Unread,1700000001,[]"
        ])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let archived = try #require(fixture.store.articles.first(where: { $0.isArchived }))
        fixture.store.addNote(archived.id, text: "private research signal")
        fixture.store.addHighlight(archived.id, text: "distinctive evidence phrase")

        #expect(fixture.store.articles(in: .inbox, search: "private research").map(\.id) == [archived.id])
        #expect(fixture.store.articles(in: .inbox, search: "distinctive evidence").map(\.id) == [archived.id])
    }

    @Test func foldersAndTrashAreRecoverable() throws {
        let fixture = try makeStore(rows: [
            "https://example.com/research,Research article,,Analysis,1700000000,[]"
        ])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let id = try #require(fixture.store.articles.first?.id)

        #expect(fixture.store.folders == ["Analysis"])
        #expect(fixture.store.articles(in: .folder("analysis")).map(\.id) == [id])
        fixture.store.delete(id)
        #expect(fixture.store.articles(in: .all).isEmpty)
        #expect(fixture.store.articles(in: .trash).map(\.id) == [id])
        fixture.store.restoreFromTrash(id)
        #expect(fixture.store.articles(in: .all).map(\.id) == [id])
    }

    @Test func recoversPreviousLibraryWhenPrimaryFileIsDamaged() throws {
        let fixture = try makeStore(rows: [
            "https://example.com/safe,Safe article,,Unread,1700000000,[]"
        ])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let id = try #require(fixture.store.articles.first?.id)
        fixture.store.addNote(id, text: "creates a previous-version backup")
        try Data("not valid json".utf8).write(to: fixture.fileURL, options: .atomic)

        let recovered = LibraryStore(fileURL: fixture.fileURL)
        #expect(recovered.articles.count == 1)
        #expect(recovered.lastError?.contains("recovered") == true)
    }

    @Test func selfContainedBackupRoundTripsPersonalMetadata() throws {
        let fixture = try makeStore(rows: [
            "https://example.com/backup,Backup article,,Research,1700000000,[]"
        ])
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let id = try #require(fixture.store.articles.first?.id)
        fixture.store.setTags(id, tags: ["reference"])
        fixture.store.addNote(id, text: "private note")
        fixture.store.addHighlight(id, text: "important sentence")
        let packageURL = fixture.directory.appendingPathComponent("Library.sifrbackup", isDirectory: true)

        try fixture.store.exportBackup(to: packageURL)
        #expect(FileManager.default.fileExists(atPath: packageURL.appendingPathComponent("library.json").path))

        let restoredURL = fixture.directory.appendingPathComponent("Restored/library.json")
        let restored = LibraryStore(fileURL: restoredURL)
        try restored.restoreBackup(from: packageURL)
        let article = try #require(restored.articles.first)
        #expect(article.folder == "Research")
        #expect(article.tags == ["reference"])
        #expect(article.notes.map(\.text) == ["private note"])
        #expect(article.highlights.map(\.text) == ["important sentence"])
    }

    @Test func permanentDeleteRemovesItsLocalDocument() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("library.json")
        let assetsURL = directory.appendingPathComponent("Assets", isDirectory: true)
        try FileManager.default.createDirectory(at: assetsURL, withIntermediateDirectories: true)
        var article = Article(url: URL(string: "https://example.com/file.pdf")!, title: "Local PDF")
        article.localDocumentName = "document.pdf"
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode([article]).write(to: fileURL)
        let documentURL = assetsURL.appendingPathComponent("document.pdf")
        try Data("%PDF test".utf8).write(to: documentURL)

        let store = LibraryStore(fileURL: fileURL)
        store.permanentlyDelete(article.id)

        #expect(store.articles.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: documentURL.path))
    }

    private func makeStore(rows: [String]) throws -> (store: LibraryStore, directory: URL, fileURL: URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let csvURL = directory.appendingPathComponent("fixture.csv")
        let csv = "URL,Title,Selection,Folder,Timestamp,Tags\n" + rows.joined(separator: "\n") + "\n"
        try csv.write(to: csvURL, atomically: true, encoding: .utf8)
        let fileURL = directory.appendingPathComponent("library.json")
        let store = LibraryStore(fileURL: fileURL)
        _ = try store.importInstapaperCSV(at: csvURL)
        return (store, directory, fileURL)
    }
}
