import AppKit
import SwiftUI
import UniformTypeIdentifiers

private extension UTType {
    static let sifrBackup = UTType(exportedAs: "org.sifrapp.sifr.backup", conformingTo: .package)
}

private struct VisibleKey: Equatable {
    let section: LibrarySection
    let search: String
    let ids: [Article.ID]
}

struct ContentView: View {
    let store: LibraryStore

    @State private var section: LibrarySection = .inbox
    @State private var selectedArticleID: Article.ID?
    @State private var searchText = ""
    @State private var searchPresented = false
    @State private var showAddArticle = false
    @State private var showInspector = false
    @State private var showAppearance = false
    @State private var showEmptyTrash = false
    @State private var windowWidth: CGFloat = 1380
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @AppStorage("library.lastSection") private var lastSectionID = ""
    @AppStorage("library.lastArticleID") private var lastArticleID = ""

    private func libraryColumns(_ visible: [Article]) -> some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(store: store, selection: $section, onAddArticle: { showAddArticle = true })
                .navigationSplitViewColumnWidth(min: 180, ideal: 216, max: 280)
        } content: {
            ArticleListView(
                articles: visible,
                section: section,
                selection: $selectedArticleID,
                searchText: $searchText,
                store: store,
                onAddArticle: { showAddArticle = true }
            )
            .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 470)
        } detail: {
            ReaderView(
                store: store,
                articleID: selectedArticleID,
                showInspector: $showInspector,
                compactInspector: windowWidth < 1200
            )
        }
    }

    private var trashCount: Int { store.articles(in: .trash).count }

    private var visible: [Article] { store.articles(in: section, search: searchText) }

    private var navigationLayer: some View {
        libraryColumns(visible)
        .tint(Color.primary)
        .focusedSceneValue(\.selectedArticleID, selectedArticleID)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            windowWidth = width
        }
        .searchable(text: $searchText, isPresented: $searchPresented, placement: .sidebar, prompt: "Search your library")
        .onChange(of: section) { _, newSection in
            lastSectionID = newSection.id
            if !searchText.isEmpty { searchText = "" }
            if let id = selectedArticleID,
               !store.articles(in: newSection).contains(where: { $0.id == id }) {
                selectedArticleID = nil
            }
        }
        .onChange(of: selectedArticleID) { _, new in lastArticleID = new?.uuidString ?? "" }
        .onChange(of: VisibleKey(section: section, search: searchText, ids: visible.map(\.id))) { old, new in
            guard old.section == new.section, old.search == new.search,
                  let id = selectedArticleID, !new.ids.contains(id),
                  let index = old.ids.firstIndex(of: id) else { return }
            selectedArticleID = new.ids.isEmpty ? nil : new.ids[min(index, new.ids.count - 1)]
        }
        .onChange(of: store.articles.count) { _, _ in
            if store.article(id: selectedArticleID) == nil { selectedArticleID = nil }
        }
        .onChange(of: store.folders) { _, folders in
            if case .folder(let name) = section, !folders.contains(name) { section = .all }
        }
        .onChange(of: store.tags) { _, tags in
            if case .tag(let name) = section, !tags.contains(name) { section = .all }
        }
    }

    private var chromeLayer: some View {
        navigationLayer
        .toolbar {
            ToolbarItemGroup {
                Button { showAppearance.toggle() } label: { Label("Reading Appearance", systemImage: "textformat") }
                    .disabled(selectedArticleID == nil)
                    .popover(isPresented: $showAppearance, arrowEdge: .bottom) { ReaderAppearanceView() }
                Button { showInspector.toggle() } label: { Label("Notes & Highlights", systemImage: "sidebar.trailing") }
                    .disabled(selectedArticleID == nil)
            }
        }
        .sheet(isPresented: $showAddArticle) {
            AddArticleView(store: store) { id in
                searchText = ""
                selectedArticleID = id
                section = .all
            }
        }
    }

    // Kept apart from the toolbar and sheet so each modifier chain stays
    // small enough for the type checker.
    private var commandLayer: some View {
        chromeLayer
        .onReceive(NotificationCenter.default.publisher(for: .sifrAddArticle)) { _ in if store.browserArticleID == nil { showAddArticle = true } }
        .onReceive(NotificationCenter.default.publisher(for: .sifrSearchLibrary)) { _ in searchPresented = true }
        .onReceive(NotificationCenter.default.publisher(for: .sifrImport)) { _ in importExport() }
        .onReceive(NotificationCenter.default.publisher(for: .sifrExportBackup)) { _ in exportBackup() }
        .onReceive(NotificationCenter.default.publisher(for: .sifrRestoreBackup)) { _ in restoreBackup() }
        .onReceive(NotificationCenter.default.publisher(for: .sifrToggleInspector)) { _ in
            if selectedArticleID != nil { showInspector.toggle() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sifrMarkComplete)) { _ in toggleCompleted() }
        .onReceive(NotificationCenter.default.publisher(for: .sifrToggleFavorite)) { _ in toggleFavorite() }
        .onReceive(NotificationCenter.default.publisher(for: .sifrToggleArchive)) { _ in toggleArchive() }
        .onReceive(NotificationCenter.default.publisher(for: .sifrSelectNext)) { _ in selectAdjacent(offset: 1) }
        .onReceive(NotificationCenter.default.publisher(for: .sifrSelectPrevious)) { _ in selectAdjacent(offset: -1) }
        .onReceive(NotificationCenter.default.publisher(for: .sifrEmptyTrash)) { _ in
            if trashCount == 0 { store.statusMessage = "Trash is already empty" } else { showEmptyTrash = true }
        }
        .alert("Empty Trash?", isPresented: $showEmptyTrash) {
            Button("Cancel", role: .cancel) {}
            Button("Empty Trash", role: .destructive) { store.emptyTrash() }
        } message: {
            Text("\(trashCount == 1 ? "The article" : "All \(trashCount) articles") in Trash, with notes, highlights and local documents, will be removed from this Mac. This cannot be undone.")
        }
    }

    var body: some View {
        commandLayer
        .task {
            restoreLastLocation()
            saveIncomingRequests()
            for await _ in NotificationCenter.default.notifications(named: .sifrIncomingSave) {
                saveIncomingRequests()
            }
        }
        .modifier(BrowserArticleDownloadSheet(store: store, isPresentationAllowed: !showAddArticle))
        .alert("Sifr", isPresented: Binding(get: { store.lastError != nil }, set: { if !$0 { store.lastError = nil } })) {
            Button("OK") { store.lastError = nil }
        } message: { Text(store.lastError ?? "") }
        .overlay(alignment: .bottom) {
            if let message = store.statusMessage {
                Label(message, systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(color: .black.opacity(0.16), radius: 12, y: 5)
                    .padding(.bottom, 18)
                    .task(id: message) {
                        try? await Task.sleep(for: .seconds(3))
                        if store.statusMessage == message {
                            store.statusMessage = nil
                        }
                    }
            }
        }
    }

    private var activeArticle: Article? {
        guard let article = store.article(id: selectedArticleID), !article.isInTrash else { return nil }
        return article
    }

    private func toggleCompleted() {
        guard let article = activeArticle else { return }
        store.markCompleted(article.id, completed: !article.isCompleted)
    }

    private func toggleFavorite() {
        guard let article = activeArticle else { return }
        store.toggleFavorite(article.id)
    }

    private func toggleArchive() {
        guard let article = activeArticle else { return }
        store.toggleArchive(article.id)
    }

    private func restoreLastLocation() {
        if let restored = LibrarySection(id: lastSectionID) {
            switch restored {
            case .folder(let name): if store.folders.contains(name) { section = restored }
            case .tag(let name): if store.tags.contains(name) { section = restored }
            default: section = restored
            }
        }
        if let id = UUID(uuidString: lastArticleID), let article = store.article(id: id), !article.isInTrash {
            selectedArticleID = id
        }
    }

    private func saveIncomingRequests() {
        let requests = IncomingSaveRouter.shared.drain()
        guard !requests.isEmpty else { return }
        searchText = ""
        section = .all
        for request in requests {
            selectedArticleID = store.add(url: request.url, title: request.title)
        }
    }

    private func importExport() {
        let panel = NSOpenPanel()
        panel.title = "Import Instapaper Export"
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            _ = try store.importInstapaperCSV(at: url)
            section = .all
            selectedArticleID = store.articles(in: .all).first?.id
        } catch {
            store.lastError = error.localizedDescription
        }
    }

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.title = "Export Sifr Library Backup"
        panel.nameFieldStringValue = "Sifr Library.sifrbackup"
        panel.allowedContentTypes = [.sifrBackup]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.exportBackup(to: url) }
        catch { store.lastError = "Backup failed: \(error.localizedDescription)" }
    }

    private func restoreBackup() {
        let panel = NSOpenPanel()
        panel.title = "Restore Sifr Library Backup"
        panel.allowedContentTypes = [.sifrBackup, .json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let alert = NSAlert()
        alert.messageText = "Replace your library with this backup?"
        alert.informativeText = "Your current \(store.articles.count) articles, with their notes, highlights, tags and reading progress, will be replaced. Anything saved after this backup was made will be lost."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Replace Library")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try store.restoreBackup(from: url)
            section = .all
            selectedArticleID = store.articles(in: .all).first?.id
        } catch {
            store.lastError = "Restore failed: \(error.localizedDescription)"
        }
    }

    private func selectAdjacent(offset: Int) {
        guard !showAddArticle else { return }
        if let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isEditable { return }
        let visible = store.articles(in: section, search: searchText)
        guard !visible.isEmpty else { return }
        guard let selectedArticleID,
              let index = visible.firstIndex(where: { $0.id == selectedArticleID }) else {
            self.selectedArticleID = visible.first?.id
            return
        }
        let nextIndex = min(max(index + offset, 0), visible.count - 1)
        self.selectedArticleID = visible[nextIndex].id
    }
}
