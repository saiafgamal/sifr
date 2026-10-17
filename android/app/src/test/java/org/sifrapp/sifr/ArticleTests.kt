package org.sifrapp.sifr

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class ArticleTests {
    @Test fun detectsRtlAndRespectsOverride() {
        val arabic=Article(url="https://example.com/ar",title="مقالة عربية",content="هذه مساحة هادئة للقراءة والكتابة")
        assertTrue(arabic.isRtl)
        arabic.direction="leftToRight";assertFalse(arabic.isRtl)
        assertFalse(Article(url="https://example.com/en",title="An English article").isRtl)
    }
    @Test fun rejectsUnsafeUrls() {
        listOf("javascript:alert(1)","file:///private/library.json","https://user:password@example.com/","not a url").forEach{assertFalse(it,Article.validUrl(it))}
        assertTrue(Article.validUrl("https://example.com/article?q=1"))
    }
    @Test fun jsonPreservesAnnotationsAndNormalizesMetadata() {
        val a=Article(url="https://example.com/one",title="One",tags=mutableListOf(" reading ","reading",""),readingProgress=1.5)
        a.highlights.add(Annotation(text="saved phrase",note="my comment"));a.notes.add(Annotation(text="my note"));a.normalize()
        val b=Article.from(JSONObject(a.json().toString()))
        assertEquals(a.id,b.id);assertEquals(listOf("reading"),b.tags);assertEquals(1.0,b.readingProgress,0.0)
        assertEquals("saved phrase",b.highlights[0].text);assertEquals("my comment",b.highlights[0].note);assertEquals("my note",b.notes[0].text)
    }
    @Test fun importedIdsCannotBecomeFilePaths() {
        val a=Article.from(JSONObject().put("url","https://example.com/a").put("title","A").put("id","../../secret").put("localDocumentName","../secret.pdf"))
        assertNotNull(java.util.UUID.fromString(a.id));assertNull(a.localDocumentName)
    }
    @Test fun preservesAllExistingThemes() {
        assertEquals(35,ReaderTheme.all.size)
        assertEquals(35,ReaderTheme.all.map{it.key}.distinct().size)
        assertEquals(3,ReaderTheme.all.count{it.light})
        assertEquals("midnight",ReaderTheme.named("missing").key)
    }
    @Test fun csvHandlesQuotedCommasNewlinesAndArabic() {
        val csv="URL,Title,Selection,Folder,Timestamp,Tags\r\nhttps://example.com/one,\"Title, with comma\",\"First line\nSecond line\",Unread,1700000000,[]\r\nhttps://example.com/ar,مقالة عربية,,Essays,1700000001,[]"
        val records=CsvImporter.articles(csv)
        assertEquals(2,records.size);assertEquals("Title, with comma",records[0].title)
        assertEquals("First line\nSecond line",records[0].highlights[0].text);assertTrue(records[1].isRtl)
    }
    @Test fun sanitizerRemovesScriptsFormsAndUnsafeLinks() {
        val dirty="<p onclick='steal()'>Keep <strong>this</strong></p><script>alert(1)</script><iframe src='https://evil.test'></iframe><a href='javascript:alert(1)'>Bad</a><img src='data:image/svg+xml,evil'><a href='/next'>Next</a>"
        val result=HtmlPolicy.sanitize(dirty,"https://example.com/article")
        assertTrue(result.contains("<strong>this</strong>"));assertTrue(result.contains("https://example.com/next"))
        listOf("onclick","<script","<iframe","javascript:","svg+xml").forEach{assertFalse(it,result.contains(it))}
    }
    @Test fun challengesAreDetectedWithoutRejectingRealArticles() {
        assertTrue(HtmlPolicy.challenge("<title>Just a moment...</title>"))
        assertTrue(HtmlPolicy.challenge("<script>window._cf_chl_opt = {}</script>"))
        assertFalse(HtmlPolicy.challenge("<title>Article about Cloudflare</title><article>Useful text</article>"))
    }
}
