package org.sifrapp.sifr

import android.content.Intent
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiScrollable
import androidx.test.uiautomator.UiSelector
import androidx.test.uiautomator.Until
import org.json.JSONObject
import org.json.JSONTokener
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.net.ServerSocket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference

@RunWith(AndroidJUnit4::class)
class SifrEmulatorTests {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private val context get() = instrumentation.targetContext
    private val device get() = UiDevice.getInstance(instrumentation)
    private fun eval(scenario:ActivityScenario<MainActivity>,script:String):String {
        val result=AtomicReference<String>()
        val done=CountDownLatch(1)
        scenario.onActivity { activity ->
            val web=activity.reader
            if(web==null){result.set("null");done.countDown()}else web.evaluateJavascript(script){result.set(it);done.countDown()}
        }
        assertTrue("JavaScript callback timed out",done.await(8,TimeUnit.SECONDS))
        return result.get()
    }
    private fun probe(scenario:ActivityScenario<MainActivity>):JSONObject? = runCatching {
        JSONObject(JSONTokener(eval(scenario,"window.sifrProbe ? JSON.stringify(window.sifrProbe()) : null")).nextValue() as String)
    }.getOrNull()
    private fun waitReader(scenario:ActivityScenario<MainActivity>) {
        val until=System.currentTimeMillis()+20000
        while(System.currentTimeMillis()<until){
            if(probe(scenario)?.optBoolean("ready")==true) {
                val drawn=CountDownLatch(1)
                scenario.onActivity { activity -> activity.reader?.postVisualStateCallback(1,object:android.webkit.WebView.VisualStateCallback(){override fun onComplete(id:Long){drawn.countDown()}}) }
                assertTrue("Reader visual state timed out",drawn.await(5,TimeUnit.SECONDS))
                return
            }
            Thread.sleep(100)
        }
        fail("Reader did not become ready")
    }
    private fun screenshot(name:String) {
        device.waitForIdle(1000)
        val directory=context.getExternalFilesDir("qa")!!
        directory.mkdirs()
        assertTrue(device.takeScreenshot(File(directory,"$name.png")))
    }
    private fun clickText(text:String) {
        val pattern=java.util.regex.Pattern.compile(java.util.regex.Pattern.quote(text),java.util.regex.Pattern.CASE_INSENSITIVE)
        val element=device.wait(Until.findObject(By.text(pattern)),8000)
        if(element==null)screenshot("failure-${text.replace(' ','-')}")
        assertNotNull("Missing text: $text",element);element.click();device.waitForIdle(1000)
    }
    private fun clickDescription(description:String) {
        val element=device.wait(Until.findObject(By.desc(description)),8000)
        assertNotNull("Missing control: $description",element);element.click();device.waitForIdle(1000)
    }

