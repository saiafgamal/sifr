import AppKit
import SwiftUI
@preconcurrency import WebKit

struct BrowserArticleDownloadSheet: ViewModifier {
    let store: LibraryStore
    let isPresentationAllowed: Bool
    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(
            get: { isPresentationAllowed && store.browserArticleID != nil },
            set: { if !$0 { store.dismissBrowserDownload() } }
        )) {
            if let article = store.article(id: store.browserArticleID) {
                BrowserArticleDownloadView(article: article, store: store)
            }
        }
    }
}

struct BrowserArticleDownloadView: View {
    let article: Article
    let store: LibraryStore
    @State private var capture = BrowserCapture()
    @State private var captureRequest = 0
    @State private var reloadID = 0
    @State private var displayedURL = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Download Using Browser").font(.headline)
                    Text("Complete any site verification, then choose Save Loaded Article.")
                        .font(.callout).foregroundStyle(.secondary)
                    Text(displayedURL.isEmpty ? article.url.absoluteString : displayedURL)
                        .font(.caption).lineLimit(1).textSelection(.enabled)
                }
                Spacer()
                if capture.showsActivity { ProgressView().controlSize(.small) }
                Button("Reload") { capture.reload(); reloadID += 1 }
                    .disabled(!capture.canLeave)
                Button("Done") { store.dismissBrowserDownload() }
                    .disabled(!capture.canLeave)
            }.padding(16)
            Divider()
            if let error = capture.error {
                Text(error).font(.callout).foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
            ArticleCaptureWebView(
                url: article.url, captureRequest: captureRequest, displayedURL: $displayedURL,
                onLoadEvent: { capture.page($0) },
                onCaptureFailed: { capture.captureFailed($0) }
            ) { html, loadedURL in
                capture.saveStarted()
                Task {
                    do {
                        try await store.saveBrowserArticle(article.id, html: html, loadedURL: loadedURL)
                        capture.saveFinished()
                    } catch { capture.saveFinished(error: error.localizedDescription) }
                }
            }
            .id(reloadID)
            Divider()
            HStack {
                Text("Only the loaded page is saved locally. Verification is not bypassed.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Save Loaded Article") { if capture.requestCapture() { captureRequest += 1 } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!capture.canCapture)
            }.padding(16)
        }
        .frame(minWidth: 850, idealWidth: 1050, minHeight: 600, idealHeight: 740)
    }
}

private struct ArticleCaptureWebView: NSViewRepresentable {
    let url: URL
    let captureRequest: Int
    @Binding var displayedURL: String
    let onLoadEvent: (PageLoadEvent) -> Void
    let onCaptureFailed: (String) -> Void
    let onCapture: (String, URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        guard captureRequest != context.coordinator.lastCapture else { return }
        context.coordinator.lastCapture = captureRequest
        guard captureRequest > 0 else { return }
        Task { @MainActor in
            do {
                // Capture URL and DOM together, without a new network request or cookie export.
                guard let snapshot = try await webView.evaluateJavaScript("({html: document.documentElement.outerHTML, url: location.href})") as? [String: String],
                      let html = snapshot["html"], let rawURL = snapshot["url"],
                      let loadedURL = URL(string: rawURL),
                      ["http", "https"].contains(loadedURL.scheme ?? "") else {
                    throw ArticleExtractionError.emptyPage
                }
                onCapture(html, loadedURL)
            } catch { onCaptureFailed(error.localizedDescription) }
        }
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.navigationDelegate = nil
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: ArticleCaptureWebView
        var lastCapture: Int
        init(parent: ArticleCaptureWebView) {
            self.parent = parent
            self.lastCapture = parent.captureRequest
        }
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation?) {
            parent.onLoadEvent(.started)
            parent.displayedURL = webView.url?.absoluteString ?? parent.url.absoluteString
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
            parent.onLoadEvent(.finished)
            parent.displayedURL = webView.url?.absoluteString ?? parent.url.absoluteString
        }
        private static func isInterruption(_ error: Error) -> Bool {
            let nsError = error as NSError
            return (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled)
                || (nsError.domain == "WebKitErrorDomain" && nsError.code == 102)
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: Error) {
            guard !Self.isInterruption(error) else { return }
            parent.onLoadEvent(.failed(error.localizedDescription))
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: Error) {
            guard !Self.isInterruption(error) else { return }
            parent.onLoadEvent(.failed(error.localizedDescription))
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url,
                  ["http", "https", "about"].contains(url.scheme?.lowercased() ?? "") else {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
