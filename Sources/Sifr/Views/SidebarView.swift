import SwiftUI

struct SidebarView: View {
    let store: LibraryStore
    @Binding var selection: LibrarySection
    let onAddArticle: () -> Void

    @State private var showEmptyTrash = false

    private let librarySections: [LibrarySection] = [.inbox, .reading, .completed, .favorites, .all]

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onAddArticle) {
                HStack(spacing: 8) {
                    Label("Save article", systemImage: "plus")
                    Spacer()
                    Text("⌘N").font(.system(size: 11))
                }
                .font(.system(size: 13, weight: .medium))
                .frame(minHeight: 28)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(InterfaceStyle.saveAction)
            .foregroundStyle(.white)
            .help("Save an article (⌘N)")
            .padding(12)
            List(selection: $selection) {
            Section("Library") {
                ForEach(librarySections) { section in
                    navigationRow(for: section)
                }
            }

            if !store.folders.isEmpty {
                Section("Folders") {
                    ForEach(store.folders, id: \.self) { folder in
                        navigationRow(for: .folder(folder))
                    }
                }
            }

            if !store.tags.isEmpty {
                Section("Tags") {
                    ForEach(store.tags, id: \.self) { tag in
                        navigationRow(for: .tag(tag))
                    }
                }
            }

            Section {
                navigationRow(for: .archive)
                navigationRow(for: .trash)
                    .contextMenu {
                        Button("Empty Trash…", role: .destructive) { showEmptyTrash = true }
                            .disabled(store.articles(in: .trash).isEmpty)
                    }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 36)
        }
        .background(InterfaceStyle.sidebar)
        .navigationTitle("Sifr")
        .alert("Empty Trash?", isPresented: $showEmptyTrash) {
            Button("Cancel", role: .cancel) {}
            Button("Empty Trash", role: .destructive) { store.emptyTrash() }
        } message: {
            Text("All \(store.articles(in: .trash).count) articles in Trash and their local documents will be removed from this Mac. This cannot be undone.")
        }
    }

    private func navigationRow(for section: LibrarySection) -> some View {
        let count = store.articles(in: section).count
        return Label {
            HStack(spacing: 8) {
                Text(section.title)
                    .font(.system(size: 13, weight: selection == section ? .medium : .regular))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(count, format: .number)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: section.symbol)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .tag(section)
        .help(section.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(section.title), \(count) \(count == 1 ? "article" : "articles")")
    }
}