    @Test fun articleReaderHighlightThemeAndRestart() {
        context.getSharedPreferences("reader",0).edit().clear().commit()
        var scenario=ActivityScenario.launch(MainActivity::class.java)
        try {
        var id=""
        scenario.onActivity { activity ->
            activity.loadDemo()
            id=activity.store.articles.first{it.url.endsWith("/reading")}.id
            activity.store.update(id){it.highlights.clear();it.notes.clear();it.readingProgress=0.0}
            activity.openArticle(id)
        }
        waitReader(scenario)
        assertEquals("ltr",probe(scenario)!!.getString("direction"))
        screenshot("01-english-midnight")
        eval(scenario,"window.savedDocument=document.querySelector('article');window.scrollTo(0,180);true")
        val phrase="Good reading deserves room to breathe."
        val selection="""(()=>{const w=document.createTreeWalker(document.querySelector('article'),NodeFilter.SHOW_TEXT);while(w.nextNode()){let p=w.currentNode.data.indexOf(${JSONObject.quote(phrase)});if(p>=0){let r=new Range();r.setStart(w.currentNode,p);r.setEnd(w.currentNode,p+${phrase.length});window.getSelection().removeAllRanges();window.getSelection().addRange(r);return true;}}return false;})()"""
        assertEquals("true",eval(scenario,selection))
        val before=probe(scenario)!!.getDouble("scrollY")
        clickText("Save highlight")
        val until=System.currentTimeMillis()+5000
        while(System.currentTimeMillis()<until && probe(scenario)?.optInt("highlights")==0)Thread.sleep(100)
        assertEquals(1,probe(scenario)!!.getInt("highlights"))
        assertEquals("true",eval(scenario,"window.savedDocument===document.querySelector('article')"))
        assertEquals(before,probe(scenario)!!.getDouble("scrollY"),3.0)
        assertEquals(phrase,LibraryStore(context).find(id)!!.highlights.single().text)
        screenshot("02-highlight-in-place")
        clickDescription("Reading appearance")
        assertTrue(UiScrollable(UiSelector().className("android.widget.ScrollView")).scrollIntoView(UiSelector().description("Theme Paper")))
        clickDescription("Theme Paper")
        clickText("Done")
        waitReader(scenario)
        assertEquals("paper",probe(scenario)!!.getString("theme"))
        screenshot("03-paper-theme")
        scenario.close()
        scenario=ActivityScenario.launch(MainActivity::class.java)
        waitReader(scenario)
        assertEquals("paper",probe(scenario)!!.getString("theme"))
        assertEquals(1,probe(scenario)!!.getInt("highlights"))
        scenario.onActivity { activity ->
            val arabic=activity.store.articles.first{it.url.endsWith("/arabic")}
            context.getSharedPreferences("reader",0).edit().putString("theme","midnight").commit()
            activity.openArticle(arabic.id)
        }
        waitReader(scenario)
        assertEquals("rtl",probe(scenario)!!.getString("direction"))
        screenshot("04-arabic-rtl")
        scenario.onActivity{it.showLibrary()}
        clickDescription("Open navigation")
        assertTrue(device.hasObject(By.text("Folders".uppercase())))
        screenshot("05-library-drawer")
        device.pressBack()
        } finally { scenario.close() }
    }

    @Test fun browserChallengeCaptureSavesRealContent() {
        FixtureServer(challengeFirst=true).use { server ->
            ActivityScenario.launch(MainActivity::class.java).use { scenario ->
                scenario.onActivity{it.saveUrl(server.url)}
                assertTrue(device.wait(Until.hasObject(By.text("Browser download")),20000))
                // This is a deterministic local fixture, not a live CAPTCHA.
                assertTrue(device.wait(Until.hasObject(By.textContains("Browser verified article")),15000))
                screenshot("06-browser-capture")
                clickText("Save article")
                waitReader(scenario)
                val article=LibraryStore(context).articles.first{it.url==server.url}
                assertEquals("Browser verified article",article.title)
                assertTrue(article.content.contains("verified article content"))
                assertFalse(article.content.contains("Just a moment"))
                assertFalse(article.readerHTML.contains("<script"))
            }
        }
    }

