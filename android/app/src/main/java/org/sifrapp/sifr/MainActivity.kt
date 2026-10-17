package org.sifrapp.sifr

import android.app.Activity
import android.app.AlertDialog
import android.app.Dialog
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.speech.tts.TextToSpeech
import android.text.Editable
import android.text.TextWatcher
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowManager
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.*
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import org.jsoup.Jsoup
import java.io.File
import java.time.Instant
import java.util.Locale
import java.util.concurrent.Executors

class MainActivity : Activity() {
    internal lateinit var store: LibraryStore
    internal var reader: WebView? = null
    private var findQuery=""
    internal var selectedArticleId: String? = null
    private lateinit var root: LinearLayout
    private lateinit var body: FrameLayout
    private val prefs by lazy { getSharedPreferences("reader", MODE_PRIVATE) }
    private val tasks = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var screen = "library"
    private var section = "Inbox"
    private var search = ""
    private var quote = ""
    private var saveHighlightButton: Button? = null
    private var busy = false
    private var downloadingId: String? = null
    @Volatile private var fontData: String? = null
    private var libraryScroll: ScrollView? = null
    private var libraryScrollY = 0
    private var refreshList: Runnable? = null
    private val saveLater = Runnable { safely { store.flush() } }
    private var extractionView: WebView? = null
    private var browser: WebView? = null
    private var pdfRenderer: PdfRenderer? = null
    private var pdfDescriptor: ParcelFileDescriptor? = null
    private var pdfBitmap: Bitmap? = null
    private var tts: TextToSpeech? = null
    private var speakingId: String? = null
    private val background = Color.rgb(17,17,17)
    private val panel = Color.rgb(27,27,28)
    private val foreground = Color.rgb(236,232,222)
    private val secondary = Color.rgb(156,156,156)
    private val accent = Color.rgb(167,82,41)
    private val theme get() = ReaderTheme.named(prefs.getString("theme", "midnight"))
    private val userAgent get() = android.webkit.WebSettings.getDefaultUserAgent(this)
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        WebView.setWebContentsDebuggingEnabled(BuildConfig.DEBUG)
        window.statusBarColor = background
        window.navigationBarColor = background
        if (android.os.Build.VERSION.SDK_INT >= 30) window.setDecorFitsSystemWindows(false)
        root = column().apply {
            setBackgroundColor(this@MainActivity.background)
            setOnApplyWindowInsetsListener { view, insets ->
                if (android.os.Build.VERSION.SDK_INT >= 30) {
                    val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime())
                    view.setPadding(bars.left,bars.top,bars.right,bars.bottom)
                } else view.setPadding(insets.systemWindowInsetLeft,insets.systemWindowInsetTop,insets.systemWindowInsetRight,insets.systemWindowInsetBottom)
                insets
            }
        }
        setContentView(root)
        store = LibraryStore(this)
        val restored = state?.getString("article") ?: prefs.getString("lastArticle",null)
        state?.getString("section")?.let { section = it }; state?.getString("search")?.let { search = it }
        showLibrary()
        store.warning?.let { alert("Library recovery", it) }
        if (restored != null && store.find(restored)?.trashedAt == null) store.find(restored)?.let { openArticle(it.id) }
        if (state == null) handleIntent(intent)
    }
    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); setIntent(intent); handleIntent(intent) }
    override fun onSaveInstanceState(outState: Bundle) { outState.putString("article",selectedArticleId); outState.putString("section",section); outState.putString("search",search); super.onSaveInstanceState(outState) }
    override fun onPause() { main.removeCallbacks(saveLater); runCatching { store.flush() }; super.onPause() }
    override fun onConfigurationChanged(newConfig: Configuration) { super.onConfigurationChanged(newConfig); if(screen == "library") showLibrary() }
    override fun onDestroy() {
        main.removeCallbacks(saveLater); destroyReader(); extractionView?.destroy(); tasks.shutdownNow(); tts?.shutdown(); super.onDestroy()
    }
    @Deprecated("Compatibility with Android 8+")
    override fun onBackPressed() {
        when (screen) {
            "browser" -> if (browser?.canGoBack() == true) browser?.goBack() else selectedArticleId?.let { openArticle(it) } ?: showLibrary()
            "reader" -> showLibrary()
            else -> super.onBackPressed()
        }
    }
    private fun handleIntent(intent: Intent?) {
        if (intent?.action == Intent.ACTION_SEND) {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT).orEmpty()
            val url = Regex("https?://[^\\s<>]+", RegexOption.IGNORE_CASE).find(text)?.value?.trimEnd('.',',',')',']')
            if (url != null) promptSave(url) else toast("Share an HTTP or HTTPS article link to Sifr.")
            intent.action = null
        }
    }

    private fun column() = LinearLayout(this).apply { orientation=LinearLayout.VERTICAL }
    private fun row() = LinearLayout(this).apply { orientation=LinearLayout.HORIZONTAL; gravity=Gravity.CENTER_VERTICAL }
    private fun rounded(color: Int, radius: Int = 10) = GradientDrawable().apply { setColor(color); cornerRadius=dp(radius).toFloat() }
    private fun label(value: String, size: Float = 16f, color: Int = foreground, bold: Boolean = false) = TextView(this).apply {
        text=value; textSize=size; setTextColor(color); if(bold) typeface=Typeface.create("sans-serif-medium",Typeface.NORMAL)
        textDirection=View.TEXT_DIRECTION_FIRST_STRONG; setLineSpacing(dp(2).toFloat(),1f)
    }
    private fun button(value: String, description: String = value, fill: Int? = null, clicked: () -> Unit) = Button(this).apply {
        text=value; textSize=13f; isAllCaps=false; contentDescription=description; setTextColor(this@MainActivity.foreground)
        minHeight=dp(48); minimumHeight=dp(48); minWidth=dp(44); minimumWidth=dp(44)
        setPadding(dp(12),0,dp(12),0)
        background=rounded(fill ?: Color.TRANSPARENT,8)
        setOnClickListener { clicked() }
    }
    private fun input(hint: String, value: String = "", multiline: Boolean = false) = EditText(this).apply {
        this.hint=hint; setText(value); setTextColor(this@MainActivity.foreground); setHintTextColor(secondary); textSize=16f
        setPadding(dp(14),dp(12),dp(14),dp(12)); background=rounded(panel)
        isSingleLine=!multiline
        if(multiline) { minLines=3; maxLines=8; gravity=Gravity.TOP or Gravity.START }
        textDirection=View.TEXT_DIRECTION_FIRST_STRONG
    }
    private fun LinearLayout.add(view: View, width: Int = ViewGroup.LayoutParams.MATCH_PARENT, height: Int = ViewGroup.LayoutParams.WRAP_CONTENT, weight: Float = 0f) {
        addView(view, LinearLayout.LayoutParams(width,height,weight))
    }
    private fun contentFrame(title: String, back: Boolean = false): LinearLayout {
        root.removeAllViews()
        val bar=row().apply { setPadding(dp(8),dp(6),dp(8),dp(6)) }
        bar.add(button(if(back) "‹" else "☰", if(back) "Back to library" else "Open navigation") { if(back) showLibrary() else showDrawer() }.apply{textSize=if(back)28f else 20f},dp(48),dp(48))
        bar.add(label(title,19f,bold=true).apply { maxLines=1; gravity=Gravity.CENTER_VERTICAL; ellipsize=android.text.TextUtils.TruncateAt.END; setPadding(dp(6),0,dp(4),0) },0,dp(48),1f)
        root.add(bar)
        body=FrameLayout(this)
        root.add(body,ViewGroup.LayoutParams.MATCH_PARENT,0,1f)
        return bar
    }
    private fun destroyReader() {
        tts?.stop(); speakingId=null
        reader?.removeJavascriptInterface("SifrBridge"); reader?.destroy(); reader=null
        browser?.stopLoading(); browser?.destroy(); browser=null
        pdfRenderer?.close(); pdfRenderer=null; pdfDescriptor?.close(); pdfDescriptor=null
        pdfBitmap?.recycle(); pdfBitmap=null; saveHighlightButton=null; quote=""
    }

    internal fun showLibrary() {
        main.removeCallbacks(saveLater); safely { store.flush() }
        if(screen=="library") libraryScrollY=libraryScroll?.scrollY?:0
        destroyReader(); screen="library"; selectedArticleId=null; prefs.edit().remove("lastArticle").apply()
        val bar=contentFrame(section.removePrefix("Folder: ").removePrefix("Tag: "))
        bar.add(button("+", "Save article",accent) { promptSave() },dp(48),dp(44))
        bar.add(button("⋮","Library options") { libraryOptions() },dp(44),dp(44))
        val container=column(); body.addView(container)
        val searchBox=input("Search your library",search).apply { contentDescription="Search your library" }
        container.add(searchBox.apply { },ViewGroup.LayoutParams.MATCH_PARENT,dp(48))
        (searchBox.layoutParams as LinearLayout.LayoutParams).setMargins(dp(16),dp(4),dp(16),dp(10))
        val list=LinearLayout(this).apply { orientation=LinearLayout.VERTICAL; setPadding(dp(16),dp(4),dp(16),dp(24)) }
        val scroll=ScrollView(this).apply { isFillViewport=true; addView(list) }; libraryScroll=scroll
        container.add(scroll,ViewGroup.LayoutParams.MATCH_PARENT,0,1f)
        fun populate() {
            list.removeAllViews()
            val articles=store.visible(section,search)
            list.add(label(if(search.isNotBlank()) "${articles.size} search results" else "${articles.size} articles · saved on this device",12f,secondary).apply { setPadding(0,dp(2),0,dp(14)) })
            if(articles.isEmpty()) {
                val empty=column().apply { setPadding(dp(16),dp(55),dp(16),dp(16)); gravity=Gravity.CENTER_HORIZONTAL }
                val sectionName=section.removePrefix("Folder: ").removePrefix("Tag: ")
                val title=when { store.articles.isEmpty() -> "A quieter place to read."; search.isNotBlank() -> "No matches for \"$search\""; else -> "Nothing in $sectionName" }
                val hint=when { store.articles.isEmpty() -> "Save an article now. Come back when you have time."; search.isNotBlank() -> "Try another word or clear the search."; else -> "Save an article or choose another part of your library." }
                empty.add(label(title,27f,bold=true).apply { gravity=Gravity.CENTER })
                empty.add(label(hint,16f,secondary).apply { gravity=Gravity.CENTER; setPadding(0,dp(12),0,dp(24)) })
                if(search.isNotBlank()) empty.add(button("Clear search") { searchBox.setText("") })
                else if(store.articles.isEmpty()) empty.add(button("Save your first article",fill=accent) { promptSave() })
                if(store.articles.isEmpty()) empty.add(button("Try the demo library") { loadDemo() })
                list.add(empty)
            }
            articles.forEach { article ->
                val card=column().apply {
                    setPadding(dp(16),dp(16),dp(16),dp(15)); background=rounded(panel)
                    contentDescription="Open article: ${article.title}"; isClickable=true; isFocusable=true
                    setOnClickListener { openArticle(article.id) }
                    setOnLongClickListener { articleOptions(article); true }
                }
                card.add(label(article.title,18f,bold=true).apply { maxLines=3; ellipsize=android.text.TextUtils.TruncateAt.END })
                val status=when { article.trashedAt!=null -> "Trash"; article.completedAt!=null -> "Read"; article.readingProgress>0 -> "${(article.readingProgress*100).toInt()}% read"; else -> "Unread" }
                card.add(label("${article.domain}  ·  ${article.minutes} min  ·  $status${if(article.isFavorite) "  ★" else ""}",11.5f,secondary).apply { setPadding(0,dp(9),0,0) })
                if(article.tags.isNotEmpty()) card.add(label(article.tags.joinToString("  ·  "),11f,Color.rgb(199,156,119)).apply { setPadding(0,dp(8),0,0) })
                list.add(card)
                (card.layoutParams as LinearLayout.LayoutParams).bottomMargin=dp(10)
            }
        }
        populate(); scroll.post { scroll.scrollTo(0,libraryScrollY) }
        refreshList?.let { main.removeCallbacks(it) }
        val refresh=Runnable { populate() }; refreshList=refresh
        searchBox.addTextChangedListener(object:TextWatcher {
            override fun beforeTextChanged(s:CharSequence?,start:Int,count:Int,after:Int) {}
            override fun onTextChanged(s:CharSequence?,start:Int,before:Int,count:Int) { search=s.toString(); main.removeCallbacks(refresh); main.postDelayed(refresh,250) }
            override fun afterTextChanged(s:Editable?) {}
        })
    }
    internal fun loadDemo() {
        safely { store.importJson(JSONArray(DemoArticles.all().map { it.json() }).toString()); section="Inbox"; libraryScrollY=0; showLibrary() }
    }
    private fun showDrawer() {
        val dialog=Dialog(this)
        val layout=column().apply { setPadding(dp(20),dp(24),dp(20),dp(16)); setBackgroundColor(this@MainActivity.background) }
        layout.add(label("Sifr",32f,bold=true))
        layout.add(label("Your reading, your pace.",13f,secondary).apply { setPadding(0,dp(4),0,dp(22)) })
        layout.add(button("+  Save article",fill=accent) { dialog.dismiss(); promptSave() })
        val scroll=ScrollView(this); val links=column(); scroll.addView(links); layout.add(scroll,ViewGroup.LayoutParams.MATCH_PARENT,0,1f)
        fun heading(name:String) { links.add(label(name.uppercase(),11f,secondary,true).apply { setPadding(dp(10),dp(24),0,dp(6)) }) }
        fun entry(key:String,title:String=key) {
            val line=row().apply { setPadding(dp(12),0,dp(12),0); minimumHeight=dp(48); background=rounded(if(section==key) Color.rgb(49,45,41) else Color.TRANSPARENT,8); contentDescription="Navigate $title"; setOnClickListener { section=key;search="";libraryScrollY=0;dialog.dismiss();showLibrary() } }
            line.add(label(title,15f),0,dp(48),1f); (line.getChildAt(0) as TextView).gravity=Gravity.CENTER_VERTICAL
            line.add(label(store.visible(key).size.toString(),13f,secondary),dp(28),ViewGroup.LayoutParams.WRAP_CONTENT)
            links.add(line)
        }
        heading("Library"); listOf("Inbox","In Progress","Completed","Favorites","All Articles").forEach { entry(it) }
        val folders=store.articles.filter { it.trashedAt==null }.map { it.folder }.filter { it !in listOf("Unread","Archive","") }.distinct().sorted()
        if(folders.isNotEmpty()) { heading("Folders"); folders.forEach { entry("Folder: $it",it) } }
        val tags=store.articles.filter { it.trashedAt==null }.flatMap { it.tags }.distinct().sorted()
        if(tags.isNotEmpty()) { heading("Tags"); tags.forEach { entry("Tag: $it",it) } }
        heading("Keep or clear"); entry("Archive"); entry("Trash")
        layout.add(button("Import / export library") { dialog.dismiss(); libraryOptions() })
        dialog.setContentView(layout)
        dialog.window?.apply { setBackgroundDrawableResource(android.R.color.transparent); setGravity(Gravity.START); setLayout(dp(300),ViewGroup.LayoutParams.MATCH_PARENT) }
        dialog.show(); dialog.window?.setLayout(minOf(dp(320),resources.displayMetrics.widthPixels-dp(36)),ViewGroup.LayoutParams.MATCH_PARENT)
    }
    private fun libraryOptions() {
        AlertDialog.Builder(this).setTitle("Your library").setItems(arrayOf("Import library / Instapaper CSV","Export backup","Import PDF","Reading appearance","About Sifr")) { _,which ->
            when(which) {
                0 -> pickDocument(IMPORT_LIBRARY, "*/*")
                1 -> startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply { addCategory(Intent.CATEGORY_OPENABLE); type="application/zip"; putExtra(Intent.EXTRA_TITLE,"Sifr-library.zip") },EXPORT_LIBRARY)
                2 -> pickDocument(IMPORT_PDF,"application/pdf")
                3 -> showAppearance()
                4 -> alert("Sifr for Android", "A free, local reading library. Version ${BuildConfig.VERSION_NAME}.\n\nArabic and English reading, 35 themes, custom fonts, highlights, notes, and offline articles.\n\nMozilla Readability: Apache 2.0\njsoup: MIT\n\nYour library stays on this device.")
            }
        }.show()
    }
    private fun promptSave(prefill:String="") {
        val initial=prefill.ifEmpty {
            runCatching { (getSystemService(CLIPBOARD_SERVICE) as android.content.ClipboardManager).primaryClip?.getItemAt(0)?.coerceToText(this)?.toString()?.trim() }
                .getOrNull()?.takeIf { Article.validUrl(it) } ?: ""
        }
        val field=input("https://example.com/article",initial)
        field.inputType=android.text.InputType.TYPE_CLASS_TEXT or android.text.InputType.TYPE_TEXT_VARIATION_URI
        val wrap=column().apply { setPadding(dp(20),dp(8),dp(20),dp(8)); add(field) }
        val dialog=AlertDialog.Builder(this).setTitle("Save an article").setView(wrap).setNegativeButton("Cancel",null).setPositiveButton("Save",null).create()
        dialog.setOnShowListener { dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener {
            val raw=field.text.toString().trim(); val url=if(raw.contains("://"))raw else "https://$raw"
            if(!Article.validUrl(url)) field.error="Enter a valid HTTP or HTTPS link."
            else { dialog.dismiss(); saveUrl(url) }
        } }; dialog.show()
    }
    internal fun saveUrl(url:String) {
        safely {
            val article=store.add(url)
            if(article.content.isNotBlank()||article.localDocumentName!=null) { openArticle(article.id); return@safely }
            if(busy) { toast("Saved as a link. Download it after the current article finishes."); if(screen=="library")showLibrary(); return@safely }
            openArticle(article.id); downloadArticle(article.id)
        }
    }
    private fun downloadArticle(id:String) {
        if(busy) { toast("Still downloading the current article…");return }
        val article=store.find(id)?:return
        busy=true; downloadingId=id; toast("Downloading article…")
        val ua=userAgent
        tasks.execute {
            try {
                val page=ArticleDownloader.get(article.url,ua)
                runOnUiThread {
                    if(isFinishing)return@runOnUiThread
                    if(page.pdf!=null) {
                        safely { File(store.assets,"$id.pdf").writeBytes(page.pdf); store.update(id) { it.localDocumentName="$id.pdf"; if(it.title==it.domain)it.title="PDF document" };busy=false;downloadingId=null;openArticle(id) }
                    } else extractHtml(id,page.html,page.finalUrl,checked=true)
                }
            } catch(error:Exception) { runOnUiThread { busy=false; downloadingId=null; if(error is NeedsBrowser) openBrowser(id) else alert("Article saved as a link",error.message.orEmpty()+"\n\nYou can retry or choose Download using browser from the article menu.") } }
        }
    }

    private fun configure(web:WebView,remote:Boolean) {
        web.settings.javaScriptEnabled=true
        web.settings.domStorageEnabled=remote
        web.settings.allowFileAccess=false; web.settings.allowContentAccess=false
        web.settings.mixedContentMode=android.webkit.WebSettings.MIXED_CONTENT_NEVER_ALLOW
        web.settings.builtInZoomControls=true; web.settings.displayZoomControls=false
        web.settings.textZoom=100
        web.setBackgroundColor(Color.parseColor(theme.background))
    }
    private fun extractHtml(id:String,html:String,url:String,checked:Boolean=false) {
        if(!checked && HtmlPolicy.challenge(html)) { busy=false; downloadingId=null; toast("Complete the website verification before saving."); if(screen!="browser")openBrowser(id);return }
        val extraction=WebView(this);extractionView=extraction;configure(extraction,false)
        val ua=userAgent
        var started=false
        extraction.webViewClient=object:WebViewClient() {
            override fun onPageFinished(view:WebView?,address:String?) {
                if(started)return;started=true
                val library=assets.open("Readability.js").bufferedReader().use { it.readText() }
                val script=library+"\n(function(){const doc=new DOMParser().parseFromString("+JSONObject.quote(html)+",'text/html');const base=doc.createElement('base');base.href="+JSONObject.quote(url)+";doc.head.appendChild(base);const result=new Readability(doc).parse();return JSON.stringify(result?{title:result.title,author:result.byline||'',html:result.content}:{title:doc.title,author:'',html:(doc.querySelector('article')||doc.querySelector('main')||doc.body).innerHTML});})()"
                extraction.evaluateJavascript(script) { result ->
                    extraction.destroy(); if(extractionView===extraction)extractionView=null
                    tasks.execute {
                        try {
                            val parsed=JSONObject(JSONTokener(result).nextValue() as String)
                            val clean=HtmlPolicy.sanitize(parsed.getString("html"),url)
                            val text=HtmlPolicy.text(clean)
                            require(text.length>=80) { "Not enough article text was found. Try the browser download." }
                            val cached=ArticleDownloader.cacheImages(clean,url,ua)
                            runOnUiThread {
                                busy=false; downloadingId=null
                                if(isFinishing)return@runOnUiThread
                                safely {
                                    store.update(id) { a -> a.title=parsed.optString("title").ifBlank { a.title };a.author=parsed.optString("author");a.readerHTML=cached;a.content=text }
                                    if(selectedArticleId==id)openArticle(id) else if(screen=="library")showLibrary()
                                    toast("Saved for offline reading")
                                }
                            }
                        } catch(error:Exception) { runOnUiThread { busy=false; downloadingId=null; alert("Could not extract this page",error.message.orEmpty()) } }
                    }
                }
            }
        }
        extraction.loadDataWithBaseURL("https://sifr.invalid/", "<html><head><meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; script-src 'unsafe-inline'\"></head><body></body></html>","text/html","UTF-8",null)
    }

    internal fun openArticle(id:String) {
        val article=store.find(id)?:return
        main.removeCallbacks(saveLater); safely { store.flush() }
        if(screen=="library") libraryScrollY=libraryScroll?.scrollY?:0
        destroyReader();selectedArticleId=id;screen="reader";prefs.edit().putString("lastArticle",id).apply()
        val bar=contentFrame(article.domain,true)
        bar.add(button("Aa","Reading appearance") { showAppearance() },dp(48),dp(44))
        bar.add(button("✎","Notes and highlights") { showAnnotations(article.id) },dp(44),dp(44))
        bar.add(button("⋮","Article options") { articleOptions(article) },dp(40),dp(44))
        if(article.localDocumentName!=null && File(store.assets,article.localDocumentName!!).exists()) { showPdf(article);return }
        if(article.content.isBlank()) {
            val empty=column().apply { setPadding(dp(28),dp(60),dp(28),dp(20)) }
            val downloading=busy&&downloadingId==id
            empty.add(label(article.title,25f,bold=true));empty.add(label(if(downloading)"Downloading reader copy…" else "The link is in your library. Download a reader copy to read it offline.",16f,secondary).apply{setPadding(0,dp(18),0,dp(24))})
            if(downloading)empty.add(ProgressBar(this),ViewGroup.LayoutParams.WRAP_CONTENT)
            empty.add(button("Download reader copy",fill=accent){downloadArticle(id)}.apply{isEnabled=!downloading})
            empty.add(button("Download using browser"){openBrowser(id)})
            body.addView(empty);return
        }
        val web=WebView(this);reader=web;configure(web,false)
        web.contentDescription="Article reader"
        web.addJavascriptInterface(object {
            @JavascriptInterface fun selection(text:String) { runOnUiThread { if(selectedArticleId==id) { if(text.isNotBlank())quote=text.take(20000);saveHighlightButton?.visibility=if(text.isBlank())View.GONE else View.VISIBLE } } }
            @JavascriptInterface fun progress(value:Double) { runOnUiThread { if(selectedArticleId==id && value.isFinite()) { store.progress(id,value.coerceIn(0.0,1.0)); main.removeCallbacks(saveLater); main.postDelayed(saveLater,2000) } } }
        },"SifrBridge")
        web.webViewClient=object:WebViewClient() {
            override fun shouldOverrideUrlLoading(view:WebView?,request:WebResourceRequest?):Boolean {
                val uri=request?.url?:return true; val target=uri.toString()
                if(Article.validUrl(target) && Article.normalizedUrl(target)==Article.normalizedUrl(article.url) && !uri.fragment.isNullOrEmpty()) view?.evaluateJavascript("location.hash="+JSONObject.quote("#"+uri.fragment),null)
                else if(Article.validUrl(target))openExternal(target)
                return true
            }
        }
        body.addView(web,FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,ViewGroup.LayoutParams.MATCH_PARENT))
        saveHighlightButton=button("Save highlight",fill=accent) { saveSelectedHighlight() }.apply { visibility=View.GONE }
        body.addView(saveHighlightButton,FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT,dp(48),Gravity.BOTTOM or Gravity.END).apply {setMargins(dp(16),dp(16),dp(16),dp(16))})
        val fontFile=File(filesDir,"reader-font.bin"); val useCustom=prefs.getString("font","sans")=="custom" && fontFile.exists()
        val current=theme; val size=prefs.getInt("size",20); val spacing=prefs.getFloat("spacing",1.7f); val font=prefs.getString("font","sans")!!
        Thread {
            val data=if(useCustom) fontData ?: android.util.Base64.encodeToString(fontFile.readBytes(),android.util.Base64.NO_WRAP).also { fontData=it } else null
            val document=ReaderDocument.build(article,current,size,spacing,font,data)
            runOnUiThread { if(reader===web && selectedArticleId==id) web.loadDataWithBaseURL("https://sifr.invalid/",document,"text/html","UTF-8",null) }
        }.start()
    }
    internal fun saveSelectedHighlight() {
        val id=selectedArticleId?:return
        if(quote.isBlank())return
        safely {
            store.highlight(id,quote);quote="";saveHighlightButton?.visibility=View.GONE
            reader?.evaluateJavascript("window.sifrHighlights("+JSONArray(store.find(id)!!.highlights.map { it.text }).toString()+")",null)
            toast("Highlight saved")
        }
    }
    private fun openBrowser(id:String) {
        val article=store.find(id)?:return
        destroyReader();screen="browser";selectedArticleId=id
        val bar=contentFrame("Browser download",true)
        bar.add(button("Save article",fill=accent) {
            if(busy)return@button
            browser?.evaluateJavascript("JSON.stringify({html:document.documentElement.outerHTML,url:location.href})") { value ->
                try {
                    val captured=JSONObject(JSONTokener(value).nextValue() as String)
                    val url=captured.getString("url");require(Article.validUrl(url))
                    busy=true;downloadingId=id;extractHtml(id,captured.getString("html"),url)
                } catch(error:Exception) { busy=false;downloadingId=null;toast(error.message?:"Page is not ready yet") }
            }
        },ViewGroup.LayoutParams.WRAP_CONTENT,dp(44))
        val layout=column()
        layout.add(label("Complete any website check, then tap Save article.",12f,secondary).apply{setPadding(dp(18),dp(10),dp(18),dp(10))})
        val address=label(article.url,11f,secondary).apply {maxLines=2;setPadding(dp(18),0,dp(18),dp(10))};layout.add(address)
        val progress=ProgressBar(this,null,android.R.attr.progressBarStyleHorizontal).apply {max=100};layout.add(progress,ViewGroup.LayoutParams.MATCH_PARENT,dp(3))
        val web=WebView(this);browser=web;configure(web,true)
        web.webChromeClient=object:WebChromeClient(){override fun onProgressChanged(view:WebView?,newProgress:Int){progress.progress=newProgress;progress.visibility=if(newProgress==100)View.GONE else View.VISIBLE}}
        web.webViewClient=object:WebViewClient(){
            override fun onPageFinished(view:WebView?,url:String?){address.text=url}
            override fun shouldOverrideUrlLoading(view:WebView?,request:WebResourceRequest?):Boolean = request?.url?.toString()?.let { !Article.validUrl(it) } ?: true
        }
        layout.add(web,ViewGroup.LayoutParams.MATCH_PARENT,0,1f);body.addView(layout);web.loadUrl(article.url)
    }

    private fun articleOptions(article:Article) {
        val choices=if(article.trashedAt!=null) arrayOf("Restore from trash","Delete permanently") else arrayOf(
            if(article.isFavorite)"Remove favorite" else "Favorite",
            if(article.completedAt!=null)"Mark unread" else "Mark read",
            if(article.isArchived)"Move to inbox" else "Archive",
            "Folder and tags","Reading direction","Find in article",if(tts?.isSpeaking==true)"Stop reading aloud" else "Read aloud","Speed reader",
            "Refresh reader copy","Download using browser","Open original","Share link","Move to trash")
        AlertDialog.Builder(this).setTitle(article.title).setItems(choices) { _,which ->
            if(article.trashedAt!=null) {
                if(which==0)safely{store.update(article.id){it.trashedAt=null};showLibrary()}
                else AlertDialog.Builder(this).setTitle("Delete permanently?").setMessage("This removes the article and its annotations from this device.").setNegativeButton("Cancel",null).setPositiveButton("Delete") {_,_->safely{store.permanentlyDelete(article.id);showLibrary()}}.show()
            } else when(which) {
                0 -> safely{store.update(article.id){it.isFavorite=!it.isFavorite};if(screen=="library")showLibrary()else toast(if(store.find(article.id)!!.isFavorite)"Added to favorites"else"Removed favorite")}
                1 -> safely{store.update(article.id){if(it.completedAt==null){it.completedAt=Instant.now().toString();it.readingProgress=1.0}else{it.completedAt=null;it.readingProgress=0.0}};if(screen=="library")showLibrary()else toast(if(store.find(article.id)!!.completedAt!=null)"Marked read" else "Marked unread")}
                2 -> safely{store.update(article.id){it.isArchived=!it.isArchived};showLibrary()}
                3 -> editOrganization(article)
                4 -> AlertDialog.Builder(this).setTitle("Reading direction").setItems(arrayOf("Automatic","Left to right","Right to left")){_,index->safely{store.update(article.id){it.direction=listOf("automatic","leftToRight","rightToLeft")[index]};openArticle(article.id)}}.show()
                5 -> {
                    val field=input("Find text",findQuery)
                    val wrap=column().apply { setPadding(dp(20),dp(8),dp(20),dp(8)); add(field) }
                    val dialog=AlertDialog.Builder(this).setTitle("Find in article").setView(wrap)
                        .setPositiveButton("Find",null).setNeutralButton("Previous",null).setNegativeButton("Close"){_,_->reader?.clearMatches()}.create()
                    dialog.setOnShowListener {
                        reader?.setFindListener { active,total,done -> if(done) dialog.setTitle(if(total==0)"No match" else "${active+1} of $total") }
                        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener {
                            val query=field.text.toString()
                            if(query==findQuery&&query.isNotEmpty()) reader?.findNext(true) else { findQuery=query; reader?.findAllAsync(query) }
                        }
                        dialog.getButton(AlertDialog.BUTTON_NEUTRAL).setOnClickListener { reader?.findNext(false) }
                    }
                    dialog.setOnDismissListener { reader?.setFindListener(null) }
                    dialog.show()
                }
                6 -> readAloud(article)
                7 -> speedReader(article)
                8 -> downloadArticle(article.id)
                9 -> openBrowser(article.id)
                10 -> openExternal(article.url)
                11 -> runCatching{startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply{type="text/plain";putExtra(Intent.EXTRA_SUBJECT,article.title);putExtra(Intent.EXTRA_TEXT,article.url)},"Share link"))}.onFailure{toast("No app can share this link.")}
                12 -> safely{store.update(article.id){it.trashedAt=Instant.now().toString()};showLibrary()}
            }
        }.show()
    }
    private fun editOrganization(article:Article) {
        val folder=input("Folder",article.folder);val tags=input("Tags, separated by commas",article.tags.joinToString(", "))
        val layout=column().apply{setPadding(dp(20),dp(10),dp(20),dp(10));add(folder);add(tags)}
        AlertDialog.Builder(this).setTitle("Folder and tags").setView(layout).setPositiveButton("Save"){_,_->safely{store.update(article.id){it.folder=folder.text.toString();it.tags=tags.text.toString().split(',').toMutableList()};if(screen=="library")showLibrary()}}.setNegativeButton("Cancel",null).show()
    }
    private fun showAnnotations(id:String) {
        val article=store.find(id)?:return
        val layout=column().apply{setPadding(dp(20),dp(8),dp(20),dp(16))}
        val field=input("Write a note",multiline=true);layout.add(field)
        val dialog=AlertDialog.Builder(this).setTitle("Notes & highlights").setView(ScrollView(this).apply{addView(layout)}).setNegativeButton("Done",null).create()
        layout.add(button("Add note",fill=accent){if(field.text.isNotBlank())safely{store.update(id){it.notes.add(Annotation(text=field.text.toString().trim()))};dialog.dismiss();showAnnotations(id)}})
        article.notes.forEach { note ->
            layout.add(label(note.text,15f).apply{setPadding(0,dp(20),0,dp(4))})
            layout.add(button("Edit note"){dialog.dismiss();val edit=input("Note",note.text,true);AlertDialog.Builder(this).setTitle("Edit note").setView(edit).setPositiveButton("Save"){_,_->safely{store.update(id){it.notes.firstOrNull{n->n.id==note.id}?.text=edit.text.toString()};showAnnotations(id)}}.setNeutralButton("Delete"){_,_->AlertDialog.Builder(this).setTitle("Delete note?").setMessage("This note will be removed.").setNegativeButton("Cancel"){_,_->showAnnotations(id)}.setOnCancelListener{showAnnotations(id)}.setPositiveButton("Delete"){_,_->safely{store.update(id){it.notes.removeAll{n->n.id==note.id}};showAnnotations(id)}}.show()}.setNegativeButton("Cancel",null).show()})
        }
        layout.add(label("HIGHLIGHTS",12f,secondary,true).apply{setPadding(0,dp(22),0,dp(8))})
        if(article.highlights.isEmpty())layout.add(label("Select text in the article, then tap Save highlight.",14f,secondary))
        article.highlights.forEach { highlight ->
            layout.add(label("“${highlight.text}”",16f,Color.rgb(223,194,127)).apply{setPadding(0,dp(14),0,dp(6))})
            if(highlight.note.isNotBlank())layout.add(label(highlight.note,14f,secondary))
            val actions=row()
            actions.add(button("Add / edit comment"){dialog.dismiss();val edit=input("Comment",highlight.note,true);AlertDialog.Builder(this).setTitle("Highlight comment").setView(edit).setPositiveButton("Save"){_,_->safely{store.update(id){it.highlights.firstOrNull{h->h.id==highlight.id}?.note=edit.text.toString()};showAnnotations(id)}}.setNegativeButton("Cancel",null).show()},0,dp(44),1f)
            actions.add(button("Delete"){AlertDialog.Builder(this).setTitle("Delete highlight?").setMessage("This highlight and its comment will be removed.").setNegativeButton("Cancel",null).setPositiveButton("Delete"){_,_->safely{store.update(id){it.highlights.removeAll{h->h.id==highlight.id}};reader?.evaluateJavascript("window.sifrHighlights("+JSONArray(store.find(id)!!.highlights.map{it.text})+")",null);dialog.dismiss();showAnnotations(id)}}.show()},ViewGroup.LayoutParams.WRAP_CONTENT,dp(44));layout.add(actions)
        }
        dialog.show()
    }

    private fun showAppearance() {
        val layout=column().apply{setPadding(dp(18),dp(8),dp(18),dp(18))}
        val scroll=ScrollView(this).apply{addView(layout)}
        val dialog=AlertDialog.Builder(this).setTitle("Reading appearance").setView(scroll).setPositiveButton("Done",null).create()
        fun css(name:String,value:String)=reader?.evaluateJavascript("document.documentElement.style.setProperty('$name',${JSONObject.quote(value)})",null)
        val themeCells=mutableListOf<Pair<ReaderTheme,Button>>()
        listOf("Black gradients","Dark","Light").forEach { family ->
            layout.add(label(family.uppercase(),11f,secondary,true).apply{setPadding(0,dp(14),0,dp(6))})
            ReaderTheme.all.filter{it.family==family}.chunked(3).forEach { group ->
                val row=row()
                group.forEach { color ->
                    val cell=button((if(theme.key==color.key)"✓ "else"")+color.title,"Theme ${color.title}",Color.parseColor(color.background)) {
                        prefs.edit().putString("theme",color.key).apply()
                        themeCells.forEach{(t,b)->b.text=(if(t.key==color.key)"✓ "else"")+t.title}
                        reader?.setBackgroundColor(Color.parseColor(color.background))
                        css("--bg",color.background);css("--fg",color.foreground);css("--detail",color.detail);css("--scheme",if(color.light)"light" else "dark")
                        reader?.evaluateJavascript("document.documentElement.dataset.sifrTheme=${JSONObject.quote(color.key)}",null)
                    }.apply{setTextColor(Color.parseColor(color.foreground));textSize=11f}
                    themeCells.add(color to cell)
                    row.add(cell,0,dp(50),1f);(cell.layoutParams as LinearLayout.LayoutParams).setMargins(dp(2),dp(2),dp(2),dp(2))
                };layout.add(row)
            }
        }
        layout.add(label("TYPEFACE",11f,secondary,true).apply{setPadding(0,dp(20),0,dp(6))})
        val fonts=listOf("sans" to "System Sans","serif" to "System Serif","monospace" to "Monospace") + if(File(filesDir,"reader-font.bin").exists())listOf("custom" to prefs.getString("fontName","Imported font")!!)else emptyList()
        val fontCells=mutableListOf<Pair<String,Button>>()
        fonts.forEach { (key,name) -> val cell=button((if(prefs.getString("font","sans")==key)"✓ "else"")+name,"Font $name") {
            prefs.edit().putString("font",key).apply()
            if(key=="custom") { dialog.dismiss();selectedArticleId?.let{openArticle(it)};showAppearance() }
            else { fontCells.forEach{(k,b)->b.text=(if(k==key)"✓ "else"")+fonts.first{it.first==k}.second}; css("--family",when(key){"serif"->"serif";"monospace"->"monospace";else->"sans-serif"}) }
        }; fontCells.add(key to cell); layout.add(cell) }
        layout.add(button("Import a font (.ttf / .otf)"){dialog.dismiss();pickDocument(IMPORT_FONT,"*/*")})
        val sizeLabel=label("Text size: ${prefs.getInt("size",20)}",14f);layout.add(sizeLabel)
        layout.add(SeekBar(this).apply{max=17;progress=prefs.getInt("size",20)-15;contentDescription="Text size";setOnSeekBarChangeListener(object:SeekBar.OnSeekBarChangeListener{
            override fun onProgressChanged(bar:SeekBar?,value:Int,fromUser:Boolean){prefs.edit().putInt("size",value+15).apply();sizeLabel.text="Text size: ${value+15}";css("--size","${value+15}px")}
            override fun onStartTrackingTouch(bar:SeekBar?){};override fun onStopTrackingTouch(bar:SeekBar?){}
        })})
        layout.add(label("Line spacing",14f))
        layout.add(SeekBar(this).apply{max=85;progress=((prefs.getFloat("spacing",1.7f)-1.35f)*100).toInt();contentDescription="Line spacing";setOnSeekBarChangeListener(object:SeekBar.OnSeekBarChangeListener{
            override fun onProgressChanged(bar:SeekBar?,value:Int,fromUser:Boolean){prefs.edit().putFloat("spacing",1.35f+value/100f).apply();css("--spacing","${1.35f+value/100f}")}
            override fun onStartTrackingTouch(bar:SeekBar?){};override fun onStopTrackingTouch(bar:SeekBar?){}
        })})
        dialog.show()
    }

    private fun readAloud(article:Article) {
        if(tts?.isSpeaking==true){tts?.stop();if(speakingId==article.id){speakingId=null;return}}
        fun speak() {
            val engine=tts?:return
            val available=engine.setLanguage(if(article.isRtl)Locale.forLanguageTag("ar")else Locale.ENGLISH)
            if(available<0){toast("Install a voice for this language in Android text-to-speech settings.");return}
            speakingId=article.id
            article.content.chunked(3000).forEachIndexed { i,part -> engine.speak(part,if(i==0)TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD,null,"sifr-$i") }
        }
        if(tts==null)tts=TextToSpeech(this){status->if(status==TextToSpeech.SUCCESS)speak()else toast("Text-to-speech is not available on this device.")}else speak()
    }
    private fun speedReader(article:Article) {
        val words=article.content.split(Regex("\\s+")).filter{it.isNotBlank()};if(words.isEmpty())return
        var index=(article.readingProgress*words.size).toInt().coerceIn(0,words.lastIndex);var playing=false;var wpm=250
        val word=label(words[index],32f,bold=true).apply{gravity=Gravity.CENTER;setPadding(0,dp(36),0,dp(36));minHeight=dp(180)}
        val layout=column().apply{setPadding(dp(20),dp(10),dp(20),dp(20));add(word)}
        val status=label("250 words per minute",13f,secondary).apply{gravity=Gravity.CENTER};layout.add(status)
        val ticker=object:Runnable{override fun run(){if(!playing)return;word.text=words[index];if(index<words.lastIndex){index++;main.postDelayed(this,60000L/wpm)}else playing=false}}
        val play=button("Play / pause"){playing=!playing;if(playing)main.post(ticker)else main.removeCallbacks(ticker)};layout.add(play)
        layout.add(SeekBar(this).apply{max=450;progress=150;setOnSeekBarChangeListener(object:SeekBar.OnSeekBarChangeListener{override fun onProgressChanged(b:SeekBar?,v:Int,u:Boolean){wpm=v+100;status.text="$wpm words per minute"};override fun onStartTrackingTouch(b:SeekBar?){};override fun onStopTrackingTouch(b:SeekBar?){}})})
        AlertDialog.Builder(this).setTitle("Speed reader").setView(layout).setPositiveButton("Done",null).create().apply{setOnDismissListener{playing=false;main.removeCallbacks(ticker);safely{store.progress(article.id,index.toDouble()/words.size);store.flush()}};show()}
    }
    private fun showPdf(article:Article) {
        safely {
            pdfDescriptor=ParcelFileDescriptor.open(File(store.assets,article.localDocumentName!!),ParcelFileDescriptor.MODE_READ_ONLY)
            pdfRenderer=PdfRenderer(pdfDescriptor!!)
            var page=(article.readingProgress*maxOf(0,pdfRenderer!!.pageCount-1)).toInt()
            val layout=column();val controls=row();val count=label("",13f,secondary);val image=ImageView(this).apply{adjustViewBounds=true;contentDescription="PDF page"}
            val scroll=ScrollView(this).apply{addView(image)}
            fun render(){val renderer=pdfRenderer?:return;renderer.openPage(page).use{p->val width=minOf(resources.displayMetrics.widthPixels,1600);val bitmap=Bitmap.createBitmap(width,(width.toFloat()/p.width*p.height).toInt(),Bitmap.Config.ARGB_8888);bitmap.eraseColor(Color.WHITE);p.render(bitmap,null,null,PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY);image.setImageBitmap(bitmap);pdfBitmap?.recycle();pdfBitmap=bitmap};count.text="${page+1} / ${renderer.pageCount}";store.progress(article.id,if(renderer.pageCount>1)page.toDouble()/(renderer.pageCount-1)else 0.0);main.removeCallbacks(saveLater);main.postDelayed(saveLater,2000)}
            controls.add(button("Previous"){if(page>0){page--;render()}},0,dp(48),1f);controls.add(count,ViewGroup.LayoutParams.WRAP_CONTENT);controls.add(button("Next"){if(page<(pdfRenderer?.pageCount?:0)-1){page++;render()}},0,dp(48),1f)
            layout.add(controls);layout.add(scroll,ViewGroup.LayoutParams.MATCH_PARENT,0,1f);body.addView(layout);render()
        }
    }

    private fun pickDocument(code:Int,type:String) {startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply{addCategory(Intent.CATEGORY_OPENABLE);this.type=type},code)}
    @Deprecated("Activity result compatibility")
    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?) {
        super.onActivityResult(requestCode,resultCode,data)
        if(resultCode!=RESULT_OK)return
        val uri=data?.data?:return
        if(requestCode==EXPORT_LIBRARY){exportLibrary(uri);return}
        if(requestCode==IMPORT_LIBRARY){importLibrary(uri);return}
        safely {
            when(requestCode) {
                IMPORT_FONT -> {
                    val bytes=contentResolver.openInputStream(uri)?.use{ArticleDownloader.readLimited(it,8_000_000)}?:error("Could not open the font.")
                    importFont(bytes,displayName(uri))
                }
                IMPORT_PDF -> {
                    val bytes=contentResolver.openInputStream(uri)?.use{ArticleDownloader.readLimited(it,30_000_000)}?:error("Could not open PDF.")
                    require(bytes.take(4).toByteArray().toString(Charsets.US_ASCII)=="%PDF"){"Choose a PDF document."}
                    val id=java.util.UUID.randomUUID().toString();val article=Article(id=id,url="https://sifr.invalid/local/$id.pdf",title=displayName(uri),localDocumentName="$id.pdf")
                    File(store.assets,"$id.pdf").writeBytes(bytes);store.articles.add(0,article);store.save();openArticle(id)
                }
            }
        }
    }
    private fun exportLibrary(uri:Uri) {
        if(busy){toast("Please wait for the current article to finish.");return}
        val json=store.exportJson();val pdfs=store.articles.mapNotNull{it.localDocumentName}.distinct().map{File(store.assets,it)}
        busy=true;toast("Exporting backup…")
        tasks.execute {
            try { contentResolver.openOutputStream(uri)?.use{BackupIO.export(json,pdfs,it)}?:error("Could not create the backup.");runOnUiThread{busy=false;if(!isFinishing)toast("Backup exported")} }
            catch(error:Exception){ runOnUiThread{busy=false;alert("Sifr",error.message?:"The action could not be completed.")} }
        }
    }
    private fun importLibrary(uri:Uri) {
        if(busy){toast("Please wait for the current article to finish.");return}
        busy=true;toast("Importing…");val assets=store.assets
        tasks.execute {
            try {
                val bytes=contentResolver.openInputStream(uri)?.use{ArticleDownloader.readLimited(it,100_000_000)}?:error("Could not open the file.")
                val (articles,invalid)=if(bytes.take(2).toByteArray().toString(Charsets.US_ASCII)=="PK")BackupIO.unpack(bytes,assets)else {
                    val text=bytes.toString(Charsets.UTF_8)
                    if(text.trimStart().startsWith("[")){val array=JSONArray(text);val list=LibraryStore.decode(array,skipInvalid=true);list to array.length()-list.size}
                    else CsvImporter.articles(text) to 0
                }
                runOnUiThread {
                    busy=false;if(isFinishing)return@runOnUiThread
                    safely {
                        store.lastImportInvalid=invalid;val count=store.importArticles(articles)
                        section="All Articles";libraryScrollY=0;showLibrary()
                        toast("Imported $count articles"+(if(store.lastImportSkipped>0)", skipped ${store.lastImportSkipped} already in your library" else "")+(if(store.lastImportInvalid>0)", skipped ${store.lastImportInvalid} unsupported links" else ""))
                    }
                }
            } catch(error:Exception){ runOnUiThread{busy=false;alert("Sifr",error.message?:"The action could not be completed.")} }
        }
    }
    internal fun importFont(bytes:ByteArray,name:String) {
        require(bytes.size<=8_000_000){"The font must be smaller than 8 MB."}
        val temporary=File(cacheDir,"font-import.tmp").apply{writeBytes(bytes)}
        try {Typeface.createFromFile(temporary);temporary.copyTo(File(filesDir,"reader-font.bin"),overwrite=true)} finally{temporary.delete()}
        fontData=null
        prefs.edit().putString("font","custom").putString("fontName",name).apply()
        selectedArticleId?.let{openArticle(it)};toast("Font imported")
    }
    private fun displayName(uri:Uri):String = contentResolver.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use{if(it.moveToFirst())it.getString(0)else null}?:"Imported file"
    private fun openExternal(url:String){if(Article.validUrl(url))runCatching{startActivity(Intent(Intent.ACTION_VIEW,Uri.parse(url)))}.onFailure{toast("No browser is installed on this device.")}}
    private fun safely(action:()->Unit){try{action()}catch(error:Exception){alert("Sifr",error.message?:"The action could not be completed.")}}
    private fun alert(title:String,message:String){if(!isFinishing)AlertDialog.Builder(this).setTitle(title).setMessage(message).setPositiveButton("OK",null).show()}
    private fun toast(message:String){Toast.makeText(this,message,Toast.LENGTH_SHORT).show()}
    companion object {private const val IMPORT_LIBRARY=101;private const val EXPORT_LIBRARY=102;private const val IMPORT_FONT=103;private const val IMPORT_PDF=104}
}
