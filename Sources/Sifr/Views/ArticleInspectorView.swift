import SwiftUI

struct ArticleInspectorView: View {
    let article: Article
    let store: LibraryStore
    @State private var tagsText = ""
    @State private var folderText = ""
    @State private var noteText = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                inspectorSection("Article") {
                    Picker("Direction", selection: Binding(
                        get: { article.direction },
                        set: { store.setDirection(article.id, direction: $0) }
                    )) {
                        ForEach(ReadingDirection.allCases) { direction in Text(direction.title).tag(direction) }
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Tags").font(.caption).foregroundStyle(.secondary)
                        TextField("Tags", text: $tagsText, prompt: Text("design, reading"))
                            .accessibilityLabel("Tags")
                            .onSubmit { saveTags() }
                    }
                    Button("Apply tags") { saveTags() }.controlSize(.small)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Folder").font(.caption).foregroundStyle(.secondary)
                        TextField("Folder", text: $folderText, prompt: Text("Unread"))
                            .accessibilityLabel("Folder")
                            .onSubmit { saveFolder() }
                    }
                    Button("Apply folder") { saveFolder() }.controlSize(.small)
                    LabeledContent("Progress") {
                        Text(article.readingProgress, format: .percent.precision(.fractionLength(0)))
                    }
                }

                inspectorSection("Notes") {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("New note").font(.caption).foregroundStyle(.secondary)
                        TextField("New note", text: $noteText, axis: .vertical)
                            .lineLimit(2...5)
                    }
                    Button("Add note") { store.addNote(article.id, text: noteText); noteText = "" }
                        .disabled(noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    ForEach(article.notes) { note in
                        EditableNoteCard(note: note, onSave: { store.updateNote(article.id, noteID: note.id, text: $0) }) {
                            store.deleteNote(article.id, noteID: note.id)
                        }
                    }
                }

                inspectorSection("Highlights") {
                    if article.highlights.isEmpty {
                        Text(canHighlight ? "Select text in the reader, then choose Save highlight." : "Highlights are not available for this document.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(article.highlights) { highlight in
                        HighlightCard(highlight: highlight, onSaveNote: {
                            store.updateHighlightNote(article.id, highlightID: highlight.id, note: $0)
                        }) {
                            store.deleteHighlight(article.id, highlightID: highlight.id)
                        }
                    }
                }
            }
            .padding(18)
        }
        .onAppear { syncArticleFields() }
        .onChange(of: article.id) { _, _ in syncArticleFields() }
    }

    @ViewBuilder
    private func inspectorSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func saveTags() {
        store.setTags(article.id, tags: tagsText.split(whereSeparator: { $0 == "," || $0 == "،" }).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
    }

    private func saveFolder() { store.setFolder(article.id, folder: folderText) }

    private var canHighlight: Bool {
        !(article.isPDF && store.localDocumentURL(for: article) != nil) && !article.content.isEmpty
    }

    private func syncArticleFields() {
        tagsText = article.tags.joined(separator: ", ")
        folderText = article.folder == "Unread" ? "" : article.folder
        noteText = ""
    }
}

private struct EditableNoteCard: View {
    let note: ArticleNote
    let onSave: (String) -> Void
    let onDelete: () -> Void
    @State private var draft: String
    @State private var showingDeleteConfirmation = false

    init(note: ArticleNote, onSave: @escaping (String) -> Void, onDelete: @escaping () -> Void) {
        self.note = note
        self.onSave = onSave
        self.onDelete = onDelete
        _draft = State(initialValue: note.text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Note").font(.caption).foregroundStyle(.secondary)
            TextField("Note", text: $draft, axis: .vertical)
                .lineLimit(2...8)
                .textFieldStyle(.plain)
                .onSubmit { onSave(draft) }
                .onDisappear {
                    let clean = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty, clean != note.text { onSave(clean) }
                }
            HStack {
                Text(note.createdAt, format: .dateTime.month(.abbreviated).day()).font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Button("Save") { onSave(draft) }.buttonStyle(.plain).controlSize(.small)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(role: .destructive) { showingDeleteConfirmation = true } label: {
                    Label("Delete note", systemImage: "trash").labelStyle(.iconOnly)
                }
                    .buttonStyle(.plain).controlSize(.small)
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 9))
        .alert("Delete note?", isPresented: $showingDeleteConfirmation) {
            Button("Delete note", role: .destructive, action: onDelete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This note will be permanently deleted.")
        }
    }
}

private struct HighlightCard: View {
    let highlight: ArticleHighlight
    let onSaveNote: (String) -> Void
    let onDelete: () -> Void
    @State private var noteDraft: String
    @State private var showingDeleteConfirmation = false

    init(highlight: ArticleHighlight, onSaveNote: @escaping (String) -> Void, onDelete: @escaping () -> Void) {
        self.highlight = highlight
        self.onSaveNote = onSaveNote
        self.onDelete = onDelete
        _noteDraft = State(initialValue: highlight.note)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(highlight.text).font(.callout).textSelection(.enabled)
            Divider()
            Text("Highlight note").font(.caption).foregroundStyle(.secondary)
            TextField("Highlight note", text: $noteDraft, axis: .vertical)
                .lineLimit(1...5)
                .textFieldStyle(.plain)
                .onSubmit { onSaveNote(noteDraft) }
                .onDisappear {
                    let clean = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if clean != highlight.note { onSaveNote(clean) }
                }
            HStack {
                Text(highlight.createdAt, format: .dateTime.month(.abbreviated).day())
                    .font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Button("Save note") { onSaveNote(noteDraft) }.buttonStyle(.plain).controlSize(.small)
                Button(role: .destructive) { showingDeleteConfirmation = true } label: {
                    Label("Delete highlight", systemImage: "trash").labelStyle(.iconOnly)
                }
                    .buttonStyle(.plain).controlSize(.small)
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 9))
        .alert("Delete highlight?", isPresented: $showingDeleteConfirmation) {
            Button("Delete highlight", role: .destructive, action: onDelete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This highlight and its note will be permanently deleted.")
        }
    }
}
