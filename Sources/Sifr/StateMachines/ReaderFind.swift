import Foundation

/// Find-in-article. The bar is closed or open; while open, the last search
/// either found something or did not. `requestID` and `focusID` are counters
/// the AppKit views watch: a new value means "search again" / "focus the field".
struct ReaderFind: Equatable, Sendable {
    enum Outcome: Equatable, Sendable { case none, noMatch }

    private(set) var isOpen = false
    /// Editing the query clears the previous outcome.
    var query = "" { didSet { if query != oldValue { outcome = .none } } }
    private(set) var outcome: Outcome = .none
    private(set) var requestID = 0
    private(set) var backwards = false
    private(set) var focusID = 0

    var status: String? { outcome == .noMatch ? "No match" : nil }

    /// Opens the bar, or refocuses it when it is already open.
    mutating func open() {
        isOpen = true
        focusID += 1
    }

    mutating func toggle() {
        if isOpen { close() } else { isOpen = true }
    }

    mutating func close() {
        isOpen = false
        outcome = .none
    }

    /// A different article is shown: start from a closed, empty bar.
    mutating func reset() {
        close()
        query = ""
    }

    mutating func search(backwards: Bool) {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if query != clean { query = clean }
        self.backwards = backwards
        requestID += 1
    }

    mutating func report(found: Bool) {
        outcome = found ? .none : .noMatch
    }
}

/// How the notes and highlights inspector is shown. It is requested by the
/// reader, and the window width decides the form it takes.
enum InspectorPresentation: Equatable, Sendable {
    case hidden
    case sidebar
    case sheet

    init(isRequested: Bool, isCompact: Bool) {
        self = !isRequested ? .hidden : (isCompact ? .sheet : .sidebar)
    }
}
