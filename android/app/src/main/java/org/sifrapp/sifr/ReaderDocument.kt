package org.sifrapp.sifr

import org.json.JSONArray
import org.json.JSONObject

object ReaderDocument {
    fun build(article: Article, theme: ReaderTheme, size: Int, spacing: Float, font: String, fontData: String? = null): String {
        val direction = if (article.isRtl) "rtl" else "ltr"
        val family = when (font) { "serif" -> "serif"; "monospace" -> "monospace"; "custom" -> "SifrImported, sans-serif"; else -> "sans-serif" }
        val fontFace = if (fontData != null) "@font-face {font-family:SifrImported;src:url(data:font/ttf;base64,$fontData)}" else ""
        val content = HtmlPolicy.sanitize(article.readerHTML.ifBlank { "<p>${HtmlPolicy.escape(article.content).replace("\n\n","</p><p>")}</p>" }, article.url)
        val highlights = JSONArray(article.highlights.map { it.text }).toString().replace("<", "\\u003c")
        val restore = article.readingProgress.coerceIn(0.0, 1.0).let { if (it >= 1.0) 0.0 else it }
        return """<!doctype html><html dir="$direction" data-sifr-theme="${theme.key}"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; font-src data:; style-src 'unsafe-inline'; script-src 'unsafe-inline';">
        <style>
        $fontFace
        :root { --bg:${theme.background}; --fg:${theme.foreground}; --detail:${theme.detail}; --size:${size.coerceIn(15,32)}px; --spacing:${spacing.coerceIn(1.35f,2.2f)}; --family:$family; --scheme:${if (theme.light) "light" else "dark"}; color-scheme:var(--scheme); }
        * { box-sizing:border-box; } html { background:var(--bg); }
        body { margin:0; padding:24px 24px 100px; color:var(--fg); background:radial-gradient(ellipse at top left,var(--detail),var(--bg) 1000px); font-family:var(--family); font-size:var(--size); line-height:var(--spacing); overflow-wrap:anywhere; }
        main {max-width:760px;margin:auto;} h1 {font-size:1.65em;line-height:1.3;margin:12px 0 10px;letter-spacing:-.02em;}
        h2 {font-size:1.35em;line-height:1.4;margin-top:1.6em;} h3 {font-size:1.1em;} p{margin:0 0 1.15em;}
        .byline {opacity:.65;font-family:sans-serif;font-size:12px;margin-bottom:30px;line-height:1.7;}
        img {max-width:100%;height:auto;border-radius:4px;} figure{margin:1.2em 0;} figcaption{font-size:.8em;opacity:.7;}
        a {color:inherit;text-underline-offset:4px;} pre {overflow:auto;padding:14px;background:#8882;border-radius:6px;direction:ltr;text-align:left;} code{font-size:.88em;}
        blockquote{margin:1.3em 0;padding:14px 20px;background:#8881;border:1px solid #8884;border-radius:6px;}
        table {display:block;max-width:100%;overflow:auto;border-collapse:collapse;} td,th{border:1px solid #8885;padding:8px;}
        ::selection {background:#a88b4f88;} ::highlight(sifr-saved) {background:#d4b866;color:#292112;}
        mark[data-sifr-mark]{background:#d4b866;color:#292112;}
        </style></head><body><main><h1>${HtmlPolicy.escape(article.title)}</h1>
        <div class="byline">${HtmlPolicy.escape(article.author.takeIf { it.isNotBlank() }?.plus(" · ").orEmpty() + article.domain)} · ${article.minutes} min read</div>
        <article id="sifr-article">$content</article></main><script>
        (()=>{
          let phrases=$highlights, restoring=true, timer, hits=0;
          const root=document.querySelector('article');
          function paint(){
            root.querySelectorAll('mark[data-sifr-mark]').forEach(m=>m.replaceWith(document.createTextNode(m.textContent)));root.normalize();
            const walker=document.createTreeWalker(root,NodeFilter.SHOW_TEXT),nodes=[]; let all='';
            while(walker.nextNode()){let n=walker.currentNode;nodes.push({n,start:all.length,end:all.length+n.data.length});all+=n.data;}
            const ranges=[];for(const phrase of [...new Set(phrases)]){if(!phrase)continue;let from=0;
              while(from<all.length){const start=all.indexOf(phrase,from);if(start<0)break;const end=start+phrase.length;
                const a=nodes.find(e=>start>=e.start&&start<e.end),b=[...nodes].reverse().find(e=>end>e.start&&end<=e.end);
                if(a&&b){const r=new Range();r.setStart(a.n,start-a.start);r.setEnd(b.n,end-b.start);ranges.push(r);}from=end;
              }
            }
            hits=ranges.length;
            if(window.CSS&&CSS.highlights&&typeof Highlight!=='undefined')CSS.highlights.set('sifr-saved',new Highlight(...ranges));
            else for(const r of ranges.reverse()){try{const mark=document.createElement('mark');mark.dataset.sifrMark='1';r.surroundContents(mark);}catch(e){}}
          }
          window.sifrHighlights=next=>{phrases=next;paint();window.getSelection()?.removeAllRanges();};
          window.sifrSelection=()=>window.getSelection()?.toString()||'';
          window.sifrProbe=()=>({direction:document.documentElement.dir,highlights:hits,scrollY,theme:document.documentElement.dataset.sifrTheme,ready:!restoring});
          document.addEventListener('selectionchange',()=>{if(window.SifrBridge)SifrBridge.selection(window.sifrSelection().slice(0,20000));});
          window.addEventListener('scroll',()=>{if(restoring)return;clearTimeout(timer);timer=setTimeout(()=>{
            const max=Math.max(document.documentElement.scrollHeight-innerHeight,1);if(window.SifrBridge)SifrBridge.progress(Math.min(1,Math.max(0,scrollY/max)));
          },600);},{passive:true});
          window.addEventListener('load',async()=>{await Promise.all([...document.images].map(i=>i.decode?i.decode().catch(()=>{}):Promise.resolve()));paint();
            requestAnimationFrame(()=>requestAnimationFrame(()=>{scrollTo(0,Math.max(0,document.documentElement.scrollHeight-innerHeight)*$restore);setTimeout(()=>{restoring=false;},180);}));});
        })();</script></body></html>"""
    }
}
