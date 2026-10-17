package org.sifrapp.sifr

import org.jsoup.Jsoup
import org.jsoup.nodes.Document
import org.jsoup.safety.Safelist

object HtmlPolicy {
    fun challenge(html: String): Boolean {
        val lower = html.lowercase()
        val title = Jsoup.parse(html).title().lowercase()
        return lower.contains("window._cf_chl_opt") || lower.contains("id=\"challenge-form\"") ||
            lower.contains("id='challenge-form'") || listOf("just a moment", "verify you are human", "access denied", "attention required! | cloudflare")
            .any { title.contains(it) }
    }

    fun sanitize(html: String, baseUrl: String): String {
        val document = Jsoup.parseBodyFragment(html, baseUrl)
        document.select("script,style,iframe,object,embed,form,input,button,svg,video,audio,canvas,noscript,nav,footer").remove()
        for (element in document.select("[href]")) {
            val url = element.absUrl("href")
            if (Article.validUrl(url)) element.attr("href", url) else element.removeAttr("href")
        }
        for (image in document.select("img")) {
            val src = image.attr("src")
            val url = image.absUrl("src")
            when {
                Regex("^data:image/[a-z0-9.+-]+;base64,[A-Za-z0-9+/=\\r\\n]+$").matches(src) -> Unit
                Article.validUrl(url) -> image.attr("src", url)
                else -> image.remove()
            }
        }
        val allowed = Safelist.none().addTags("p","br","h1","h2","h3","h4","h5","h6","div","section","article","span",
            "strong","b","em","i","u","s","del","blockquote","pre","code","ul","ol","li","table","thead","tbody","tr","td","th","hr","figure","figcaption","a","img","sup","sub")
            .addAttributes("a","href","title").addProtocols("a","href","http","https")
            .addAttributes("img","src","alt","title").addProtocols("img","src","http","https","data")
            .addAttributes("td","colspan","rowspan").addAttributes("th","colspan","rowspan").addAttributes(":all","id","dir")
        return Jsoup.clean(document.body().html(), baseUrl, allowed, Document.OutputSettings().prettyPrint(false))
    }
    fun text(html: String) = Jsoup.parse(html).text()
    fun escape(value: String) = value.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;").replace("\"","&quot;").replace("'","&#39;")
}
