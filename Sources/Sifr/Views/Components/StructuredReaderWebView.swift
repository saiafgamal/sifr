import AppKit
import SwiftUI
@preconcurrency import WebKit

struct StructuredReaderWebView: NSViewRepresentable {
    let bodyHTML: String
    let baseURL: URL
    let theme: ReaderTheme
    let typeface: ReaderTypeface
    let fontSize: Double
    let lineSpacing: Double
    let direction: ReadingDirection
    let initialProgress: Double
    let highlightTexts: [String]
    let findQuery: String
    let findRequestID: Int
    let findBackwards: Bool
    @Binding var selectedText: String
    let onScrollOffset: (Double) -> Void
    let onProgress: (Double) -> Void
    let onFindResult: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.userContentController.add(context.coordinator, name: "sifrProgress")
        configuration.userContentController.add(context.coordinator, name: "sifrScrollOffset")
        configuration.userContentController.add(context.coordinator, name: "sifrSelection")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsMagnification = true
        webView.setValue(false, forKey: "drawsBackground")
        webView.underPageBackgroundColor = .clear
        QuietScrolling.configureRecursively(in: webView, allowsHorizontalScrolling: false)
        DispatchQueue.main.async {
            QuietScrolling.configureRecursively(in: webView, allowsHorizontalScrolling: false)
        }
        context.coordinator.loadIfNeeded(webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        webView.underPageBackgroundColor = .clear
        QuietScrolling.configureRecursively(in: webView, allowsHorizontalScrolling: false)
        context.coordinator.loadIfNeeded(webView)
        context.coordinator.findIfNeeded(webView)
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "sifrProgress")
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "sifrScrollOffset")
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "sifrSelection")
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: StructuredReaderWebView
        private var loadedSignature: Int?
        private var paintedHighlights: [String] = []
        private var appliedAppearance: String?
        private var handledFindRequestID = 0

        init(parent: StructuredReaderWebView) { self.parent = parent }

        func loadIfNeeded(_ webView: WKWebView) {
            let signature = [
                String(parent.bodyHTML.hashValue), parent.direction.rawValue, parent.baseURL.absoluteString
            ].joined(separator: "|").hashValue
            guard signature != loadedSignature else {
                updateAppearance(webView)
                updateHighlights(webView)
                return
            }
            loadedSignature = signature
            paintedHighlights = parent.highlightTexts
            appliedAppearance = currentAppearanceJSON
            let document = ReaderDocumentBuilder.build(
                bodyHTML: parent.bodyHTML,
                baseURL: parent.baseURL,
                theme: parent.theme,
                typeface: parent.typeface,
                fontSize: parent.fontSize,
                lineSpacing: parent.lineSpacing,
                direction: parent.direction,
                initialProgress: parent.initialProgress,
                highlightTexts: parent.highlightTexts
            )
            webView.loadHTMLString(document, baseURL: parent.baseURL)
        }

        private var currentAppearanceJSON: String {
            ReaderDocumentBuilder.appearanceJSON(
                theme: parent.theme, typeface: parent.typeface, fontSize: parent.fontSize, lineSpacing: parent.lineSpacing
            )
        }

        private func updateAppearance(_ webView: WKWebView) {
            let json = currentAppearanceJSON
            guard !webView.isLoading, json != appliedAppearance else { return }
            appliedAppearance = json
            webView.evaluateJavaScript("window.sifrSetAppearance(\(json))", completionHandler: nil)
        }

        private func updateHighlights(_ webView: WKWebView) {
            guard !webView.isLoading, parent.highlightTexts != paintedHighlights,
                  let data = try? JSONEncoder().encode(parent.highlightTexts),
                  let json = String(data: data, encoding: .utf8) else { return }
            paintedHighlights = parent.highlightTexts
            webView.evaluateJavaScript("window.sifrSetHighlights(\(json))", completionHandler: nil)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
            updateAppearance(webView)
            updateHighlights(webView)
        }

        func findIfNeeded(_ webView: WKWebView) {
            guard parent.findRequestID != handledFindRequestID, !parent.findQuery.isEmpty else { return }
            handledFindRequestID = parent.findRequestID
            let query = ReaderDocumentBuilder.javascriptString(parent.findQuery)
            let script = "(() => { window.sifrFinding = true; const found = window.find(\(query), false, \(parent.findBackwards), true, false, true, false); setTimeout(() => { window.sifrFinding = false; }, 0); return found; })()"
            webView.evaluateJavaScript(script) { [weak self] result, _ in
                let found = (result as? Bool) ?? (result as? NSNumber)?.boolValue ?? false
                Task { @MainActor in self?.parent.onFindResult(found) }
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            switch message.name {
            case "sifrProgress":
                if let value = message.body as? Double { parent.onProgress(value) }
                else if let number = message.body as? NSNumber { parent.onProgress(number.doubleValue) }
            case "sifrScrollOffset":
                if let offset = message.body as? Double { parent.onScrollOffset(offset) }
            case "sifrSelection":
                parent.selectedText = message.body as? String ?? ""
            default: break
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                if isSameDocument(url) { decisionHandler(.allow); return }
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }

        private func isSameDocument(_ url: URL) -> Bool {
            guard url.fragment != nil,
                  var target = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  var base = URLComponents(url: parent.baseURL, resolvingAgainstBaseURL: false) else { return false }
            target.fragment = nil
            base.fragment = nil
            return target.url == base.url
        }
    }
}
