import SwiftUI

struct ArticleListView: View {
    let articles: [Article]
    let section: LibrarySection
    @Binding var selection: Article.ID?
    @Binding var searchText: String
    let store: LibraryStore
    let onAddArticle: () -> Void

    @State private var pendingDeleteID: Article.ID?

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        Group {
            if articles.isEmpty {
                emptyState
            } else {
                List(articles, selection: $selection) { article in
                    ArticleRow(article: article, searchTerm: searchText.trimmingCharacters(in: .whitespacesAndNewlines))
                        .tag(article.id)
                        .contextMenu {
                            if article.isInTrash {
                                Button("Restore to Library") { store.restoreFromTrash(article.id) }
                                Divider()
                                Button("Delete Permanently…", role: .destructive) { pendingDeleteID = article.id }
                            } else {
                                Button(article.isCompleted ? "Mark Unread" : "Mark Read") {
                                    store.markCompleted(article.id, completed: !article.isCompleted)
                                }
                                Button(article.isFavorite ? "Remove Favorite" : "Favorite") { store.toggleFavorite(article.id) }
                                Button(article.isArchived ? "Move to Library" : "Archive") { store.toggleArchive(article.id) }
                                Divider()
                                Button("Move to Trash", role: .destructive) { store.delete(article.id) }
                            }
                        }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if section == .trash, trashCount > 0 { trashBar }
        }
        .background(InterfaceStyle.content)
        .navigationTitle(isSearching ? "Search Results" : section.title)
        .alert("Permanently Delete Article?", isPresented: Binding(get: { pendingDeleteID != nil }, set: { if !$0 { pendingDeleteID = nil } }), presenting: pendingDeleteID) { id in
            Button("Cancel", role: .cancel) {}
            Button("Delete Permanently", role: .destructive) {
                if selection == id { selection = nil }
                store.permanentlyDelete(id)
            }
        } message: { id in
            Text("“\(store.article(id: id)?.title ?? "")” and its notes, highlights, and local document will be removed from this Mac. This cannot be undone.")
        }
    }

    private var trashCount: Int { store.articles(in: .trash).count }

    private var trashBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("\(trashCount) \(trashCount == 1 ? "article" : "articles") in Trash")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button("Empty Trash…") { NotificationCenter.default.post(name: .sifrEmptyTrash, object: nil) }
                    .controlSize(.small)
                    .help("Permanently delete every article in Trash")
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 38)
            Divider()
        }
        .background(.bar)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(isSearching ? "No Matching Articles" : emptyTitle,
                  systemImage: isSearching ? "magnifyingglass" : section.symbol)
        } description: {
            Text(isSearching ? "Try another title, source, or keyword." : emptyDescription)
        } actions: {
            if isSearching {
                Button("Clear Search") { searchText = "" }
            } else {
                Button("Save Article", action: onAddArticle)
            }
        }
    }

    private var emptyTitle: String {
        switch section {
        case .inbox, .all: "Your Reading List Is Empty"
        case .reading: "Nothing in Progress"
        case .completed: "No Completed Articles"
        case .favorites: "No Favorites Yet"
        case .archive: "Your Archive Is Empty"
        case .trash: "Your Trash Is Empty"
        case .folder, .tag: "No Articles Here"
        }
    }

    private var emptyDescription: String {
        switch section {
        case .inbox, .all: "Save a link to start your reading list."
        case .reading: "Articles you start reading appear here."
        case .completed: "Articles you mark as read appear here."
        case .favorites: "Favorite an article to find it here."
        case .archive: "Archived articles stay available here."
        case .trash: "Articles you move to Trash can be restored here."
        case .folder, .tag: "Choose another collection or save an article."
        }
    }
}

private struct ArticleRow: View {
    let article: Article
    let searchTerm: String

    private var progressLabel: String? {
        guard !article.isCompleted, article.readingProgress > 0 else { return nil }
        let percent = article.readingProgress >= 1 ? 100 : min(99, max(1, Int(article.readingProgress * 100)))
        return "\(percent)% read"
    }

    private var matchHint: String? {
        guard !searchTerm.isEmpty,
              !article.title.localizedCaseInsensitiveContains(searchTerm),
              !article.domain.localizedCaseInsensitiveContains(searchTerm) else { return nil }
        if let note = article.notes.first(where: { $0.text.localizedCaseInsensitiveContains(searchTerm) }) { return note.text }
        if let highlight = article.highlights.first(where: { $0.text.localizedCaseInsensitiveContains(searchTerm) || $0.note.localizedCaseInsensitiveContains(searchTerm) }) {
            return highlight.note.localizedCaseInsensitiveContains(searchTerm) ? highlight.note : highlight.text
        }
        if let tag = article.tags.first(where: { $0.localizedCaseInsensitiveContains(searchTerm) }) { return "#\(tag)" }
        return nil
    }

    private var accessibilityDescription: String {
        var details = [article.title, article.domain]
        if !article.content.isEmpty { details.append("\(article.readingMinutes) minute read") }
        if article.isFavorite { details.append("Favorite") }
        if article.isCompleted { details.append("Completed") }
        else { details.append(progressLabel ?? "Unread") }
        if article.isInTrash { details.append("In Trash") }
        else if article.isArchived { details.append("Archived") }
        if let matchHint { details.append("Matches \(matchHint)") }
        return details.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(article.title)
                    .font(.system(size: 13, weight: article.isCompleted ? .regular : .semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if article.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                if article.isCompleted {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 5) {
                Text(article.domain)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !article.content.isEmpty {
                    Text("·")
                    Text("\(article.readingMinutes) min").fixedSize()
                }
                if let progressLabel {
                    Text("·")
                    Text(progressLabel)
                        .fixedSize()
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            if let matchHint {
                Text(matchHint)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .environment(\.layoutDirection, article.resolvedDirection == .rightToLeft ? .rightToLeft : .leftToRight)
        .padding(.vertical, 8)
        .help(article.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
    }
}
