import Foundation
import Testing
@testable import Sifr

struct ArticleLifecycleTests {
    private func article() -> Article { Article(url: URL(string: "https://example.com/a")!, title: "A") }

    @Test func shelfFollowsTrashThenArchive() {
        var article = article()
        #expect(article.shelf == .library)
        article.apply(.toggleArchive)
        #expect(article.shelf == .archive)
        let when = Date(timeIntervalSince1970: 1_700_000_000)
        article.apply(.moveToTrash, at: when)
        #expect(article.shelf == .trash(since: when))
        article.apply(.restoreFromTrash)
        #expect(article.shelf == .archive, "restoring returns the article to the shelf it left")
    }

    @Test func readingStateNeedsAnExplicitCompletion() {
        var article = article()
        #expect(article.readingState == .unread)
        article.apply(.read(progress: 1.4))
        #expect(article.readingState == .inProgress(1), "scrolling to the end does not complete an article")
        let when = Date(timeIntervalSince1970: 1_700_000_000)
        article.apply(.markCompleted(autoArchive: true), at: when)
        #expect(article.readingState == .completed(when))
        #expect(article.shelf == .archive)
        article.apply(.markUnread(autoArchive: true))
        #expect(article.readingState == .unread)
        #expect(article.shelf == .library)
    }

    @Test func markingUnreadKeepsPartialProgress() {
        var article = article()
        article.apply(.read(progress: 0.4))
        article.completedAt = Date()
        article.apply(.markUnread(autoArchive: false))
        #expect(article.readingState == .inProgress(0.4))
    }

    @Test func sectionsListArticlesByShelfAndReadingState() {
        var unread = article()
        var reading = article(); reading.apply(.read(progress: 0.3))
        var completed = article(); completed.apply(.markCompleted(autoArchive: false))
        var archived = article(); archived.apply(.toggleArchive)
        var trashed = article(); trashed.apply(.toggleFavorite); trashed.apply(.moveToTrash)
        unread.apply(.toggleFavorite)

        func sections(_ article: Article) -> [LibrarySection] {
            [.inbox, .reading, .completed, .favorites, .archive, .trash, .all].filter { $0.contains(article) }
        }
        #expect(sections(unread) == [.inbox, .favorites, .all])
        #expect(sections(reading) == [.inbox, .reading, .all])
        #expect(sections(completed) == [.completed, .all])
        #expect(sections(archived) == [.archive, .all])
        #expect(sections(trashed) == [.trash])
    }
}

struct ReaderContentTests {
    private let pdfURL = URL(fileURLWithPath: "/tmp/a.pdf")

    @Test func readerShowsTheBestAvailableCopy() {
        var article = Article(url: URL(string: "https://example.com/a")!, title: "A")
        #expect(ReaderContent.resolve(article: article, localDocument: nil, download: .downloading) == .missing(.downloading))
        #expect(ReaderContent.resolve(article: article, localDocument: nil, download: .needsBrowser) == .missing(.needsBrowser))
        article.content = "Some text"
        #expect(ReaderContent.resolve(article: article, localDocument: nil, download: .downloading) == .plainText)
        article.readerHTML = "<p>Some text</p>"
        #expect(ReaderContent.resolve(article: article, localDocument: nil, download: .idle) == .structured(html: "<p>Some text</p>"))
        article.localDocumentName = "a.pdf"
        #expect(ReaderContent.resolve(article: article, localDocument: pdfURL, download: .idle) == .pdf(pdfURL))
        #expect(ReaderContent.resolve(article: article, localDocument: nil, download: .idle) == .structured(html: "<p>Some text</p>"))
    }

    @Test func facebookLinksWithoutTextOpenInteractively() {
        let article = Article(url: URL(string: "https://www.facebook.com/post/1")!, title: "Post")
        #expect(ReaderContent.resolve(article: article, localDocument: nil, download: .idle) == .interactiveSource)
    }
}

struct PageLoadTests {
    @Test func failedPageCanBeRetried() {
        var load = PageLoad.loading
        load.handle(.failed("Offline"))
        #expect(load == .failed("Offline"))
        load.retry()
        #expect(load == .loading)
        load.handle(.finished)
        #expect(load == .loaded)
    }

    @Test func browserCaptureOnlySavesALoadedPageAndCannotBeLeftMidSave() {
        var capture = BrowserCapture()
        #expect(capture.phase == .loading)
        let capturedWhileLoading = capture.requestCapture()
        #expect(!capturedWhileLoading)
        capture.page(.finished)
        #expect(capture.phase == .ready)
        let capturedWhenReady = capture.requestCapture()
        #expect(capturedWhenReady)
        capture.saveStarted()
        #expect(capture.phase == .saving)
        #expect(!capture.canLeave)
        capture.reload()
        #expect(capture.phase == .saving, "reload is ignored while saving")
        capture.page(.started)
        capture.saveFinished(error: "Still a verification page")
        #expect(capture.phase == .loading, "a navigation that began during the save is still in flight")
        capture.page(.finished)
        #expect(capture.phase == .ready)
        #expect(capture.error == "Still a verification page")
        let capturedAgain = capture.requestCapture()
        #expect(capturedAgain)
        #expect(capture.error == nil)
    }

    @Test func browserCaptureKeepsAFailedPageSaveable() {
        var capture = BrowserCapture()
        capture.page(.failed("Timed out"))
        #expect(capture.phase == .ready)
        #expect(capture.error == "Timed out")
        capture.reload()
        #expect(capture.phase == .loading)
        #expect(capture.error == nil)
    }
}

