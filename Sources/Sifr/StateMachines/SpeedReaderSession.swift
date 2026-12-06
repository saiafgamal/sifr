import Foundation

/// Playback of the one-word-at-a-time speed reader.
///
///     paused ◀──toggle──▶ playing ──last word──▶ finished
///     finished ──toggle──▶ playing from the first word
///     skipping back from the end returns to paused
struct SpeedReaderSession: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        /// The article has no words to show.
        case empty
        case paused
        case playing
        case finished
    }

    let wordCount: Int
    private(set) var index: Int
    private var isPlaying = false

    init(wordCount: Int, progress: Double) {
        self.wordCount = max(wordCount, 0)
        index = min(max(Int(Double(wordCount) * progress), 0), max(wordCount - 1, 0))
    }

    private var lastIndex: Int { max(wordCount - 1, 0) }

    var phase: Phase {
        if wordCount == 0 { return .empty }
        if isPlaying { return .playing }
        return index >= lastIndex ? .finished : .paused
    }

    var progress: Double { Double(index) / Double(max(wordCount - 1, 1)) }
    var remainingWords: Int { max(wordCount - index - 1, 0) }

    mutating func togglePlayback() {
        switch phase {
        case .empty: break
        case .playing: isPlaying = false
        case .paused: isPlaying = true
        case .finished:
            guard wordCount > 1 else { return }
            index = 0
            isPlaying = true
        }
    }

    /// Moves to the next word while playing; stops at the last one.
    mutating func advance() {
        guard phase == .playing else { return }
        index = min(index + 1, lastIndex)
        if index >= lastIndex { isPlaying = false }
    }

    /// Jumps without changing play/pause, except that reaching the end stops.
    mutating func skip(by offset: Int) {
        index = min(max(index + offset, 0), lastIndex)
        if index >= lastIndex { isPlaying = false }
    }

    mutating func startOver() {
        index = 0
        isPlaying = false
    }
}
