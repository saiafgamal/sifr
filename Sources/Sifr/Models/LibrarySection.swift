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
