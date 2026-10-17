import AppKit
import Foundation
import SwiftUI

enum ReaderDocumentBuilder {
    static func build(
        bodyHTML: String,
        baseURL: URL,
        theme: ReaderTheme,
        typeface: ReaderTypeface,
        fontSize: Double,
        lineSpacing: Double,
        direction: ReadingDirection,
        initialProgress: Double,
        highlightTexts: [String] = []
    ) -> String {
        let foreground = cssColor(NSColor(theme.foreground))
        let background = cssColor(NSColor(theme.background))
        let subtle = cssColor(NSColor(theme.secondaryForeground))
        let border = cssColor(NSColor(theme.controlBorder))
        let surface = cssColor(NSColor(theme.controlSurface))
        let lineHeight = 1.45 + min(max(lineSpacing, 2), 16) / 28
        let directionValue = direction == .rightToLeft ? "rtl" : "ltr"
        let highlightsJSON = encodedJSON(highlightTexts)
        let fontStack = typeface.cssFontStack

        return """
        <!doctype html>
        <html lang="" dir="\(directionValue)">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'unsafe-inline';">
          <base href="\(escapeAttribute(baseURL.absoluteString))">
          <style>
            :root {
              color-scheme: \(theme.cssColorScheme);
              --reader-fg: \(foreground);
              --reader-bg: \(background);
              --reader-subtle: \(subtle);
              --reader-border: \(border);
              --reader-surface: \(surface);
              --reader-scrollbar: color-mix(in srgb, var(--reader-fg) 34%, transparent);
            }
            * { box-sizing: border-box; }
            html { background: transparent; }
            ::-webkit-scrollbar { width: 0; height: 0; background: transparent; }
            ::-webkit-scrollbar-track, ::-webkit-scrollbar-corner { background: transparent; }
            ::-webkit-scrollbar-thumb {
              min-height: 42px;
              background: transparent;
              border: 3px solid transparent;
              border-radius: 999px;
              background-clip: padding-box;
            }
            html:hover::-webkit-scrollbar-thumb,
            html.sifr-scrolling::-webkit-scrollbar-thumb,
            ::-webkit-scrollbar-thumb:hover { background-color: var(--reader-scrollbar); }
            #sifr-scroll-rail {
              position: fixed; inset: 8px 2px 8px auto; width: 14px;
              z-index: 2147483647; opacity: 0; transition: opacity 180ms ease;
              direction: ltr; touch-action: none; user-select: none;
            }
            html:hover #sifr-scroll-rail, html.sifr-scrolling #sifr-scroll-rail,
            #sifr-scroll-rail:focus-visible, #sifr-scroll-rail.dragging { opacity: 1; }
            #sifr-scroll-rail[hidden] { display: none; }
            #sifr-scroll-thumb {
              position: absolute; top: 0; right: 4px; width: 5px;
              border-radius: 99px; background: var(--reader-fg); opacity: .38;
            }
            #sifr-scroll-rail:hover #sifr-scroll-thumb { opacity: .65; }
            @media (prefers-reduced-motion: reduce) {
              #sifr-scroll-rail { transition: none; }
            }
            body {
              margin: 0;
              padding: 38px 34px 110px;
              background: transparent;
              color: var(--reader-fg);
              font-family: \(fontStack);
              font-size: \(fontSize)px;
              line-height: \(lineHeight);
              direction: \(directionValue);
              text-align: start;
              overflow-wrap: anywhere;
              -webkit-font-smoothing: antialiased;
              text-rendering: optimizeLegibility;
            }
            article, main, section { display: block; }
            section:empty, p:empty { display: none; }
            h1, h2, h3, h4, h5, h6 {
              color: var(--reader-fg);
              font-family: inherit;
              text-align: start;
              text-wrap: balance;
              break-after: avoid;
            }
            h1 { font-size: 2.05em; line-height: 1.15; margin: 0 0 .8em; font-weight: 760; }
            h2 {
              font-size: 1.48em;
              line-height: 1.25;
              margin: 2.15em 0 .72em;
              padding-block-end: .28em;
              border-block-end: 1px solid var(--reader-border);
              font-weight: 740;
            }
            h3 { font-size: 1.23em; line-height: 1.3; margin: 1.75em 0 .58em; font-weight: 720; }
            h4, h5, h6 { font-size: 1.02em; margin: 1.45em 0 .45em; font-weight: 700; }
            p { margin: 0 0 1.18em; }
            strong, b { font-weight: 720; }
            em, i { font-style: italic; }
            a {
              color: var(--reader-fg);
              text-decoration-color: var(--reader-subtle);
              text-decoration-thickness: .07em;
              text-underline-offset: .18em;
            }
            ul, ol { margin: .25em 0 1.3em; padding-inline-start: 1.55em; }
            li { padding-inline-start: .18em; margin: .34em 0; }
            li::marker { color: var(--reader-subtle); }
            blockquote {
              margin: 1.55em 0;
              padding: .25em 1.05em;
              border-inline-start: 4px solid var(--reader-border);
              color: var(--reader-subtle);
              font-size: 1.02em;
            }
            blockquote p:last-child { margin-bottom: 0; }
            hr { border: 0; border-block-start: 1px solid var(--reader-border); margin: 2.2em 0; }
            figure { margin: 1.8em 0 2em; }
            img { display: block; max-width: 100%; height: auto; margin: 0 auto; border-radius: 10px; }
            figcaption { color: var(--reader-subtle); font-size: .78em; line-height: 1.45; margin-top: .65em; text-align: center; }
            pre {
              direction: ltr;
              text-align: left;
              white-space: pre-wrap;
              background: var(--reader-surface);
              border: 1px solid var(--reader-border);
              border-radius: 10px;
              padding: 1em 1.1em;
              overflow-x: auto;
              font: .82em/1.55 ui-monospace, SFMono-Regular, Menlo, monospace;
            }
            code { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: .88em; unicode-bidi: isolate; direction: ltr; }
            p code, li code { background: var(--reader-surface); border-radius: 4px; padding: .08em .28em; }
            table { width: 100%; border-collapse: collapse; margin: 1.5em 0; font-size: .88em; }
            th, td { border-block-end: 1px solid var(--reader-border); padding: .65em; text-align: start; vertical-align: top; }
            th { font-weight: 700; background: var(--reader-surface); }
            #sifr-article [dir="ltr"] { text-align: left; }
            #sifr-article [dir="rtl"] { text-align: right; }
            #sifr-article figcaption[dir] { text-align: center; }
            .sifr-kicker { color: var(--reader-subtle); font-size: .78em; letter-spacing: .06em; text-transform: uppercase; }
            ::selection { background: color-mix(in srgb, var(--reader-fg) 22%, transparent); }
            ::highlight(sifr-saved) {
              background: \(cssColor(NSColor(theme.highlightBackground)));
              color: \(cssColor(NSColor(theme.highlightForeground)));
            }
            @media (max-width: 620px) {
              body { padding: 30px 24px 90px; }
              h1 { font-size: 1.75em; }
              h2 { font-size: 1.34em; }
            }
          </style>
        </head>
        <body>
          <article id="sifr-article">\(bodyHTML)</article>
          <div id="sifr-scroll-rail" role="scrollbar" aria-label="Article scroll position"
               aria-controls="sifr-article" aria-orientation="vertical" aria-valuemin="0"
               aria-valuemax="100" aria-valuenow="0" tabindex="0" hidden>
            <div id="sifr-scroll-thumb"></div>
          </div>
          <script>
            (() => {
              let scrollTimer = null;
              let restoringPosition = true;
              const rail = document.getElementById('sifr-scroll-rail');
              const thumb = document.getElementById('sifr-scroll-thumb');
              let drag = null;
              const scrollMetrics = () => {
                const height = window.innerHeight;
                const total = document.documentElement.scrollHeight;
                const track = Math.max(height - 16, 1);
                const size = Math.min(track, Math.max(36, track * height / total));
                return { max: Math.max(total - height, 0), travel: track - size, size };
              };
              const updateScrollbar = () => {
                const m = scrollMetrics();
                rail.hidden = m.max <= 1;
                const progress = m.max ? Math.min(1, Math.max(0, window.scrollY / m.max)) : 0;
                thumb.style.height = m.size + 'px';
                thumb.style.transform = 'translateY(' + progress * m.travel + 'px)';
                rail.setAttribute('aria-valuenow', Math.round(progress * 100));
              };
              rail.addEventListener('pointerdown', event => {
                if (event.button !== 0) return;
                event.preventDefault();
                const m = scrollMetrics();
                if (event.target !== thumb) {
                  const position = event.clientY - rail.getBoundingClientRect().top - m.size / 2;
                  window.scrollTo(0, Math.max(0, Math.min(1, position / Math.max(m.travel, 1))) * m.max);
                }
                drag = { y: event.clientY, offset: window.scrollY };
                rail.classList.add('dragging');
                rail.setPointerCapture(event.pointerId);
              });
              rail.addEventListener('pointermove', event => {
                if (!drag) return;
                const m = scrollMetrics();
                window.scrollTo(0, drag.offset + (event.clientY - drag.y) * m.max / Math.max(m.travel, 1));
              });
              const endDrag = () => { drag = null; rail.classList.remove('dragging'); };
              rail.addEventListener('lostpointercapture', endDrag);
              rail.addEventListener('pointercancel', endDrag);
              rail.addEventListener('pointerup', endDrag);
              rail.addEventListener('keydown', event => {
                const movements = { ArrowDown: 40, ArrowUp: -40, PageDown: innerHeight * .9, PageUp: -innerHeight * .9 };
                if (event.key in movements) window.scrollBy(0, movements[event.key]);
                else if (event.key === 'Home') window.scrollTo(0, 0);
                else if (event.key === 'End') window.scrollTo(0, scrollMetrics().max);
                else return;
                event.preventDefault();
              });
              window.addEventListener('scroll', updateScrollbar, { passive: true });
              window.addEventListener('resize', updateScrollbar);
              new ResizeObserver(updateScrollbar).observe(document.body);
              updateScrollbar();
              const docRTL = document.documentElement.dir === 'rtl';
              const rtlLetters = /[\\u0590-\\u08FF\\uFB1D-\\uFDFF\\uFE70-\\uFEFF]/g;
              const letters = /\\p{L}/gu;
              for (const block of document.querySelectorAll('#sifr-article :is(p, li, h1, h2, h3, h4, h5, h6, td, th, blockquote, figcaption)')) {
                if (block.hasAttribute('dir') || block.closest('pre')) continue;
                const text = block.textContent;
                const letterCount = (text.match(letters) || []).length;
                if (!letterCount) continue;
                const rtl = (text.match(rtlLetters) || []).length / letterCount > 0.25;
                if (rtl !== docRTL) block.dir = rtl ? 'rtl' : 'ltr';
              }
              let savedHighlights = \(highlightsJSON);
              const removeEmptyMediaContainer = element => {
                let parent = element.parentElement;
                element.remove();
                if (!parent) return;
                const collapsible = ['P', 'FIGURE', 'PICTURE', 'A'];
                if (collapsible.includes(parent.tagName) && !parent.textContent.trim() && !parent.querySelector('img, video, audio, svg')) {
                  parent.remove();
                }
              };
              const cleanUnavailableMedia = () => {
                for (const image of [...document.images]) {
                  const source = image.getAttribute('src') || '';
                  if (!source.startsWith('data:')) {
                    removeEmptyMediaContainer(image);
                    continue;
                  }
                  image.addEventListener('error', () => removeEmptyMediaContainer(image), { once: true });
                }
              };
              const paintSavedHighlights = () => {
                if (!window.CSS || !CSS.highlights || typeof Highlight === 'undefined') return;
                const walker = document.createTreeWalker(document.querySelector('article'), NodeFilter.SHOW_TEXT);
                const nodes = [];
                let fullText = '';
                while (walker.nextNode()) {
                  const node = walker.currentNode;
                  nodes.push({ node, start: fullText.length, end: fullText.length + node.data.length });
                  fullText += node.data;
                }
                const ranges = [];
                const escapeRegExp = s => s.replace(/[.*+?^${}()|[\\]\\\\]/g, '\\\\$&');
                for (const phrase of savedHighlights) {
                  const words = (phrase || '').trim().split(/\\s+/).filter(Boolean);
                  if (!words.length) continue;
                  const pattern = new RegExp(words.map(escapeRegExp).join('\\\\s*'), 'g');
                  let match;
                  while ((match = pattern.exec(fullText))) {
                    if (!match[0].length) { pattern.lastIndex++; continue; }
                    const start = match.index;
                    const end = start + match[0].length;
                    const startEntry = nodes.find(entry => start >= entry.start && start < entry.end);
                    const endEntry = [...nodes].reverse().find(entry => end > entry.start && end <= entry.end);
                    if (startEntry && endEntry) {
                      const range = new Range();
                      range.setStart(startEntry.node, start - startEntry.start);
                      range.setEnd(endEntry.node, end - endEntry.start);
                      ranges.push(range);
                    }
                  }
                }
                CSS.highlights.set('sifr-saved', new Highlight(...ranges));
              };
              window.sifrSetHighlights = highlights => {
                savedHighlights = highlights;
                paintSavedHighlights();
                window.getSelection()?.removeAllRanges();
              };
              window.sifrSetAppearance = a => {
                const root = document.documentElement.style, body = document.body.style;
                root.colorScheme = a.colorScheme;
                root.setProperty('--reader-fg', a.fg);
                root.setProperty('--reader-bg', a.bg);
                root.setProperty('--reader-subtle', a.subtle);
                root.setProperty('--reader-border', a.border);
                root.setProperty('--reader-surface', a.surface);
                body.fontFamily = a.font;
                body.fontSize = a.size;
                body.lineHeight = a.leading;
              };
              const postProgress = () => {
                const scrollable = document.documentElement.scrollHeight - window.innerHeight;
                if (scrollable <= 0) return;
                window.webkit.messageHandlers.sifrProgress.postMessage(Math.min(Math.max(window.scrollY / scrollable, 0), 1));
              };
              window.addEventListener('scroll', () => {
                if (restoringPosition) return;
                window.webkit.messageHandlers.sifrScrollOffset.postMessage(window.scrollY);
                document.documentElement.classList.add('sifr-scrolling');
                clearTimeout(scrollTimer);
                scrollTimer = setTimeout(() => {
                  postProgress();
                  document.documentElement.classList.remove('sifr-scrolling');
                }, 650);
              }, { passive: true });
              document.addEventListener('selectionchange', () => {
                if (window.sifrFinding) { window.webkit.messageHandlers.sifrSelection.postMessage(''); return; }
                window.webkit.messageHandlers.sifrSelection.postMessage(window.getSelection().toString());
              });
              window.addEventListener('load', async () => {
                cleanUnavailableMedia();
                await Promise.all([...document.images].map(image => image.decode ? image.decode().catch(() => {}) : Promise.resolve()));
                paintSavedHighlights();
                const progress = \(min(max(initialProgress, 0), 1));
                requestAnimationFrame(() => requestAnimationFrame(() => {
                  const max = Math.max(document.documentElement.scrollHeight - window.innerHeight, 0);
                  window.scrollTo(0, max * progress);
                  setTimeout(() => {
                    restoringPosition = false;
                    window.webkit.messageHandlers.sifrScrollOffset.postMessage(window.scrollY);
                    postProgress();
                  }, 180);
                }));
              });
            })();
          </script>
        </body>
        </html>
        """
    }

