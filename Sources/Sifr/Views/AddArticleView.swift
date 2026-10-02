import AppKit
import SwiftUI

struct AddArticleView: View {
    let store: LibraryStore
    let onSaved: (Article.ID) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var urlText = Self.validClipboardURL()
    @State private var tagsText = ""
    @State private var validationMessage: String?
    @State private var isSaving = false
    @FocusState private var urlFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Save an article").font(.title2.bold())
                Text("Sifr downloads a reader copy and keeps the original link.")
                    .foregroundStyle(.secondary)
            }
            Form {
                TextField("Article URL", text: $urlText, prompt: Text("https://…"))
                    .textFieldStyle(.roundedBorder)
                    .focused($urlFocused)
                TextField("Tags", text: $tagsText, prompt: Text("research, design"))
                    .textFieldStyle(.roundedBorder)
                if let validationMessage {
                    Label {
                        Text(validationMessage).foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(.red)
                    }
                    .font(.caption)
                }
            }
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(isSaving ? "Saving…" : "Save article") { save() }
                    .buttonStyle(.borderedProminent)
                    .tint(InterfaceStyle.saveAction)
                    .foregroundStyle(.white)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isSaving)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private func save() {
        guard !isSaving else { return }
        let trimmed = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: normalized), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty, !trimmed.contains(where: \.isWhitespace) else {
            validationMessage = "Enter a web address such as https://example.com/article."
            urlFocused = true
            return
        }
        validationMessage = nil
        isSaving = true
        let tags = tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        Task {
            let id = await store.add(url: url, tags: tags)
            onSaved(id)
            dismiss()
        }
    }

    private static func validClipboardURL() -> String {
        guard let value = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil else { return "" }
        return value
    }
}
