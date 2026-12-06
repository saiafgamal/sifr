import Foundation

/// The download of one article's reader copy. Held per article by
/// `LibraryStore`; it is session state and is not written to the library file.
///
///     idle ──start──▶ downloading ──▶ idle          (copy saved, or cancelled)
///                                 ├─▶ needsBrowser  (site wants a real browser session)
///                                 └─▶ failed
///     needsBrowser / failed ──start──▶ downloading
///     needsBrowser ──browser copy saved──▶ idle
enum DownloadState: Equatable, Sendable {
    case idle
    case downloading
    case needsBrowser
    case failed(String)
}

/// What the reader pane shows for an article. One decision, made in one place,
/// instead of a chain of conditions in the view.
enum ReaderContent: Equatable {
    case pdf(URL)
    /// The site only works in a signed-in browser session (Facebook).
    case interactiveSource
    /// No reader copy yet; the associated state says whether one is on its way.
    case missing(DownloadState)
    case structured(html: String)
    case plainText

    static func resolve(article: Article, localDocument: URL?, download: DownloadState) -> ReaderContent {
        if let localDocument, article.isPDF { return .pdf(localDocument) }
        if article.requiresInteractiveSource { return .interactiveSource }
        if article.content.isEmpty { return .missing(download) }
        if let html = article.readerHTML, !html.isEmpty { return .structured(html: html) }
        return .plainText
    }
}

/// Health of the library file on disk.
///
///     healthy ──write──▶ healthy        (the previous file is kept as a backup first)
///     recovered ──write──▶ healthy      (the previous backup is NOT replaced: the
///                                        file on disk is the damaged or replaced one)
///     unreadable                        (no writes; only restoring a backup leaves it)
///     any ──restore backup──▶ recovered
enum LibraryStorageState: Equatable, Sendable {
    case healthy
    case recovered
    case unreadable
}
