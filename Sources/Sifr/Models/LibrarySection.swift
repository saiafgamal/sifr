import Foundation

enum LibrarySection: Hashable, Identifiable {
    case inbox
    case reading
    case completed
    case favorites
    case archive
    case trash
    case all
    case tag(String)
    case folder(String)

    init?(id: String) {
        if id.hasPrefix("tag:") { self = .tag(String(id.dropFirst(4))); return }
        if id.hasPrefix("folder:") { self = .folder(String(id.dropFirst(7))); return }
        guard let match = [LibrarySection.inbox, .reading, .completed, .favorites, .archive, .trash, .all].first(where: { $0.id == id }) else { return nil }
        self = match
    }

    var id: String {
        switch self {
        case .tag(let tag): "tag:\(tag)"
        case .folder(let folder): "folder:\(folder)"
        default: title.lowercased()
        }
    }

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .reading: "In Progress"
        case .completed: "Completed"
        case .favorites: "Favorites"
        case .archive: "Archive"
        case .trash: "Trash"
        case .all: "All Articles"
        case .tag(let tag): tag
        case .folder(let folder): folder
        }
    }

    var symbol: String {
        switch self {
        case .inbox: "tray"
        case .reading: "book.pages"
        case .completed: "checkmark.circle"
        case .favorites: "star"
        case .archive: "archivebox"
        case .trash: "trash"
        case .all: "square.stack"
        case .tag: "tag"
        case .folder: "folder"
        }
    }
}
