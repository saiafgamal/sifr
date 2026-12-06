import AppKit
import OSLog
import UniformTypeIdentifiers

@objc(SifrShareViewController)
final class SifrShareViewController: NSViewController {
    private let logger = Logger(subsystem: "org.sifrapp.Sifr.ShareExtension", category: "intake")
    private let statusLabel = NSTextField(labelWithString: "Saving to Sifr…")
    private let progress = NSProgressIndicator()

    /// One share request, start to finish:
    ///
    ///     waiting ─▶ readingItem ─▶ openingApp ─▶ finished
    ///                     └────────────┴────────▶ failed (shown, then cancelled)
    private enum Phase: Equatable {
        case waiting
        case readingItem
        case openingApp
        case finished
        case failed(String)
    }

    private var phase = Phase.waiting {
        didSet { if phase != oldValue { enter(phase) } }
    }

    override func loadView() {
        let container = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 340, height: 118))
        container.material = .popover
        container.blendingMode = .behindWindow
        container.state = .active

        let image = NSImageView(image: NSImage(systemSymbolName: "text.page", accessibilityDescription: "Sifr")!)
        image.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 24, weight: .medium)
        image.contentTintColor = .controlAccentColor
        image.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 14, weight: .medium)
        statusLabel.textColor = .labelColor
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.maximumNumberOfLines = 2
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        progress.style = .spinning
        progress.controlSize = .small
        progress.startAnimation(nil)
        progress.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(image)
        container.addSubview(statusLabel)
        container.addSubview(progress)
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 22),
            image.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            image.widthAnchor.constraint(equalToConstant: 30),
            image.heightAnchor.constraint(equalToConstant: 30),
            statusLabel.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 14),
            statusLabel.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            progress.leadingAnchor.constraint(equalTo: statusLabel.trailingAnchor, constant: 12),
            progress.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -22),
            progress.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])
        view = container
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        guard phase == .waiting else { return }
        phase = .readingItem
        saveFirstSupportedItem()
    }

    private func saveFirstSupportedItem() {
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        let title = items.compactMap { $0.attributedTitle?.string }.first

        if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.url.identifier) }) {
            load(provider, type: .url, title: title)
            return
        }
        if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) }) {
            load(provider, type: .plainText, title: title)
            return
        }
        fail("This item does not contain a web link.")
    }

    private func load(_ provider: NSItemProvider, type: UTType, title: String?) {
        provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { [weak self] item, error in
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.phase == .readingItem else { return }
                if let error {
                    self.fail(error.localizedDescription)
                    return
                }
                self.logger.info("Loaded shared item as \(String(describing: item.map { Swift.type(of: $0) }), privacy: .public)")
                let value = self.stringValue(from: item)
                guard let value, let deepLink = self.makeDeepLink(value: value, isURL: type == .url, title: title) else {
                    self.fail("This item does not contain a usable web link.")
                    return
                }
                self.phase = .openingApp
                self.extensionContext?.open(deepLink) { opened in
                    DispatchQueue.main.async {
                        guard self.phase == .openingApp else { return }
                        if opened {
                            self.phase = .finished
                        } else {
                            self.fail("Sifr could not be opened.")
                        }
                    }
                }
            }
        }
    }

    private func stringValue(from item: NSSecureCoding?) -> String? {
        switch item {
        case let url as URL: return url.absoluteString
        case let url as NSURL: return url.absoluteString
        case let text as String: return text
        case let text as NSString: return text as String
        case let text as NSAttributedString: return text.string
        case let data as Data:
            return String(data: data, encoding: .utf8)
        case let dictionary as NSDictionary:
            let candidates = dictionary.allValues.compactMap { stringValue(from: $0 as? NSSecureCoding) }
            return candidates.first(where: { $0.hasPrefix("https://") || $0.hasPrefix("http://") })
                ?? candidates.first
        case let array as NSArray:
            let candidates = array.compactMap { stringValue(from: $0 as? NSSecureCoding) }
            return candidates.first(where: { $0.hasPrefix("https://") || $0.hasPrefix("http://") })
                ?? candidates.first
        default: return nil
        }
    }

    private func makeDeepLink(value: String, isURL: Bool, title: String?) -> URL? {
        var components = URLComponents()
        components.scheme = "sifr"
        components.host = "save"
        components.queryItems = [
            URLQueryItem(name: isURL ? "url" : "text", value: value),
            URLQueryItem(name: "title", value: title)
        ].filter { $0.value?.isEmpty == false }
        return components.url
    }

    private func fail(_ message: String) {
        phase = .failed(message)
    }

    /// Everything a phase shows or does on entry.
    private func enter(_ phase: Phase) {
        switch phase {
        case .waiting, .readingItem, .openingApp:
            break
        case .finished:
            extensionContext?.completeRequest(returningItems: nil)
        case .failed(let message):
            statusLabel.stringValue = message
            statusLabel.textColor = .systemRed
            progress.stopAnimation(nil)
            progress.isHidden = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                self?.extensionContext?.cancelRequest(withError: ShareError(message: message))
            }
        }
    }
}

private struct ShareError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
