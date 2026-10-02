import AppKit
import Foundation
import Testing
@testable import Sifr

struct ArticleTests {
    @Test func facebookLinksUseInteractiveSourceWhenReaderContentIsUnavailable() {
        let facebookHosts = [
            "https://facebook.com/example/posts/1",
            "https://www.facebook.com/example/posts/1",
            "https://m.facebook.com/example/posts/1",
            "https://web.facebook.com/example/posts/1",
            "https://fb.watch/example"
        ]

        for source in facebookHosts {
            let article = Article(url: URL(string: source)!, title: "Facebook post")
            #expect(article.requiresInteractiveSource)
        }

        let ordinaryArticle = Article(url: URL(string: "https://example.com/article")!, title: "Example")
        #expect(!ordinaryArticle.requiresInteractiveSource)

        let downloadedFacebookArticle = Article(
            url: URL(string: "https://www.facebook.com/example/posts/1")!,
            title: "Facebook post",
            content: "A cached reader copy"
        )
        #expect(!downloadedFacebookArticle.requiresInteractiveSource)
    }

    @Test func detectsArabicDirection() {
        let article = Article(url: URL(string: "https://example.com")!, title: "كيف تقرأ المقالات بتركيز", content: "هذا نص عربي طويل يختبر اتجاه القراءة الصحيح في التطبيق المحلي.")
        #expect(article.resolvedDirection == .rightToLeft)
    }

    @Test func normalizesTagsAndProgress() {
        var article = Article(url: URL(string: "https://example.com")!, title: "Example", tags: [" Research ", "research", "", "SEO"], readingProgress: 1.3)
        article.normalize()
        #expect(article.tags.count == 3)
        #expect(article.readingProgress == 1)
    }

    @Test func decodesNumericHTMLEntitiesInReaderText() {
        let extracted = HTMLTextExtractor.extract("<html><title>اختبار</title><article><p>منصة &#8220;استأجر الآن&#8221;</p></article></html>")
        #expect(extracted.content == "منصة “استأجر الآن”")
    }

    @Test func preservesSemanticReaderStructureAndRemovesPageChrome() {
        let html = """
        <html><head><title>Useful Guide</title></head><body>
        <article class="post" style="color:red">
          <h1>Useful Guide</h1>
          <p>Opening paragraph with <strong>meaning</strong>.</p>
          <h2 id="chapter">First chapter</h2>
          <ul><li>One</li><li>Two</li></ul>
          <blockquote>A useful quotation.</blockquote>
          <script>alert('no')</script><footer>Share this everywhere</footer>
        </article></body></html>
        """
        let extracted = HTMLTextExtractor.extract(html)
        #expect(!extracted.readerHTML.contains("<h1"))
        #expect(extracted.readerHTML.contains("<h2>First chapter</h2>"))
        #expect(extracted.readerHTML.contains("<ul>"))
        #expect(extracted.readerHTML.contains("<blockquote>"))
        #expect(!extracted.readerHTML.contains("<script"))
        #expect(!extracted.readerHTML.contains("<footer"))
        #expect(!extracted.readerHTML.contains("style="))
        #expect(!extracted.readerHTML.contains("id="))
    }

    @Test func readabilityChoosesArticleInsteadOfPageChrome() {
        let html = """
        <html><head><title>Deep Work Guide</title></head><body>
          <header><nav>Home Products Pricing Log in Subscribe</nav></header>
          <div class="cookie">This website uses cookies. Privacy policy. Accept all cookies.</div>
          <main>
            <article>
              <h1>Deep Work Guide</h1>
              <h2>This week in the newsletter</h2>
              <p>A partner message that is editorial prose but not part of the saved topic.</p>
              <p>To the main topic: Deep Work Guide</p>
              <p>Focused reading requires an environment that protects attention from interruption and preserves a clear train of thought.</p>
              <h2>Build a reading ritual</h2>
              <p>Choose a stable time, remove notifications, and record one useful idea after every substantial section.</p>
              <p>This paragraph is deliberately long enough to precede a malformed standalone brand label in the source document.</p>
              <p>Property Finder</p>
              <p>This following paragraph is deliberately long enough to establish that the isolated label above is a section heading.</p>
              <h2>Review the result</h2>
              <ul><li>Protect the time</li><li>Capture the insight</li></ul>
            </article>
          </main>
          <footer>About Careers Advertise Terms Privacy Contact</footer>
        </body></html>
        """
        let extracted = HTMLTextExtractor.extractReadable(html, baseURL: URL(string: "https://example.com/guide"))
        #expect(extracted.content.contains("Focused reading requires"))
        #expect(extracted.readerHTML.contains("Build a reading ritual"))
        #expect(!extracted.content.contains("Accept all cookies"))
        #expect(!extracted.content.contains("Careers Advertise"))
        #expect(!extracted.content.contains("partner message"))
        #expect(extracted.content.hasPrefix("Focused reading requires"))
        #expect(extracted.readerHTML.contains("<h2>Property Finder</h2>"))
    }

