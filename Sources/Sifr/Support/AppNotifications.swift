import Foundation
import SwiftUI

extension Notification.Name {
    static let sifrFindArticle = Notification.Name("sifr.findArticle")
    static let sifrSearchLibrary = Notification.Name("sifr.searchLibrary")
    static let sifrAddArticle = Notification.Name("sifr.addArticle")
    static let sifrImport = Notification.Name("sifr.import")
    static let sifrToggleInspector = Notification.Name("sifr.toggleInspector")
    static let sifrMarkComplete = Notification.Name("sifr.markComplete")
    static let sifrExportBackup = Notification.Name("sifr.exportBackup")
    static let sifrRestoreBackup = Notification.Name("sifr.restoreBackup")
    static let sifrToggleFavorite = Notification.Name("sifr.toggleFavorite")
    static let sifrToggleArchive = Notification.Name("sifr.toggleArchive")
    static let sifrSelectNext = Notification.Name("sifr.selectNext")
    static let sifrSelectPrevious = Notification.Name("sifr.selectPrevious")
    static let sifrEmptyTrash = Notification.Name("sifr.emptyTrash")
    static let sifrIncomingSave = Notification.Name("sifr.incomingSave")
}

struct SelectedArticleKey: FocusedValueKey {
    typealias Value = Article.ID
}

extension FocusedValues {
    var selectedArticleID: Article.ID? {
        get { self[SelectedArticleKey.self] }
        set { self[SelectedArticleKey.self] = newValue }
    }
}
