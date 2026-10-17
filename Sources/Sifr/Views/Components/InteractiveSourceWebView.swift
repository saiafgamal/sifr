import AppKit
import SwiftUI
@preconcurrency import WebKit

struct InteractiveSourceWebView: NSViewRepresentable {
    let url: URL
    @Binding var isLoading: Bool
    @Binding var errorMessage: String?

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.userContentController.addUserScript(WKUserScript(
            source: Self.quietScrollbarScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        ))

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.customUserAgent = Self.safariUserAgent
        context.coordinator.loadIfNeeded(webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.loadIfNeeded(webView)
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    private static let safariUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    // Keep page scrolling native, including nested post/comment panels and RTL pages.
    private static let quietScrollbarScript = #"""
    (() => {
      const style = document.createElement('style');
      style.textContent = `
        ::-webkit-scrollbar { width: 9px !important; height: 9px !important; background: transparent !important; }
        ::-webkit-scrollbar-track, ::-webkit-scrollbar-corner { background: transparent !important; }
        ::-webkit-scrollbar-thumb {
          background: transparent !important;
          border: 3px solid transparent !important;
          border-radius: 999px !important;
          background-clip: padding-box !important;
          min-height: 42px !important;
        }
        :hover::-webkit-scrollbar-thumb,
        .sifr-scroll-active::-webkit-scrollbar-thumb {
          background-color: rgba(128, 128, 128, .45) !important;
        }
        ::-webkit-scrollbar-thumb:hover { background-color: rgba(128, 128, 128, .65) !important; }
      `;
      (document.head || document.documentElement).appendChild(style);
      const timers = new WeakMap();
      document.addEventListener('scroll', event => {
        const target = event.target === document ? document.documentElement : event.target;
        if (!(target instanceof Element)) return;
        target.classList.add('sifr-scroll-active');
        clearTimeout(timers.get(target));
        timers.set(target, setTimeout(() => {
          target.classList.remove('sifr-scroll-active');
          timers.delete(target);
        }, 650));
      }, { passive: true, capture: true });
    })();
    """#

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var parent: InteractiveSourceWebView
        private var requestedURL: URL?

        init(parent: InteractiveSourceWebView) { self.parent = parent }

        func loadIfNeeded(_ webView: WKWebView) {
            guard requestedURL != parent.url else { return }
            requestedURL = parent.url
            parent.errorMessage = nil
            webView.load(URLRequest(url: parent.url, timeoutInterval: 30))
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation?) {
            parent.isLoading = true
            parent.errorMessage = nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
            parent.isLoading = false
        }

        // A newer navigation replaced this one, or WebKit handed the response off; neither is a page failure.
        private static func isInterruption(_ error: Error) -> Bool {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled { return true }
            if nsError.domain == "WebKitErrorDomain", nsError.code == 102 { return true }
            return false
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation?,
            withError error: Error
        ) {
            guard !Self.isInterruption(error) else { return }
            parent.isLoading = false
            parent.errorMessage = error.localizedDescription
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: Error) {
            guard !Self.isInterruption(error) else { return }
            parent.isLoading = false
            parent.errorMessage = error.localizedDescription
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            guard let destination = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            if ["http", "https", "about"].contains(destination.scheme?.lowercased() ?? "") {
                decisionHandler(.allow)
            } else {
                NSWorkspace.shared.open(destination)
                decisionHandler(.cancel)
            }
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let requestURL = navigationAction.request.url { webView.load(URLRequest(url: requestURL)) }
            return nil
        }
    }
}