    @Test func substackNewsletterPostIsNotRemovedAsPageChrome() {
        let html = """
        <html><head>
          <title>How to Look at Data for SEO</title>
          <meta name="author" content="Sara Taher">
        </head><body>
          <article class="typography newsletter-post post">
            <h1>How to Look at Data for SEO</h1>
            <div class="available-content">
              <div class="body markup">
                <p>Useful SEO analysis begins by asking what decision the data needs to support, rather than collecting every available metric without a clear purpose.</p>
                <h2>Build a framework for analysis</h2>
                <p>Compare the current result with a relevant baseline, investigate the context around meaningful changes, and document assumptions before drawing a conclusion.</p>
                <p>A reliable interpretation connects search behavior, business outcomes, and technical evidence so that the recommendation can be tested and improved.</p>
              </div>
            </div>
          </article>
          <div id="discussion"><h4>Discussion about this post</h4></div>
        </body></html>
        """

        let extracted = HTMLTextExtractor.extractReadable(
            html,
            baseURL: URL(string: "https://www.seoriddler.com/p/how-to-look-at-data-for-seo")
        )

        #expect(extracted.content.contains("Useful SEO analysis begins"))
        #expect(extracted.readerHTML.contains("Build a framework for analysis"))
        #expect(!extracted.content.contains("Discussion about this post"))
    }

    @Test @MainActor func structuredDocumentIncludesHierarchyAndRTLDirection() {
        let document = ReaderDocumentBuilder.build(
            bodyHTML: "<h2>عنوان القسم</h2><p>فقرة منظمة.</p>",
            baseURL: URL(string: "https://example.com/article")!,
            theme: .paper,
            typeface: .systemSerif,
            fontSize: 20,
            lineSpacing: 8,
            direction: .rightToLeft,
            initialProgress: 0,
            highlightTexts: ["فقرة منظمة."]
        )
        #expect(document.contains("dir=\"rtl\""))
        #expect(document.contains("<h2>عنوان القسم</h2>"))
        #expect(document.contains("h2 {"))
        #expect(document.contains("blockquote"))
        #expect(document.contains("Content-Security-Policy"))
        #expect(document.contains("فقرة منظمة."))
        #expect(document.contains("CSS.highlights"))
        #expect(document.contains("cleanUnavailableMedia"))
        #expect(document.contains("!source.startsWith('data:')"))
        #expect(document.contains("::-webkit-scrollbar"))
        #expect(document.contains("html.sifr-scrolling"))
        #expect(document.contains("classList.remove('sifr-scrolling')"))
    }

    @Test @MainActor func readerScrollViewsUseNonIntrusiveOverlayScrollers() {
        let articleScrollView = NSScrollView()
        QuietScrolling.configure(articleScrollView, allowsHorizontalScrolling: false)

        #expect(articleScrollView.scrollerStyle == .overlay)
        #expect(articleScrollView.autohidesScrollers)
        #expect(articleScrollView.hasVerticalScroller)
        #expect(!articleScrollView.hasHorizontalScroller)

        let pdfContainer = NSView()
        let pdfScrollView = NSScrollView()
        pdfContainer.addSubview(pdfScrollView)
        QuietScrolling.configureRecursively(in: pdfContainer, allowsHorizontalScrolling: true)

        #expect(pdfScrollView.scrollerStyle == .overlay)
        #expect(pdfScrollView.autohidesScrollers)
        #expect(pdfScrollView.hasHorizontalScroller)
    }

