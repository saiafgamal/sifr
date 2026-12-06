import Foundation

/// What a web view reports while it loads a page.
enum PageLoadEvent: Equatable, Sendable {
    case started
    case finished
    case failed(String)
}

/// Loading state of an embedded page that replaces itself with an error
/// screen when it fails.
enum PageLoad: Equatable, Sendable {
    case loading
    case loaded
    case failed(String)

    mutating func handle(_ event: PageLoadEvent) {
        switch event {
        case .started: self = .loading
        case .finished: self = .loaded
        case .failed(let message): self = .failed(message)
        }
    }

    /// The reader asked to try again; the page is recreated and loads afresh.
    mutating func retry() { self = .loading }
}

/// The "Download Using Browser" sheet: a page loads, the reader completes any
/// site check, then the loaded page is captured and saved.
///
///     loading ◀──▶ ready ──capture──▶ saving ──saved──▶ (sheet closes)
///                                         └──failed──▶ ready, with an error
///
/// A load failure leaves the sheet `ready` with an error, because whatever
/// did load can still be saved.
struct BrowserCapture: Equatable, Sendable {
    enum Phase: Equatable, Sendable { case loading, ready, saving }

    private var isPageLoading = true
    private var isSaving = false
    private(set) var error: String?

    var phase: Phase {
        if isSaving { return .saving }
        return isPageLoading ? .loading : .ready
    }

    var canCapture: Bool { phase == .ready }
    /// Reloading or closing mid-save would discard the capture.
    var canLeave: Bool { phase != .saving }
    var showsActivity: Bool { phase != .ready }

    mutating func page(_ event: PageLoadEvent) {
        switch event {
        case .started: isPageLoading = true
        case .finished: isPageLoading = false
        case .failed(let message):
            isPageLoading = false
            error = message
        }
    }

    mutating func reload() {
        guard canLeave else { return }
        error = nil
        isPageLoading = true
    }

    /// Returns whether a capture should be taken now.
    mutating func requestCapture() -> Bool {
        guard canCapture else { return false }
        error = nil
        return true
    }

    mutating func captureFailed(_ message: String) { error = message }
    mutating func saveStarted() { isSaving = true }
    mutating func saveFinished(error message: String? = nil) {
        isSaving = false
        if let message { error = message }
    }
}
