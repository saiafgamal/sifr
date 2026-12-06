import Foundation

// The stored fields (`isArchived`, `trashedAt`, `completedAt`,
// `readingProgress`) stay as they are because they are the library and backup
// file format, shared with the Android app. `Shelf` and `ReadingState` are the
// two state machines those fields encode; read them instead of the raw fields,
// and change them only through `apply(_:)`.
extension Article {
    /// Where the article lives. Trash wins over archive: a trashed article
    /// keeps its archive flag, so restoring returns it to the shelf it left.
    enum Shelf: Equatable, Sendable {
        case library
        case archive
        case trash(since: Date)
    }

    /// How far the reader got. Completion is an explicit decision by the
    /// reader, so scrolling to the end stays `inProgress(1)`.
    enum ReadingState: Equatable, Sendable {
        case unread
        case inProgress(Double)
        case completed(Date)
    }

    enum LifecycleEvent: Equatable, Sendable {
        case moveToTrash
        case restoreFromTrash
        case toggleArchive
        case toggleFavorite
        /// `autoArchive` is the "archive when completed" preference.
        case markCompleted(autoArchive: Bool)
        case markUnread(autoArchive: Bool)
        case read(progress: Double)
    }

    var shelf: Shelf {
        if let trashedAt { return .trash(since: trashedAt) }
        return isArchived ? .archive : .library
    }

    var readingState: ReadingState {
        if let completedAt { return .completed(completedAt) }
        return readingProgress > 0 ? .inProgress(readingProgress) : .unread
    }

    var isInTrash: Bool { trashedAt != nil }

    mutating func apply(_ event: LifecycleEvent, at now: Date = Date()) {
        switch event {
        case .moveToTrash:
            trashedAt = now
        case .restoreFromTrash:
            trashedAt = nil
        case .toggleArchive:
            isArchived.toggle()
        case .toggleFavorite:
            isFavorite.toggle()
        case .markCompleted(let autoArchive):
            completedAt = now
            readingProgress = 1
            if autoArchive { isArchived = true }
        case .markUnread(let autoArchive):
            completedAt = nil
            if readingProgress >= 1 { readingProgress = 0 }
            if autoArchive { isArchived = false }
        case .read(let progress):
            readingProgress = min(max(progress, 0), 1)
            lastReadAt = now
        }
    }
}

extension LibrarySection {
    /// Which articles a section lists. Trashed articles appear only in Trash.
    func contains(_ article: Article) -> Bool {
        if article.isInTrash { return self == .trash }
        switch self {
        case .inbox:
            guard article.shelf == .library else { return false }
            if case .completed = article.readingState { return false }
            return true
        case .reading:
            guard article.shelf == .library, case .inProgress = article.readingState else { return false }
            return true
        case .completed:
            if case .completed = article.readingState { return true }
            return false
        case .favorites: return article.isFavorite
        case .archive: return article.shelf == .archive
        case .trash: return false
        case .all: return true
        case .tag(let tag): return article.tags.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
        case .folder(let folder): return article.folder.caseInsensitiveCompare(folder) == .orderedSame
        }
    }
}
