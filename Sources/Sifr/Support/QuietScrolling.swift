import AppKit

@MainActor
enum QuietScrolling {
    static func configure(_ scrollView: NSScrollView, allowsHorizontalScrolling: Bool) {
        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = allowsHorizontalScrolling
        scrollView.horizontalScrollElasticity = allowsHorizontalScrolling ? .automatic : .none
    }

    static func configureRecursively(in view: NSView, allowsHorizontalScrolling: Bool) {
        if let scrollView = view as? NSScrollView {
            configure(scrollView, allowsHorizontalScrolling: allowsHorizontalScrolling)
        }
        for subview in view.subviews {
            configureRecursively(in: subview, allowsHorizontalScrolling: allowsHorizontalScrolling)
        }
    }
}
