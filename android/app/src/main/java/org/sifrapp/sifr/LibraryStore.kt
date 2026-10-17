package org.sifrapp.sifr

import android.content.Context
import android.util.AtomicFile
import org.json.JSONArray
import java.io.File
import java.time.Instant
import java.util.UUID

class LibraryStore(context: Context, directory: File = context.filesDir) {
    val directory: File = directory
    private val library = File(directory, "library.json")
    private val previous = File(directory, "library.previous.json")
    val assets = File(directory, "Assets").apply { mkdirs() }
    val articles = mutableListOf<Article>()
    var warning: String? = null
    var lastImportSkipped = 0
    var lastImportInvalid = 0
    private var writable = true
    private var dirty = false
    init {
        directory.mkdirs()
        if (library.exists()) {
            try { articles.addAll(decode(library.readText())) }
            catch (_: Exception) {
                try { articles.addAll(decode(previous.readText())); warning = "Recovered your previous library copy." }
                catch (_: Exception) { writable = false; warning = "The library could not be opened. Import a backup to recover it." }
            }
        }
    }
    fun find(id: String?) = articles.firstOrNull { it.id == id }
    fun add(url: String): Article {
        require(Article.validUrl(url)) { "Enter a valid HTTP or HTTPS link." }
        articles.firstOrNull { Article.normalizedUrl(it.url) == Article.normalizedUrl(url) }?.let { return it }
        return Article(url = url, title = java.net.URI(url).host).also { articles.add(0, it); save() }
    }
    fun update(id: String, change: (Article) -> Unit) {
        find(id)?.let { change(it); it.normalize(); save() }
    }
    fun progress(id: String, value: Double) {
        val article = find(id) ?: return
        if (kotlin.math.abs(article.readingProgress - value) >= .01) { article.readingProgress = value.coerceIn(0.0, 1.0); dirty = true }
    }
    fun flush() { if (dirty) { dirty = false; save() } }
    fun highlight(id: String, text: String) {
        val clean = text.trim()
        if (clean.isNotEmpty()) update(id) { it.highlights.add(Annotation(text = clean)) }
    }
    fun save() {
        check(writable) { "Restore a valid backup before changing the damaged library." }
        val atomic = AtomicFile(library)
        if (library.exists() && warning == null) library.copyTo(previous, overwrite = true)
        val stream = atomic.startWrite()
        try { stream.write(exportJson().toByteArray(Charsets.UTF_8)); atomic.finishWrite(stream); warning = null; dirty = false }
        catch (error: Exception) { atomic.failWrite(stream); throw error }
    }
    fun exportJson() = JSONArray(articles.map { it.json() }).toString()
    fun importJson(raw: String): Int {
        val array = JSONArray(raw)
        val incoming = decode(array, skipInvalid = true) // Validate the whole import before changing the library.
        lastImportInvalid = array.length() - incoming.size
        return importArticles(incoming)
    }
    fun importArticles(incoming: List<Article>): Int {
        val existingUrls = articles.map { Article.normalizedUrl(it.url) }.toMutableSet()
        val ids = articles.map { it.id }.toMutableSet()
        var added = 0
        incoming.forEach { article ->
            if (existingUrls.add(Article.normalizedUrl(article.url))) {
                val safe = if (ids.add(article.id)) article else article.copy(id = UUID.randomUUID().toString())
                articles.add(safe); added++
            }
        }
        lastImportSkipped = incoming.size - added
        writable = true
        warning = null
        save()
        return added
    }
    fun visible(section: String, search: String = ""): List<Article> = articles.filter { article ->
        val inSection = if (article.trashedAt != null) section == "Trash" else when {
            section == "Inbox" -> !article.isArchived && article.completedAt == null
            section == "In Progress" -> !article.isArchived && article.completedAt == null && article.readingProgress > 0
            section == "Completed" -> article.completedAt != null
            section == "Favorites" -> article.isFavorite
            section == "Archive" -> article.isArchived
            section == "Trash" -> false
            section.startsWith("Folder: ") -> article.folder == section.removePrefix("Folder: ")
            section.startsWith("Tag: ") -> section.removePrefix("Tag: ") in article.tags
            else -> true
        }
        if (search.isNotBlank()) inSection &&
            listOf(article.title, article.author, article.domain, article.content, article.folder, article.tags.joinToString(" "),
                article.notes.joinToString(" ") { it.text }, article.highlights.joinToString(" ") { it.text + " " + it.note })
                .any { it.contains(search, ignoreCase = true) }
        else inSection
    }.sortedByDescending { it.savedAt }
    fun permanentlyDelete(id: String) {
        find(id)?.localDocumentName?.let { File(assets, it).delete() }
        articles.removeAll { it.id == id }; save()
    }
    companion object {
        fun decode(raw: String, skipInvalid: Boolean = false): List<Article> = decode(JSONArray(raw), skipInvalid)
        fun decode(array: JSONArray, skipInvalid: Boolean = false): List<Article> {
            require(array.length() <= 10000) { "A library can contain at most 10,000 articles." }
            return if (skipInvalid) (0 until array.length()).mapNotNull { Article.fromOrNull(array.getJSONObject(it)) }
            else (0 until array.length()).map { Article.from(array.getJSONObject(it)) }
        }
    }
}
