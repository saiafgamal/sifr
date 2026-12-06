import AppKit
import AVFoundation
import SwiftUI

struct ReaderView: View {
    let store: LibraryStore
    let articleID: Article.ID?
    @Binding var showInspector: Bool
    let compactInspector: Bool

    @AppStorage("reader.theme") private var themeRaw = ReaderTheme.charcoal.rawValue
    @AppStorage("reader.typeface") private var typefaceRaw = ReaderTypeface.systemSerif.rawValue
    @AppStorage("reader.fontSize") private var fontSize = 20.0
    @AppStorage("reader.lineSpacing") private var lineSpacing = 8.0
    @AppStorage("reader.columnWidth") private var columnWidth = 760.0
    @AppStorage("reader.speechRate") private var speechRate = Double(AVSpeechUtteranceDefaultSpeechRate)
    @State private var selectedText = ""
    @State private var speech = SpeechController()
    @State private var showSpeedReader = false
    @State private var find = ReaderFind()
    @State private var readerResetID = 0
    @State private var compactHeader = false

    private var theme: ReaderTheme { ReaderTheme.resolved(themeRaw) }
    private var typeface: ReaderTypeface { ReaderTypeface(rawValue: typefaceRaw) }
    private var inspector: InspectorPresentation {
        InspectorPresentation(isRequested: showInspector, isCompact: compactInspector)
    }