    @Test @MainActor func installedFontFamilyReachesTheRenderedReaderDocument() {
        let typeface = ReaderTypeface(rawValue: "Helvetica Neue")
        let document = ReaderDocumentBuilder.build(
            bodyHTML: "<p>Font verification</p>",
            baseURL: URL(string: "https://example.com/font")!,
            theme: .paper,
            typeface: typeface,
            fontSize: 21,
            lineSpacing: 7,
            direction: .leftToRight,
            initialProgress: 0
        )

        #expect(ReaderTypeface.installedOptions.contains(typeface))
        #expect(document.contains("font-family: \"Helvetica Neue\""))
        #expect(typeface.nsFont(size: 21).familyName == "Helvetica Neue")
    }

    @Test @MainActor func everyFixedReaderThemeMeetsContrastTargets() throws {
        for theme in ReaderTheme.allCases {
            for backdrop in [theme.background, theme.backgroundDetail] {
                let background = try #require(NSColor(backdrop).usingColorSpace(.sRGB))
                let foreground = try #require(NSColor(theme.foreground).usingColorSpace(.sRGB))
                let secondary = try #require(NSColor(theme.secondaryForeground).usingColorSpace(.sRGB))
                let favorite = try #require(NSColor(theme.favoriteForeground).usingColorSpace(.sRGB))

                let highlightBackground = try #require(NSColor(theme.highlightBackground).usingColorSpace(.sRGB))
                let highlightForeground = try #require(NSColor(theme.highlightForeground).usingColorSpace(.sRGB))
                let surface = try #require(NSColor(theme.controlSurface).usingColorSpace(.sRGB))
                let renderedSurface = NSColor(srgbRed: surface.redComponent * surface.alphaComponent + background.redComponent * (1 - surface.alphaComponent),
                                              green: surface.greenComponent * surface.alphaComponent + background.greenComponent * (1 - surface.alphaComponent),
                                              blue: surface.blueComponent * surface.alphaComponent + background.blueComponent * (1 - surface.alphaComponent), alpha: 1)
                #expect(contrast(highlightForeground, over: highlightBackground) >= 7, "\(theme.title) saved highlight text")
                #expect(contrast(foreground, over: renderedSurface) >= 7, "\(theme.title) code and control text")
                #expect(contrast(secondary, over: renderedSurface) >= 4.5, "\(theme.title) secondary control text")
                print("Theme contrast \(theme.title): body=\(contrast(foreground, over: background)), secondary=\(contrast(secondary, over: background)), control=\(contrast(foreground, over: renderedSurface)), highlight=\(contrast(highlightForeground, over: highlightBackground))")

                #expect(contrast(foreground, over: background) >= 7, "\(theme.title) primary text must meet AAA contrast")
                #expect(contrast(secondary, over: background) >= 4.5, "\(theme.title) metadata must meet AA contrast")
                #expect(contrast(favorite, over: background) >= 3, "\(theme.title) favorite symbol must meet non-text contrast")
            }
        }
    }

    @Test func retiredThemesResolveToDarkAndKeptThemesRemainStable() {
        for raw in ["system", "ivory", "cream", "sepia", "sage", "mist", "rose", "lavender", "stone"] {
            #expect(ReaderTheme.resolved(raw) == .charcoal)
        }
        for theme in ReaderTheme.allCases {
            #expect(ReaderTheme.resolved(theme.rawValue) == theme)
        }
        #expect(ReaderTheme.allCases.filter { !$0.isDark } == [.paper, .linen, .sand])
    }

    @MainActor
    private func contrast(_ foreground: NSColor, over background: NSColor) -> Double {
        let alpha = foreground.alphaComponent
        let red = foreground.redComponent * alpha + background.redComponent * (1 - alpha)
        let green = foreground.greenComponent * alpha + background.greenComponent * (1 - alpha)
        let blue = foreground.blueComponent * alpha + background.blueComponent * (1 - alpha)
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let foregroundLuminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        let backgroundLuminance = 0.2126 * linear(background.redComponent) + 0.7152 * linear(background.greenComponent) + 0.0722 * linear(background.blueComponent)
        return (max(foregroundLuminance, backgroundLuminance) + 0.05) / (min(foregroundLuminance, backgroundLuminance) + 0.05)
    }
}