struct SpeedReaderSessionTests {
    @Test func playsToTheLastWordThenFinishes() {
        var session = SpeedReaderSession(wordCount: 3, progress: 0)
        #expect(session.phase == .paused)
        session.advance()
        #expect(session.index == 0, "a paused session does not advance")
        session.togglePlayback()
        session.advance()
        #expect(session.phase == .playing)
        session.advance()
        #expect(session.index == 2)
        #expect(session.phase == .finished)
        #expect(session.progress == 1)
    }

    @Test func playingAgainFromTheEndStartsOver() {
        var session = SpeedReaderSession(wordCount: 40, progress: 1)
        #expect(session.phase == .finished)
        session.skip(by: -10)
        #expect(session.phase == .paused)
        session.skip(by: 100)
        #expect(session.phase == .finished)
        session.togglePlayback()
        #expect(session.index == 0)
        #expect(session.phase == .playing)
        session.startOver()
        #expect(session.phase == .paused)
    }

    @Test func emptyArticleCannotPlay() {
        var session = SpeedReaderSession(wordCount: 0, progress: 0.5)
        session.togglePlayback()
        #expect(session.phase == .empty)
        #expect(session.index == 0)
    }

    @Test func resumesFromSavedProgress() {
        #expect(SpeedReaderSession(wordCount: 200, progress: 0.25).index == 50)
    }
}

struct ReaderFindTests {
    @Test func searchingTrimsTheQueryAndReportsMisses() {
        var find = ReaderFind()
        find.search(backwards: false)
        #expect(find.requestID == 0, "an empty query is not searched")
        find.open()
        find.query = "  needle "
        find.search(backwards: true)
        #expect(find.query == "needle")
        #expect(find.requestID == 1)
        #expect(find.backwards)
        find.report(found: false)
        #expect(find.status == "No match")
        find.query = "needles"
        #expect(find.status == nil, "editing the query clears the last result")
    }

    @Test func closingKeepsTheQueryAndResettingClearsIt() {
        var find = ReaderFind()
        find.open()
        find.query = "needle"
        find.report(found: false)
        find.toggle()
        #expect(!find.isOpen)
        #expect(find.status == nil)
        #expect(find.query == "needle")
        find.reset()
        #expect(find.query.isEmpty)
    }

    @Test func inspectorTakesTheFormTheWindowAllows() {
        #expect(InspectorPresentation(isRequested: false, isCompact: true) == .hidden)
        #expect(InspectorPresentation(isRequested: true, isCompact: false) == .sidebar)
        #expect(InspectorPresentation(isRequested: true, isCompact: true) == .sheet)
    }
}

@MainActor
struct LibraryStoreStateTests {
    private func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sifr-state-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Changes the library without starting a network download.
    private func importOneArticle(into store: LibraryStore, directory: URL) throws {
        let csv = directory.appendingPathComponent("fixture.csv")
        try "URL,Title,Selection,Folder,Timestamp,Tags\nhttps://example.com/a,A,,Unread,1700000000,[]\n"
            .write(to: csv, atomically: true, encoding: .utf8)
        _ = try store.importInstapaperCSV(at: csv)
    }

    @Test func unreadableLibraryIsLeftUntouchedUntilABackupIsRestored() throws {
        let directory = try directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("library.json")
        try Data("not json".utf8).write(to: file)

        let store = LibraryStore(fileURL: file)
        #expect(store.storage == .unreadable)
        try importOneArticle(into: store, directory: directory)
        #expect(try Data(contentsOf: file) == Data("not json".utf8))

        let backup = directory.appendingPathComponent("backup.json")
        try Data("[]".utf8).write(to: backup)
        try store.restoreBackup(from: backup)
        #expect(store.storage == .healthy)
        #expect(LibraryStore(fileURL: file).storage == .healthy)
    }

    @Test func damagedLibraryRecoversFromThePreviousCopyWithoutReplacingIt() throws {
        let directory = try directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("library.json")
        let previous = directory.appendingPathComponent("library.previous.json")
        try Data("damaged".utf8).write(to: file)
        try Data("[]".utf8).write(to: previous)

        let store = LibraryStore(fileURL: file)
        #expect(store.storage == .recovered)
        try importOneArticle(into: store, directory: directory)
        #expect(store.storage == .healthy)
        #expect(try Data(contentsOf: previous) == Data("[]".utf8), "the damaged file must not overwrite the good copy")
    }

    @Test func emptyingTheTrashRemovesOnlyTrashedArticles() throws {
        let directory = try directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("library.json")
        let csv = directory.appendingPathComponent("fixture.csv")
        try "URL,Title,Selection,Folder,Timestamp,Tags\nhttps://example.com/keep,Keep,,Unread,1700000001,[]\nhttps://example.com/drop,Drop,,Archive,1700000000,[]\n"
            .write(to: csv, atomically: true, encoding: .utf8)
        let store = LibraryStore(fileURL: file)
        _ = try store.importInstapaperCSV(at: csv)
        let drop = try #require(store.articles.first(where: { $0.title == "Drop" })?.id)

        store.delete(drop)
        #expect(store.articles(in: .trash).map(\.title) == ["Drop"])
        store.emptyTrash()

        #expect(store.articles.map(\.title) == ["Keep"])
        #expect(LibraryStore(fileURL: file).articles.map(\.title) == ["Keep"])
    }

    @Test func browserSheetIsPresentedAndDismissedThroughTheStore() {
        let store = LibraryStore(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("sifr-\(UUID().uuidString).json"))
        let id = UUID()
        #expect(store.downloadState(for: id) == .idle)
        store.presentBrowserDownload(for: id)
        #expect(store.browserArticleID == id)
        store.dismissBrowserDownload()
        #expect(store.browserArticleID == nil)
    }
}
