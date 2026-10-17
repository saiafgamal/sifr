package org.sifrapp.sifr

import org.json.JSONArray
import java.time.Instant

object CsvImporter {
    fun parse(text: String): List<List<String>> {
        val rows = mutableListOf<List<String>>()
        val row = mutableListOf<String>()
        val field = StringBuilder()
        var quoted = false
        var i = 0
        while (i < text.length) {
            val c = text[i]
            when {
                c == '"' && quoted && i + 1 < text.length && text[i+1] == '"' -> { field.append('"'); i++ }
                c == '"' -> quoted = !quoted
                c == ',' && !quoted -> { row.add(field.toString()); field.clear() }
                (c == '\n' || c == '\r') && !quoted -> {
                    if (c == '\r' && i + 1 < text.length && text[i+1] == '\n') i++
                    row.add(field.toString()); field.clear()
                    if (row.any { it.isNotBlank() }) rows.add(row.toList())
                    row.clear()
                }
                else -> field.append(c)
            }
            i++
        }
        require(!quoted) { "The CSV has an unclosed quoted field." }
        row.add(field.toString())
        if (row.any { it.isNotBlank() }) rows.add(row.toList())
        return rows
    }
    fun articles(text: String): List<Article> {
        val rows = parse(text.removePrefix("\uFEFF"))
        require(rows.isNotEmpty()) { "The CSV is empty." }
        val header = rows.first().map { it.lowercase().trim() }
        require("url" in header) { "The CSV needs a URL column." }
        return rows.drop(1).mapNotNull { row ->
            fun field(key: String) = header.indexOf(key).takeIf { it >= 0 }?.let { row.getOrNull(it) }.orEmpty()
            val url = field("url").trim()
            if (!Article.validUrl(url)) return@mapNotNull null
            val folder = field("folder").ifBlank { "Unread" }
            val selection = field("selection")
            val tags = runCatching { val a=JSONArray(field("tags")); (0 until a.length()).map { a.getString(it) } }
                .getOrElse { field("tags").split(',').filter { it.isNotBlank() } }
            Article(url=url, title=field("title").ifBlank { url }, content=selection,
                savedAt=field("timestamp").toLongOrNull()?.let { Instant.ofEpochSecond(it).toString() } ?: Instant.now().toString(),
                folder=folder, tags=tags.toMutableList(), isArchived=folder.equals("archive",true),
                isFavorite=folder.lowercase() in setOf("liked","starred"),
                highlights=if(selection.isBlank()) mutableListOf() else mutableListOf(Annotation(text=selection)))
        }
    }
}
