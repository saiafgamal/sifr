import AppKit
import SwiftUI
import UniformTypeIdentifiers

private extension UTType {
    static let sifrBackup = UTType(exportedAs: "org.sifrapp.sifr.backup", conformingTo: .package)
}

struct ContentView: View {
    let store: LibraryStore

    @State private var section: LibrarySection = .inbox
    @State private var selectedArticleID: Article.ID?
    @State private var searchText = ""
    @State private var showAddArticle = false
    @State private var showInspector = false
    @State private var showAppearance = false
    @State private var windowWidth: CGFloat = 1380
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    private var libraryColumns: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(store: store, selection: $section, onAddArticle: { showAddArticle = true })
                .navigationSplitViewColumnWidth(min: 180, ideal: 216, max: 280)
        } content: {
            ArticleListView(
                articles: store.articles(in: section, search: searchText),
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

    var body: some View {
        libraryColumns
        .tint(Color.primary)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            windowWidth = width
        }
        .searchable(text: $searchText, placement: .sidebar, prompt: "Search your library")
        .onChange(of: searchText) { _, newValue in
            if !newValue.isEmpty { section = .all }
        }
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
                selectedArticleID = id
                section = .all
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sifrAddArticle)) { _ in showAddArticle = true }
        .onReceive(NotificationCenter.default.publisher(for: .sifrImport)) { _ in importExport() }
        .onReceive(NotificationCenter.default.publisher(for: .sifrExportBackup)) { _ in exportBackup() }
        .onReceive(NotificationCenter.default.publisher(for: .sifrRestoreBackup)) { _ in restoreBackup() }
        .onReceive(NotificationCenter.default.publisher(for: .sifrToggleInspector)) { _ in
            if selectedArticleID != nil { showInspector.toggle() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sifrMarkComplete)) { _ in
            guard let id = selectedArticleID, let article = store.article(id: id) else { return }
            store.markCompleted(id, completed: !article.isCompleted)
        }
        .onReceive(NotificationCenter.default.publisher(for: .sifrToggleFavorite)) { _ in
            if let id = selectedArticleID { store.toggleFavorite(id) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sifrToggleArchive)) { _ in
            if let id = selectedArticleID { store.toggleArchive(id) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sifrSelectNext)) { _ in selectAdjacent(offset: 1) }
        .onReceive(NotificationCenter.default.publisher(for: .sifrSelectPrevious)) { _ in selectAdjacent(offset: -1) }
        .task {
            await saveIncomingRequests()
            for await _ in NotificationCenter.default.notifications(named: .sifrIncomingSave) {
                await saveIncomingRequests()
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

    private func saveIncomingRequests() async {
        let requests = IncomingSaveRouter.shared.drain()
        guard !requests.isEmpty else { return }
        section = .all
        for request in requests {
            selectedArticleID = await store.add(url: request.url)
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
            selectedArticleID = store.articles.first?.id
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
        do {
            try store.restoreBackup(from: url)
            section = .all
            selectedArticleID = store.articles(in: .all).first?.id
        } catch {
            store.lastError = "Restore failed: \(error.localizedDescription)"
        }
    }

    private func selectAdjacent(offset: Int) {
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
