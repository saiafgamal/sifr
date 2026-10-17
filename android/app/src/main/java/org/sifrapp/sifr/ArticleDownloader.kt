package org.sifrapp.sifr

import android.webkit.CookieManager
import android.util.Base64
import org.jsoup.Jsoup
import java.net.HttpURLConnection
import java.net.URL
import java.io.InputStream
import java.io.ByteArrayOutputStream

class NeedsBrowser : Exception("This site needs a browser check. Complete it, then tap Save article.")
data class DownloadedPage(val html: String = "", val finalUrl: String, val pdf: ByteArray? = null)

object ArticleDownloader {
    fun readLimited(input: InputStream, maximum: Int): ByteArray {
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        while (true) {
            val length = input.read(buffer)
            if (length < 0) break
            require(output.size() + length <= maximum) { "This file is too large to save." }
            output.write(buffer, 0, length)
        }
        return output.toByteArray()
    }
    fun get(url: String, userAgent: String): DownloadedPage {
        require(Article.validUrl(url))
        var current = url
        repeat(8) {
            val connection = URL(current).openConnection() as HttpURLConnection
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 15000; connection.readTimeout = 20000
            connection.setRequestProperty("User-Agent", userAgent)
            connection.setRequestProperty("Accept", "text/html,application/xhtml+xml,application/pdf")
            CookieManager.getInstance().getCookie(current)?.let { connection.setRequestProperty("Cookie", it) }
            try {
                val code = connection.responseCode
                if (code in setOf(401,403) || connection.getHeaderField("cf-mitigated") == "challenge") throw NeedsBrowser()
                if (code in 300..399) {
                    val location = connection.getHeaderField("Location") ?: error("The site returned an invalid redirect.")
                    current = URL(URL(current), location).toString()
                    require(Article.validUrl(current)) { "The site redirected to an unsupported address." }
                    return@repeat
                }
                require(code in 200..299) { "The website returned HTTP $code. Try opening it in the browser." }
                val data = connection.inputStream.use { readLimited(it, 30_000_000) }
                if (connection.contentType?.contains("application/pdf") == true || data.take(4).toByteArray().toString(Charsets.US_ASCII) == "%PDF")
                    return DownloadedPage(finalUrl = current, pdf = data)
                val charset = Regex("charset=([^;\\s]+)", RegexOption.IGNORE_CASE).find(connection.contentType.orEmpty())?.groupValues?.get(1)
                val html = if (charset == null) Jsoup.parse(java.io.ByteArrayInputStream(data), null, current).outerHtml()
                    else data.toString(runCatching { java.nio.charset.Charset.forName(charset.trim('"')) }.getOrDefault(Charsets.UTF_8))
                if (HtmlPolicy.challenge(html)) throw NeedsBrowser()
                return DownloadedPage(html, current)
            } finally { connection.disconnect() }
        }
        error("The site redirected too many times.")
    }
    fun cacheImages(html: String, baseUrl: String, userAgent: String): String {
        val doc = Jsoup.parseBodyFragment(html, baseUrl)
        var total = 0
        for ((index, image) in doc.select("img").withIndex()) {
            val src = image.attr("src")
            if (src.startsWith("data:")) continue
            if (index >= 12 || total >= 10_000_000 || !Article.validUrl(src)) { image.remove(); continue }
            runCatching {
                val connection = URL(src).openConnection() as HttpURLConnection
                connection.connectTimeout = 5000; connection.readTimeout = 7000
                connection.setRequestProperty("User-Agent", userAgent)
                try {
                    require(connection.responseCode in 200..299)
                    val mime = connection.contentType?.substringBefore(';')?.trim()?.lowercase()?.let { if (it == "image/jpg") "image/jpeg" else it }
                    require(mime != null && mime.startsWith("image/"))
                    val data = connection.inputStream.use { readLimited(it, 2_500_000) }
                    total += data.size
                    require(total <= 12_000_000)
                    image.attr("src", "data:$mime;base64," + Base64.encodeToString(data, Base64.NO_WRAP))
                } finally { connection.disconnect() }
            }.onFailure { image.remove() }
        }
        return doc.body().html()
    }
}
