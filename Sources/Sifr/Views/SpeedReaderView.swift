import SwiftUI

struct SpeedReaderView: View {
    let article: Article
    let onProgress: (Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var session: SpeedReaderSession
    @AppStorage("reader.wordsPerMinute") private var wordsPerMinute = 300.0

    private var words: [Substring] { article.content.split(whereSeparator: \Character.isWhitespace) }

    init(article: Article, onProgress: @escaping (Double) -> Void) {
        self.article = article
        self.onProgress = onProgress
        let count = article.content.split(whereSeparator: \Character.isWhitespace).count
        _session = State(initialValue: SpeedReaderSession(wordCount: count, progress: article.readingProgress))
    }

    private var index: Int { session.index }
    private var isPlaying: Bool { session.phase == .playing }
    private var playLabel: String {
        switch session.phase {
        case .playing: "Pause"
        case .finished: "Play again"
        case .paused, .empty: "Play"
        }
    }

    var body: some View {
        VStack(spacing: 28) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Speed Reader").font(.headline)
                    Text(article.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }

            Spacer()
            Text(words.indices.contains(index) ? String(words[index]) : "Finished")
                .font(.system(size: 52, weight: .semibold, design: .serif))
                .frame(maxWidth: .infinity, minHeight: 100)
                .multilineTextAlignment(.center)
                .environment(\.layoutDirection, article.resolvedDirection == .rightToLeft ? .rightToLeft : .leftToRight)
            Text(words.isEmpty ? "No readable words" : "\(index + 1) of \(words.count) · \(remainingTime)")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Spacer()

            ProgressView(value: words.isEmpty ? 0 : Double(index), total: Double(max(words.count - 1, 1)))
            HStack(spacing: 18) {
                Button { session.skip(by: -10) } label: { Label("Back 10 words", systemImage: "gobackward.10") }
                    .labelStyle(.iconOnly).help("Back 10 words")
                    .keyboardShortcut("[", modifiers: [])
                Button { session.togglePlayback() } label: {
                    Label(playLabel, systemImage: isPlaying ? "pause.fill" : "play.fill").labelStyle(.iconOnly).frame(width: 24)
                }
                .buttonStyle(.borderedProminent)
                .disabled(session.phase == .empty)
                .help("\(playLabel) (Space)")
                .keyboardShortcut(.space, modifiers: [])
                Button { session.skip(by: 10) } label: { Label("Forward 10 words", systemImage: "goforward.10") }
                    .labelStyle(.iconOnly).help("Forward 10 words")
                    .keyboardShortcut("]", modifiers: [])
                Button { session.startOver() } label: { Image(systemName: "arrow.counterclockwise") }
                    .help("Start over")
            }
            LabeledContent("Speed") {
                HStack {
                    Slider(value: $wordsPerMinute, in: 150...700, step: 25).frame(width: 240)
                    Text("\(Int(wordsPerMinute)) WPM").monospacedDigit().frame(width: 80, alignment: .trailing)
                }
            }
        }
        .padding(28)
        .frame(minWidth: 680, minHeight: 470)
        .task(id: isPlaying) {
            while session.phase == .playing, words.indices.contains(index) {
                let word = String(words[index])
                let punctuationMultiplier = word.last.map { ".!?؟".contains($0) ? 1.9 : ",;:،".contains($0) ? 1.35 : 1.0 } ?? 1.0
                try? await Task.sleep(for: .seconds((60 / wordsPerMinute) * punctuationMultiplier))
                guard !Task.isCancelled else { return }
                session.advance()
            }
        }
        .onChange(of: session.index) { _, _ in
            guard session.phase != .empty else { return }
            onProgress(session.progress)
        }
    }

    private var remainingTime: String {
        let seconds = Int(ceil(Double(session.remainingWords) / wordsPerMinute * 60))
        if seconds < 60 { return "<1 min left" }
        return "\(Int(ceil(Double(seconds) / 60))) min left"
    }
}