    @Test fun androidShareDownloadsOfflineArticle() {
        FixtureServer(challengeFirst=false).use { server ->
            val intent=Intent(context,MainActivity::class.java).apply{action=Intent.ACTION_SEND;type="text/plain";putExtra(Intent.EXTRA_TEXT,server.url);addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)}
            ActivityScenario.launch<MainActivity>(intent).use { scenario ->
                clickText("Save")
                waitReader(scenario)
                assertTrue(LibraryStore(context).articles.any{it.url==server.url && it.readerHTML.isNotBlank()})
                screenshot("07-shared-article")
            }
        }
    }

    @Test fun fontImportAndNoteEditing() {
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            var id=""
            scenario.onActivity { activity -> activity.loadDemo();id=activity.store.articles.first{it.url.endsWith("/reading")}.id;activity.openArticle(id) }
            waitReader(scenario)
            clickDescription("Notes and highlights")
            val field=device.wait(Until.findObject(By.clazz("android.widget.EditText")),5000)
            assertNotNull(field);field.text="A note from emulator verification"
            clickText("Add note")
            assertTrue(LibraryStore(context).find(id)!!.notes.any{it.text=="A note from emulator verification"})
            screenshot("09-notes-and-highlights")
            clickText("Done")
            val font=File("/system/fonts").listFiles()!!.firstOrNull { it.name=="NotoSerif-Regular.ttf" }
                ?: File("/system/fonts").listFiles()!!.first{it.extension=="ttf"}
            scenario.onActivity { it.importFont(font.readBytes(),"Test Serif") }
            waitReader(scenario)
            val until=System.currentTimeMillis()+8000
            while(System.currentTimeMillis()<until && eval(scenario,"document.fonts.check('20px SifrImported')")!="true")Thread.sleep(100)
            assertEquals("true",eval(scenario,"document.fonts.check('20px SifrImported')"))
            assertTrue(eval(scenario,"getComputedStyle(document.body).fontFamily").contains("SifrImported"))
            screenshot("10-imported-font")
            assertEquals("custom",context.getSharedPreferences("reader",0).getString("font",null))
        }
    }

    @Test fun localPdfRendersAndTurnsPages() {
        val id=java.util.UUID.randomUUID().toString()
        val store=LibraryStore(context)
        val pdf=PdfDocument()
        try {
            repeat(2) { index -> val page=pdf.startPage(PdfDocument.PageInfo.Builder(600,800,index+1).create());page.canvas.drawText("Sifr PDF page ${index+1}",40f,100f,Paint().apply{textSize=28f});pdf.finishPage(page) }
            File(store.assets,"$id.pdf").outputStream().use{pdf.writeTo(it)}
        } finally { pdf.close() }
        store.articles.add(Article(id=id,url="https://example.com/test/$id.pdf",title="PDF reading test",localDocumentName="$id.pdf"));store.save()
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.onActivity{it.openArticle(id)}
            assertTrue(device.wait(Until.hasObject(By.text("1 / 2")),10000))
            clickText("Next")
            assertTrue(device.wait(Until.hasObject(By.text("2 / 2")),5000))
            screenshot("08-pdf-reader")
        }
    }

    @Test fun backupAndRecoveryPreserveAnnotations() {
        val directory=File(context.cacheDir,"library-test-${System.nanoTime()}").apply{mkdirs()}
        try {
            val store=LibraryStore(context,directory)
            val article=store.add("https://example.com/backup")
            store.highlight(article.id,"Keep this passage")
            store.update(article.id){it.notes.add(Annotation(text="Keep this note"));it.tags.add("Research")}
            val bytes=java.io.ByteArrayOutputStream().also{BackupIO.export(store,it)}.toByteArray()
            val restored=LibraryStore(context,File(directory,"restored"))
            assertEquals(1,BackupIO.import(restored,bytes))
            assertEquals("Keep this passage",restored.articles.single().highlights.single().text)
            assertEquals("Keep this note",restored.articles.single().notes.single().text)
            store.update(article.id){it.title="New title"}
            File(directory,"library.json").writeText("broken json")
            val recovered=LibraryStore(context,directory)
            assertNotNull(recovered.warning)
            assertEquals("Keep this note",recovered.articles.single().notes.single().text)
        } finally { directory.deleteRecursively() }
    }

    private class FixtureServer(private val challengeFirst:Boolean):AutoCloseable {
        private val socket=ServerSocket(0,10,java.net.InetAddress.getByName("127.0.0.1"))
        private val count=AtomicInteger()
        val url="http://127.0.0.1:${socket.localPort}/article"
        private val thread=Thread {
            while(!socket.isClosed)runCatching {
                socket.accept().use { client ->
                    client.soTimeout=5000
                    val input=client.getInputStream().bufferedReader()
                    while(true){val line=input.readLine()?:break;if(line.isEmpty())break}
                    val challenge=challengeFirst && count.getAndIncrement()==0
                    val body=if(challenge)"<html><title>Just a moment...</title><script>window._cf_chl_opt={};</script></html>"else "<html><head><title>Browser verified article</title></head><body><article><h1>Browser verified article</h1>"+(1..12).joinToString(""){"<p>This is verified article content for Sifr. A useful offline reader keeps the original text, gives ideas room to breathe, and preserves annotations with the article.</p>"}+"</article></body></html>"
                    val data=body.toByteArray()
                    val header="HTTP/1.1 ${if(challenge)"403 Forbidden"else"200 OK"}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: ${data.size}\r\nConnection: close\r\n"+(if(challenge)"cf-mitigated: challenge\r\n"else"")+"\r\n"
                    client.getOutputStream().apply{write(header.toByteArray());write(data);flush()}
                }
            }
        }.apply{isDaemon=true;start()}
        override fun close(){socket.close();thread.join(1000)}
    }
}
