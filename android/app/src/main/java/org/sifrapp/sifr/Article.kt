package org.sifrapp.sifr

import org.json.JSONArray
import org.json.JSONObject
import java.net.URI
import java.time.Instant
import java.util.UUID

data class Annotation(
    val id: String = UUID.randomUUID().toString(),
    var text: String,
    var note: String = "",
    val createdAt: String = Instant.now().toString()
) {
    fun json() = JSONObject().put("id", id).put("text", text).put("note", note).put("createdAt", createdAt)
    companion object {
        fun from(json: JSONObject) = Annotation(json.optString("id", UUID.randomUUID().toString()),
            json.optString("text"), json.optString("note"), json.optString("createdAt", Instant.now().toString()))
    }
}

data class Article(
    val id: String = UUID.randomUUID().toString(),
    var url: String,
    var title: String,
    var author: String = "",
    var content: String = "",
    var readerHTML: String = "",
    var savedAt: String = Instant.now().toString(),
    var folder: String = "Unread",
    var tags: MutableList<String> = mutableListOf(),
    var isFavorite: Boolean = false,
    var isArchived: Boolean = false,
    var trashedAt: String? = null,
    var completedAt: String? = null,
    var readingProgress: Double = 0.0,
    var direction: String = "automatic",
    var localDocumentName: String? = null,
    var notes: MutableList<Annotation> = mutableListOf(),
    var highlights: MutableList<Annotation> = mutableListOf()
) {
    val domain: String get() = runCatching { URI(url).host.orEmpty().removePrefix("www.") }.getOrDefault("")
    val minutes: Int get() = maxOf(1, (content.trim().split(Regex("\\s+")).size + 219) / 220)
    val isRtl: Boolean get() {
        if (direction != "automatic") return direction == "rightToLeft"
        val letters = (title + " " + content.take(800)).filter { it.isLetter() }
        val rtl = letters.count { it.code in 0x0590..0x08ff || it.code in 0xfb1d..0xfdff || it.code in 0xfe70..0xfeff }
        return letters.isNotEmpty() && rtl.toDouble() / letters.length > .25
    }
    fun normalize() {
        tags = tags.map { it.trim() }.filter { it.isNotEmpty() }.distinct().sorted().toMutableList()
        readingProgress = readingProgress.coerceIn(0.0, 1.0)
        if (folder.isBlank()) folder = "Unread"
    }
    fun json(): JSONObject = JSONObject().put("id", id).put("url", url).put("title", title)
        .put("author", author).put("content", content).put("readerHTML", readerHTML)
        .put("sourceHTML", "").put("excerpt", content.take(280)).put("savedAt", savedAt)
        .put("folder", folder).put("tags", JSONArray(tags)).put("isFavorite", isFavorite)
        .put("isArchived", isArchived).put("trashedAt", trashedAt).put("completedAt", completedAt)
        .put("readingProgress", readingProgress).put("direction", direction)
        .put("localDocumentName", localDocumentName)
        .put("notes", JSONArray(notes.map { it.json() })).put("highlights", JSONArray(highlights.map { it.json() }))

    companion object {
        fun validUrl(value: String): Boolean = runCatching {
            val uri = URI(value.trim())
            uri.scheme?.lowercase() in setOf("https", "http") && !uri.host.isNullOrBlank() && uri.userInfo == null
        }.getOrDefault(false)
        fun normalizedUrl(value: String): String = value.substringBefore('#').trimEnd('/')
        fun fromOrNull(json: JSONObject): Article? = if (validUrl(json.optString("url"))) from(json) else null
        fun from(json: JSONObject): Article {
            require(validUrl(json.getString("url"))) { "Only HTTP and HTTPS article links can be imported." }
            fun annotations(key: String): MutableList<Annotation> = json.optJSONArray(key)?.let { array ->
                (0 until array.length()).map { Annotation.from(array.getJSONObject(it)) }.toMutableList()
            } ?: mutableListOf()
            fun nullable(key: String) = if (json.isNull(key)) null else json.optString(key).takeIf { it.isNotEmpty() }
            return Article(
                id = runCatching { UUID.fromString(json.optString("id")).toString() }.getOrElse { UUID.randomUUID().toString() }, url = json.getString("url"),
                title = json.optString("title", "Untitled article"), author = json.optString("author"),
                content = json.optString("content"), readerHTML = json.optString("readerHTML").takeUnless { it == "null" }.orEmpty(),
                savedAt = json.optString("savedAt", Instant.now().toString()), folder = json.optString("folder", "Unread"),
                tags = json.optJSONArray("tags")?.let { a -> (0 until a.length()).map { a.getString(it) }.toMutableList() } ?: mutableListOf(),
                isFavorite = json.optBoolean("isFavorite"), isArchived = json.optBoolean("isArchived"),
                trashedAt = nullable("trashedAt"), completedAt = nullable("completedAt"),
                readingProgress = json.optDouble("readingProgress", 0.0), direction = json.optString("direction", "automatic"),
                localDocumentName = nullable("localDocumentName")?.takeIf { Regex("[A-Za-z0-9._-]+\\.pdf").matches(it) },
                notes = annotations("notes"), highlights = annotations("highlights")
            ).also { it.normalize() }
        }
    }
}