    static func appearanceJSON(theme: ReaderTheme, typeface: ReaderTypeface, fontSize: Double, lineSpacing: Double) -> String {
        let values: [String: String] = [
            "colorScheme": theme.cssColorScheme,
            "fg": cssColor(NSColor(theme.foreground)),
            "bg": cssColor(NSColor(theme.background)),
            "subtle": cssColor(NSColor(theme.secondaryForeground)),
            "border": cssColor(NSColor(theme.controlBorder)),
            "surface": cssColor(NSColor(theme.controlSurface)),
            "font": typeface.cssFontStack,
            "size": "\(fontSize)px",
            "leading": "\(1.45 + min(max(lineSpacing, 2), 16) / 28)"
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(values), let json = String(data: data, encoding: .utf8) else { return "{}" }
        return json.replacingOccurrences(of: "</", with: "<\\/")
    }

    private static func cssColor(_ color: NSColor) -> String {
        guard let rgb = color.usingColorSpace(.sRGB) else { return "#000000" }
        return String(format: "rgba(%d,%d,%d,%.3f)", Int(rgb.redComponent * 255), Int(rgb.greenComponent * 255), Int(rgb.blueComponent * 255), rgb.alphaComponent)
    }

    private static func escapeAttribute(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func javascriptString(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let json = String(data: data, encoding: .utf8) else { return "\"\"" }
        return json.replacingOccurrences(of: "</", with: "<\\/")
    }

    private static func encodedJSON(_ values: [String]) -> String {
        guard let data = try? JSONEncoder().encode(values),
              let json = String(data: data, encoding: .utf8) else { return "[]" }
        return json.replacingOccurrences(of: "</", with: "<\\/")
    }
}
