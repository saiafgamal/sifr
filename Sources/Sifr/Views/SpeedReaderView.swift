import SwiftUI

struct SpeedReaderView: View {
    let article: Article
    let onProgress: (Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var index: Int
    @State private var isPlaying = false
    @AppStorage("reader.wordsPerMinute") private var wordsPerMinute = 300.0

    private var words: [Substring] { article.content.split(whereSeparator: \Character.isWhitespace) }

    init(article: Article, onProgress: @escaping (Double) -> Void) {
        self.article = article
        self.onProgress = onProgress
        let count = article.content.split(whereSeparator: \Character.isWhitespace).count
        _index = State(initialValue: min(max(Int(Double(count) * article.readingProgress), 0), max(count - 1, 0)))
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
                Button { index = max(0, index - 10) } label: { Label("Back 10 words", systemImage: "gobackward.10") }
                    .labelStyle(.iconOnly).help("Back 10 words")
                    .keyboardShortcut("[", modifiers: [])
                Button { isPlaying.toggle() } label: {
                    Label(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill").labelStyle(.iconOnly).frame(width: 24)
                }
                .buttonStyle(.borderedProminent)
                .help(isPlaying ? "Pause (Space)" : "Play (Space)")
                .keyboardShortcut(.space, modifiers: [])
                Button { index = min(max(words.count - 1, 0), index + 10) } label: { Label("Forward 10 words", systemImage: "goforward.10") }
                    .labelStyle(.iconOnly).help("Forward 10 words")
                    .keyboardShortcut("]", modifiers: [])
                Button { index = 0; isPlaying = false } label: { Image(systemName: "arrow.counterclockwise") }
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
            guard isPlaying else { return }
            while isPlaying && index < words.count - 1 {
                let word = String(words[index])
                let punctuationMultiplier = word.last.map { ".!?؟".contains($0) ? 1.9 : ",;:،".contains($0) ? 1.35 : 1.0 } ?? 1.0
                try? await Task.sleep(for: .seconds((60 / wordsPerMinute) * punctuationMultiplier))
                guard !Task.isCancelled else { return }
                index += 1
            }
            if index >= words.count - 1 { isPlaying = false }
        }
        .onChange(of: index) { _, newIndex in
            guard !words.isEmpty else { return }
            onProgress(Double(newIndex) / Double(max(words.count - 1, 1)))
        }
    }

    private var remainingTime: String {
        let remainingWords = max(words.count - index - 1, 0)
        let seconds = Int(ceil(Double(remainingWords) / wordsPerMinute * 60))
        if seconds < 60 { return "<1 min left" }
        return "\(Int(ceil(Double(seconds) / 60))) min left"
    }
}