    var body: some View {
        if let article = store.article(id: articleID) {
            let content = store.readerContent(for: article)
            VStack(spacing: 0) {
                ReaderHeader(
                    article: article,
                    store: store,
                    theme: theme,
                    compact: compactHeader,
                    isSpeaking: speech.isSpeaking,
                    onSpeak: { speech.toggle(text: article.content, language: article.speechLanguage, rate: Float(speechRate)) },
                    onSpeedRead: { showSpeedReader = true },
                    onFind: { find.toggle() },
                    onRestart: {
                        store.setProgress(article.id, progress: 0)
                        compactHeader = false
                        readerResetID += 1
                    }
                )
                if find.isOpen {
                    ReaderFindBar(
                        query: $find.query,
                        status: find.status,
                        focusID: find.focusID,
                        onPrevious: { find.search(backwards: true) },
                        onNext: { find.search(backwards: false) },
                        onClose: { find.close() }
                    )
                }
                Divider().opacity(0.6)
                ZStack {
                    Color.clear
                    switch content {
                    case .pdf(let documentURL):
                        PDFReaderView(
                            url: documentURL,
                            background: NSColor(theme.background),
                            initialProgress: article.readingProgress,
                            findQuery: find.query,
                            findRequestID: find.requestID,
                            findBackwards: find.backwards,
                            onProgress: { progress in
                                store.setProgress(article.id, progress: progress)
                                compactHeader = progress > 0.005
                            },
                            onFindResult: { found in find.report(found: found) }
                        )
                        .frame(maxWidth: columnWidth)
                        .frame(maxWidth: .infinity)
                        .id(readerResetID)
                    case .interactiveSource:
                        FacebookSourceView(article: article)
                    case .missing(let download):
                        EmptyReaderView(article: article, store: store, download: download)
                        .foregroundStyle(theme.foreground)
                        .tint(theme.foreground)
                    case .structured(let readerHTML):
                        StructuredReaderWebView(
                            bodyHTML: readerHTML,
                            baseURL: article.url,
                            theme: theme,
                            typeface: typeface,
                            fontSize: fontSize,
                            lineSpacing: lineSpacing,
                            direction: article.resolvedDirection,
                            initialProgress: article.readingProgress,
                            highlightTexts: article.highlights.map(\.text),
                            findQuery: find.query,
                            findRequestID: find.requestID,
                            findBackwards: find.backwards,
                            selectedText: $selectedText,
                            onScrollOffset: updateHeaderForScroll,
                            onProgress: { progress in store.setProgress(article.id, progress: progress) },
                            onFindResult: { found in find.report(found: found) }
                        )
                        .frame(maxWidth: columnWidth)
                        .frame(maxWidth: .infinity)
                        .id(readerResetID)
                    case .plainText:
                        ReaderTextView(
                            text: article.content,
                            fontSize: fontSize,
                            typeface: typeface,
                            lineSpacing: lineSpacing,
                            foreground: NSColor(theme.foreground),
                            background: NSColor(theme.background),
                            direction: article.resolvedDirection,
                            initialProgress: article.readingProgress,
                            highlightTexts: article.highlights.map(\.text),
                            highlightBackground: NSColor(theme.highlightBackground),
                            highlightForeground: NSColor(theme.highlightForeground),
                            findQuery: find.query,
                            findRequestID: find.requestID,
                            findBackwards: find.backwards,
                            selectedText: $selectedText,
                            onScrollOffset: updateHeaderForScroll,
                            onProgress: { progress in store.setProgress(article.id, progress: progress) },
                            onFindResult: { found in find.report(found: found) }
                        )
                        .frame(maxWidth: columnWidth)
                        .frame(maxWidth: .infinity)
                        .id(readerResetID)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if !selectedText.isEmpty {
                        Button {
                            store.addHighlight(article.id, text: selectedText)
                            selectedText = ""
                        } label: {
                            Label("Save highlight", systemImage: "highlighter")
                        }
                        .buttonStyle(ReaderButtonStyle(theme: theme, emphasis: .prominent))
                        .padding(18)
                    }
                }
            }
            .background { ReaderBackground(theme: theme) }
            .inspector(isPresented: Binding(
                get: { inspector == .sidebar },
                set: { if !compactInspector { showInspector = $0 } }
            )) {
                ArticleInspectorView(article: article, store: store)
                    .inspectorColumnWidth(min: 260, ideal: 310, max: 400)
            }
            .sheet(isPresented: Binding(
                get: { inspector == .sheet },
                set: { if compactInspector { showInspector = $0 } }
            )) {
                VStack(spacing: 0) {
                    HStack {
                        Text("Notes & highlights").font(.headline)
                        Spacer()
                        Button("Done") { showInspector = false }
                            .keyboardShortcut(.cancelAction)
                    }
                    .padding(18)
                    ArticleInspectorView(article: article, store: store)
                }
                .frame(width: 380, height: 560)
            }
            .sheet(isPresented: $showSpeedReader) {
                SpeedReaderView(article: article) { progress in store.setProgress(article.id, progress: progress) }
            }
            .onChange(of: article.id) { _, _ in speech.stop(); selectedText = ""; compactHeader = false }
            .onChange(of: compactInspector) { _, _ in showInspector = false }
            .onDisappear { speech.stop() }
            .onReceive(NotificationCenter.default.publisher(for: .sifrFindArticle)) { _ in find.open() }
            .task(id: article.id) {
                find.reset()
                await store.downloadIfNeverTried(article.id)
            }
            .overlay(alignment: .topTrailing) {
                // An article with no copy yet shows its own progress in the pane.
                if store.downloadState(for: article.id) == .downloading, content != .missing(.downloading) {
                    ProgressView()
                        .controlSize(.small)
                        .padding(10)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
                        .padding(14)
                }
            }
        } else {
            ContentUnavailableView(
                "Choose an Article",
                systemImage: "book.pages",
                description: Text("Select something from your library to begin reading.")
            )
        }
    }

    private func updateHeaderForScroll(_ offset: Double) {
        if !compactHeader && offset > 120 { compactHeader = true }
        else if compactHeader && offset < 24 { compactHeader = false }
    }
}

private struct ReaderHeader: View {
    let article: Article
    let store: LibraryStore
    let theme: ReaderTheme
    let compact: Bool
    let isSpeaking: Bool
    let onSpeak: () -> Void
    let onSpeedRead: () -> Void
    let onFind: () -> Void
    let onRestart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if compact {
                    Text(article.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(theme.foreground)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(article.title)
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.layoutDirection, article.resolvedDirection == .rightToLeft ? .rightToLeft : .leftToRight)
                        .layoutPriority(1)
                } else {
                    Text(article.domain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.secondaryForeground)
                        .lineLimit(1)
                        .help(article.url.absoluteString)
                }
                Spacer(minLength: 12)
                ReaderHeaderActions(article: article, store: store, theme: theme,
                    isSpeaking: isSpeaking, onSpeak: onSpeak, onSpeedRead: onSpeedRead,
                    onFind: onFind, onRestart: onRestart)
            }
            if !compact {
                VStack(alignment: .leading, spacing: 6) {
                    Text(article.title)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(theme.foreground)
                        .lineLimit(2)
                        .help(article.title)
                        .textSelection(.enabled)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    Text([article.author, article.content.isEmpty ? "" : "\u{2068}\(article.readingMinutes) min read\u{2069}"]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: 12))
                        .foregroundStyle(theme.secondaryForeground)
                        .textSelection(.enabled)
                }
                .environment(\.layoutDirection, article.resolvedDirection == .rightToLeft ? .rightToLeft : .leftToRight)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, compact ? 10 : 14)
        .tint(theme.foreground)
    }

}

private struct ReaderHeaderActions: View {
    let article: Article
    let store: LibraryStore
    let theme: ReaderTheme
    let isSpeaking: Bool
    let onSpeak: () -> Void
    let onSpeedRead: () -> Void
    let onFind: () -> Void
    let onRestart: () -> Void
    @State private var showPermanentDeleteConfirmation = false

    var body: some View {
        HStack(spacing: 10) {
            if isSpeaking {
                Button("Stop reading aloud", systemImage: "stop.fill", action: onSpeak)
                    .labelStyle(.iconOnly)
                    .buttonStyle(ReaderButtonStyle(theme: theme, compact: true))
                    .help("Stop reading aloud")
            }
            if article.isInTrash {
                Button("Restore", systemImage: "arrow.uturn.backward") { store.restoreFromTrash(article.id) }
                    .buttonStyle(ReaderButtonStyle(theme: theme))
            } else {
                Button { store.toggleFavorite(article.id) } label: {
                    Label(article.isFavorite ? "Remove favorite" : "Favorite",
                          systemImage: article.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(article.isFavorite ? theme.favoriteForeground : theme.foreground)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(ReaderButtonStyle(theme: theme, compact: true))
                .help(article.isFavorite ? "Remove favorite" : "Favorite")
                Button { store.markCompleted(article.id, completed: !article.isCompleted) } label: {
                    Label(article.isCompleted ? "Mark unread" : "Mark read",
                          systemImage: article.isCompleted ? "checkmark.circle.fill" : "checkmark.circle")
                }
                .buttonStyle(ReaderButtonStyle(theme: theme))
                .fixedSize()
            }
            Menu {
                if article.isInTrash {
                    Button("Restore to Library") { store.restoreFromTrash(article.id) }
                    Button("Open Original") { NSWorkspace.shared.open(article.url) }
                    Divider()
                    Button("Delete Permanently…", role: .destructive) {
                        showPermanentDeleteConfirmation = true
                    }
                } else {
                    Button("Open original", systemImage: "arrow.up.right.square") { NSWorkspace.shared.open(article.url) }
                    ShareLink(item: article.url) { Label("Share link", systemImage: "square.and.arrow.up") }
                    Divider()
                    Button(isSpeaking ? "Stop reading aloud" : "Read aloud", systemImage: isSpeaking ? "stop.fill" : "speaker.wave.2", action: onSpeak)
                        .disabled(article.content.isEmpty)
                    Button("Speed reader", systemImage: "gauge.with.dots.needle.67percent", action: onSpeedRead)
                        .disabled(article.content.isEmpty)
                    Button("Find in article…", systemImage: "magnifyingglass", action: onFind)
                    Divider()
                    Button(article.isArchived ? "Move to Library" : "Archive") { store.toggleArchive(article.id) }
                    Button("Refresh Reader Copy") { Task { await store.refresh(article.id) } }
                    Button("Download Using Browser…") { store.presentBrowserDownload(for: article.id) }
                    Button("Restart from Beginning") { onRestart() }
                    Divider()
                    Button("Move to Trash", role: .destructive) { store.delete(article.id) }
                }
            } label: { Label("Article actions", systemImage: "ellipsis") }
            .labelStyle(.iconOnly)
            .menuStyle(.borderlessButton)
            .frame(width: 32, height: 32)
            .help("Article actions")
        }
        .fixedSize()
        .alert("Permanently Delete Article?", isPresented: $showPermanentDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Permanently", role: .destructive) { store.permanentlyDelete(article.id) }
        } message: {
            Text("“\(article.title)” and its notes, highlights, and local document will be removed from this Mac. This cannot be undone.")
        }
    }
}

private struct ReaderFindBar: View {
    @Binding var query: String
    let status: String?
    let focusID: Int
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onClose: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find in article", text: $query)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onSubmit(onNext)
            if let status { Text(status).font(.caption).foregroundStyle(.secondary) }
            Button("Previous match", systemImage: "chevron.up", action: onPrevious).labelStyle(.iconOnly)
            Button("Next match", systemImage: "chevron.down", action: onNext).labelStyle(.iconOnly)
            Button("Close find", systemImage: "xmark", action: onClose).labelStyle(.iconOnly).keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 40)
        .background(.bar)
        .onAppear { isFocused = true }
        .onChange(of: focusID) { _, _ in isFocused = true }
    }
}

private struct EmptyReaderView: View {
    let article: Article
    let store: LibraryStore
    let download: DownloadState

    @AppStorage("reader.theme") private var themeRaw = ReaderTheme.charcoal.rawValue
    private var theme: ReaderTheme { ReaderTheme.resolved(themeRaw) }

    var body: some View {
        switch download {
        case .downloading:
            ContentUnavailableView {
                Label("Downloading Reader Copy", systemImage: "arrow.down.doc")
            } description: {
                Text("The link is safe in your library. The article will appear here when it is ready.")
            } actions: {
                ProgressView().controlSize(.small)
            }
        case .idle:
            unavailable(
                title: "Reader Copy Not Downloaded",
                description: article.excerpt.isEmpty ? "The link is safe in your library. Try downloading it again." : article.excerpt,
                prefersBrowser: false
            )
        case .needsBrowser:
            unavailable(
                title: "This Site Needs a Browser Check",
                description: "The link is safe in your library. Open it in the built-in browser, complete the site's check, then save the loaded article.",
                prefersBrowser: true
            )
        case .failed(let message):
            unavailable(title: "Reader Copy Could Not Be Downloaded", description: message, prefersBrowser: false)
        }
    }

    private func unavailable(title: String, description: String, prefersBrowser: Bool) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: "arrow.down.doc")
        } description: {
            Text(description)
        } actions: {
            Button(download == .idle ? "Download Reader Copy" : "Try Again") { Task { await store.refresh(article.id) } }
                .buttonStyle(ReaderButtonStyle(theme: theme, emphasis: prefersBrowser ? .secondary : .prominent))
            Button("Download Using Browser…") { store.presentBrowserDownload(for: article.id) }
                .buttonStyle(ReaderButtonStyle(theme: theme, emphasis: prefersBrowser ? .prominent : .secondary))
            Button("Open Original") { NSWorkspace.shared.open(article.url) }
                .buttonStyle(ReaderButtonStyle(theme: theme))
        }
    }
}

private struct FacebookSourceView: View {
    let article: Article
    @State private var load = PageLoad.loading
    @State private var reloadID = 0

    private func reload() {
        load.retry()
        reloadID += 1
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.badge.checkmark")
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Interactive Facebook View").font(.headline)
                    Text("Facebook requires a browser session. Sign in here once, or open the post in your usual browser.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if load == .loading { ProgressView().controlSize(.small) }
                Button("Reload", systemImage: "arrow.clockwise", action: reload)
                Button("Open in Browser", systemImage: "safari") { NSWorkspace.shared.open(article.url) }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 58)
            .background(.bar)

            if case .failed(let message) = load {
                ContentUnavailableView {
                    Label("Facebook Could Not Load", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try Again", action: reload)
                    Button("Open in Browser") { NSWorkspace.shared.open(article.url) }
                }
            } else {
                InteractiveSourceWebView(url: article.url) { load.handle($0) }
                    .id(reloadID)
            }
        }
    }
}
