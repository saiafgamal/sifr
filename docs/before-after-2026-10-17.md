# Sifr: before and after, 17 October 2026

One row per fix. Before = what you lived with. After = what the app does now.

## Mac: library, list and shortcuts

| # | Before | After |
|---|---|---|
| 1 | Selection goes stale after Mark Read / Archive / Trash; Next Article jumps to top | Body computes once and passes it to ; added file-private and that moves the selection to the row that took the removed row's index (or nil) when the library changes under a fixed section+search. |
| 2 | Switching sidebar section keeps old article open | clears when the article is not in (no search argument, per fix_notes). |
| 3 | Article shortcuts mutate a trashed article | The three onReceive handlers (markComplete, toggleFavorite, toggleArchive) now guard . |
| 4 | Search forces section to All; sidebar clicks do nothing while searching; Trash cannot be searched | Removed ; clears a non-empty . LibraryStore.articles(in:search:) search pool is now so Trash is searchable within Trash. |
| 5 | Trash cannot be emptied; trashed rows cannot be deleted permanently from the list | Trash row context menu gains Divider + 'Delete Permanently…' backed by and a confirmation that clears on match then calls . SidebarView: 'Empty Trash…' context menu on the Trash row (disabled when empty) with an 'Empty Trash?' confirmation alert calling new .… |
| 6 | After Instapaper import the selected article can be a trashed one | . |
| 7 | Save sheet blocks on the whole download; Cancel cancels nothing; incoming saves select late | is now synchronous: inserts, persists, kicks and returns the id; guards so the reader's and Download button do not start a duplicate fetch. AddArticleView calls it directly, then ; state removed. ContentView.saveIncomingRequests is now synchronous. |
| 8 | Title from Chrome/share extension/Services is dropped | ; LibraryStore.add seeds the title from the trimmed sender title, falling back to the host. BrowserExtensions/Chrome/background.js 'Save link' still sends the page title (not in my file list; extraction success overwrites it). |
| 9 | Toolbar buttons and ⌘⌥I stay enabled after Delete Permanently | resets to nil when no longer resolves. |
| 10 | Arabic row titles inconsistently aligned | Moved from the title Text to the row's outer VStack so title, icons, domain line and match hint flow RTL together. |
| 11 | Phantom folder/tag section after its last article leaves | ContentView: and fall back to when the current folder/tag section disappears. |
| 12 | Saving while a search is active keeps old search results | added in the AddArticleView onSaved closure and in saveIncomingRequests. |
| 13 | 100% progress shows nothing in the list | progressLabel drops the guard and shows '100% read' at progress >= 1. ReaderView header emphasis (optional part 2) not touched (not my file). |
| 14 | Second share during cold launch is stuck until a third share | Resolved by the synchronous : the first no longer awaits network work, so the subscription is registered immediately and no notification is missed. |
| 15 | Restore Library Backup has no confirmation | NSAlert ('Replace your library with this backup?', destructive 'Replace Library' / 'Cancel') shown after the open panel and before . The LibraryStore timestamped pre-restore copy (part 2) was not added; see skipped. |
| 16 | Search rows give no hint why they matched | ArticleRow takes ; returns the first matching note, highlight (text or note), or #tag when title/domain do not match; rendered as a secondary one-line Text under the metadata and appended to the accessibility label. |
| 17 | ⌥↑/⌥↓ fire while a text field or sheet has focus | ContentView.selectAdjacent returns early when is true or is an editable NSTextView. |
| 18 | Article menu items stay enabled with no selection | AppNotifications.swift (now imports SwiftUI) adds and ; ContentView publishes ; SifrCommands reads it via and disables Find, Mark Read, Favorite, Archive, Toggle Notes when nil. |
| 19 | No Hide Sidebar; Show Tab Bar items shown | and in applicationDidFinishLaunching. |
| 20 | Selected article and section not restored on relaunch | / written in the section/selection onChange handlers; runs first in , restoring the section (folder/tag only if it still exists) and the article if present and not trashed. LibrarySection gains . |
| 21 | No keyboard way to reach library search | with ; new notification; 'Search Library…' (⌥⌘F) added in . |

## Mac: reader

| # | Before | After |
|---|---|---|
| 22 | Selecting any article without a reader copy re-downloads it and pops a modal error alert on every selection | ReaderView-only variant of the fix: added ; the auto-refresh now runs once per article per launch. The store-side parameter and from fix_notes were NOT added because LibraryStore.swift is being edited by another cluster; the first auto attempt can still alert… |
| 23 | Find in a PDF always jumps to the first match; Next and Previous never advance | Added input; Coordinator keeps matches/matchQuery/matchIndex, re-runs findString only when the query changes, advances or goes back with wrap-around. ReaderView passes . |
| 24 | Notes & Highlights panel turns into a modal sheet by itself when the window is resized below 1200 pt | Added in ReaderView (the finding's variant). The ContentView geometry-action variant from fix_notes was not used because ContentView.swift is owned by another cluster. |
| 25 | Plain-text reader never restores reading position and carries the previous article's scroll offset into the next one | ReaderTextView gets ; update() takes the coordinator, sets before the text swap and calls (Task @MainActor, waits up to ~160 ms for the clip view to get a height, scrolls to progress, reports only onScrollOffset). boundsChanged is suppressed while restoring. R… |
| 26 | Find in article shows a search bar that never searches when the reader copy is plain text | ReaderTextView gets findQuery/findRequestID/findBackwards/onFindResult; Coordinator.findIfNeeded searches with NSString.range(of:options:range:) from the current selection with wrap-around, selects, scrolls, shows the find indicator and reports asynchronously.… |
| 27 | Plain-text reader never paints saved highlights | ReaderTextView gets highlightTexts/highlightBackground/highlightForeground; update() paints / for every after both attribute branches. ReaderView passes and NSColor(theme.highlightBackground/Foreground). |
| 28 | Changing theme, typeface, text size or line spacing reloads the whole article | Reload signature now only bodyHTML, direction, baseURL. Added and which evaluates (also from didFinish). ReaderDocumentBuilder: added , sets color-scheme and --reader-* vars on documentElement.style and fontFamily/fontSize/lineHeight on body.style; h1-h6 now .… |
| 29 | Arabic article title jumps from the right edge to the left edge when the header collapses | Compact title gets before the layoutDirection environment and . |
| 30 | Speed reader starts flashing words the instant it opens and forgets the chosen speed | starts false; is . |
| 31 | ⌘F while the find bar is already open does not focus the field, and 'No match' sticks while retyping | Added , bumped by the .sifrFindArticle handler and observed by ReaderFindBar ( + setting isFocused). Added ; requestFind only writes findQuery when trimming changed it. |
| 32 | Table-of-contents and footnote links (#anchor) open the original website in the browser | decidePolicyFor allows same-document fragment links via (URLComponents compare with fragments cleared). Step 2 was NOT done: that file and the tests belong to another cluster; anchors with stripped targets now do nothing instead of opening the browser. |
| 33 | Saved highlights that span two paragraphs are never painted | paintSavedHighlights now matches each phrase with a whitespace-tolerant RegExp (, escaped) over raw fullText, keeping the node mapping unchanged. Verified with node: both cross-paragraph and inner-newline cases match. |
| 34 | An English paragraph inside an Arabic article (or vice versa) is aligned to the wrong side | Added the inline per-block direction tagging script (0.25 RTL-letter ratio, skips blocks with dir or inside pre) before the first paint, plus CSS , , . JS syntax verified with node --check after Swift unescaping. |
| 35 | Inline code in Arabic articles renders with its parentheses on the wrong side | . |
| 36 | Facebook interactive view shows 'Facebook Could Not Load' when a link is clicked before the page finished loading | Added (NSURLErrorCancelled, WebKitErrorDomain 102) and early-return guards in both failure delegates. Same guard applied to ArticleCaptureWebView in BrowserArticleDownloadView.swift as the fix_notes suggested. |
| 37 | Every Find match pops up the 'Save highlight' button because window.find selects the match | Find script is now an IIFE that sets around window.find and returns the result; the selectionchange handler posts '' while sifrFinding is set. |
| 38 | Opening an article that fits on screen resets its saved reading progress to 0% | postProgress returns early when scrollHeight - innerHeight <= 0. Also applied the equivalent guard in ReaderTextView.boundsChanged (progress only when the document is taller than the clip view). |
| 39 | Speed reader buttons have no accessibility labels, tooltips or keyboard control | Back/Play-Pause/Forward use Label + .labelStyle(.iconOnly) with .help; shortcuts , Space, (no modifiers). |

## Mac: saving and storage

| # | Before | After |
|---|---|---|
| 40 | Trash, Completed sorted by save date | Nested sortDate(_:) picks trashedAt for .trash and completedAt for .completed (fallback savedAt); In Progress kept on savedAt per fix_notes. |
| 41 | Search query not trimmed in store | Store-side part only: articles(in:search:) trims the query first so a lone space no longer scans everything. The ContentView caching/debounce half belongs to the views cluster. |
| 42 | Every 1% progress rewrites the whole library | Added persistTask + schedulePersist() (1 s debounce, @MainActor Task, cancelled/restarted per call). setProgress now updates in place and calls schedulePersist() instead of mutate(). persist() cancels any pending task first, so every synchronous persist supers… |
| 43 | Duplicate check misses http/https, www, tracking params | Added private duplicateKey(_:) (https scheme, lowercase host, strip www., fragment/user/password, trailing slash, utm_*/fbclid/gclid/mc_* params, sorted query). add() and importRecords use it; importRecords builds a Set once. normalizedURL kept for restoreBack… |
| 44 | Redirected links keep pre-redirect URL | ExtractedArticle gained finalURL (set in both constructor sites). refresh() computes resolvedURL before mutate: adopts result.finalURL only when its duplicateKey differs from the stored URL and no other article already has that key. |
| 45 | Re-saving a trashed link says Already in your library | add(): when the existing match has trashedAt != nil, mutate clears trashedAt, bumps savedAt and sets statusMessage = "Restored from Trash". Android half not in my cluster. |
| 46 | windows-1256 pages saved as mojibake | Added nonisolated static decodeHTML(_:headerCharset:): strict UTF-8 first, then header charset, then <meta charset> sniff on the first 2 KB, then Latin-1. extract(from:) uses it with http.textEncodingName. |
| 47 | Overlapping downloads share one spinner flag and error slot | Replaced stored isFetching with private(set) fetchingIDs: Set<Article.ID>, inserted/removed in refresh(); dropped lastError = nil. Kept isFetching as a computed so ReaderView.swift:175 still compiles; the views cluster can switch it to store.fetchingIDs.contai… |
| 48 | Reader copy drops images after the 16th and under 1 KB | Per fix_notes: prefix(16) -> prefix(48), 1 KB floor -> 256 bytes, and elements whose src already starts with data:image/ are kept instead of removed. Uncached remote images are still removed (CSP img-src data:). |
| 49 | Import crashes on repeated CSV header column | Dictionary(uniqueKeysWithValues:) replaced with Dictionary(_, uniquingKeysWith: { first, _ in first }). |
| 50 | Navigating away shows a modal cancelled alert | refresh() now has and before the generic catch. |
| 51 | sourceHTML stored forever but never read | refresh and saveBrowserArticle set updated.sourceHTML = ""; Article.normalize() sets sourceHTML = ""; load() normalizes every decoded article (primary and recovered backup) so the file shrinks on the next natural persist. Codable field kept for backward compat… |
| 52 | Export deletes the old backup before writing; exports [] when load failed | exportBackup guards on loadFailed (throws new LibraryExportError.libraryUnreadable), flushes pending progress, stages the package in an .itemReplacementDirectory and finishes with FileManager.replaceItemAt. Plain JSON branch unchanged apart from the guard. |
| 53 | Case-variant folders and tags become separate sidebar rows | tags and folders now go through private dedupedCaseInsensitively(_:) (sorted, first spelling kept). Read side only; setFolder/setTags untouched. |
| 54 | Mark Unread leaves article in Archive with auto-archive on | Replaced the one-way line with . |
| 55 | Saving the same selection twice creates duplicate highlights | addHighlight checks article(id:)?.highlights for an exact text match before mutate; on a match sets statusMessage = "Already highlighted" and returns. |

## Mac: notes and highlights

| # | Before | After |
|---|---|---|
| 56 | Unsent New note draft survives switching articles and gets attached to the next article | syncArticleFields() now also sets noteText = "" so the draft clears on onAppear and on article.id change, matching how Tags and Folder reset. |
| 57 | Edited note and highlight-note text is silently discarded unless the small plain 'Save' is clicked | EditableNoteCard and HighlightCard TextFields gained .onSubmit (commits on Return) and .onDisappear (commits trimmed text when it differs from the stored value; note card skips empty text). Save buttons kept. |
| 58 | Inspector tells you to highlight in readers that cannot produce a selection (PDF, Facebook, empty) | Added a private computed canHighlight inside ArticleInspectorView (false when a local PDF copy exists or article.content is empty, mirroring ReaderView branch order) and the empty-highlights hint now reads "Highlights are not available for this document." in t… |
| 59 | Tags typed with the Arabic comma are stored as one tag | saveTags() splits on both "," and "،" via split(whereSeparator:). AddArticleView.swift:65 and Android MainActivity.kt:419 still split on ASCII comma only; they are outside this cluster's files. |

## Mac: share and Chrome extension

| # | Before | After |
|---|---|---|
| 60 | Share sheet keeps spinning next to the red error message | Made a stored property ( beside statusLabel), removed the local declaration in loadView, and in fail(_:) added and before the asyncAfter cancel. |
| 61 | Chrome save failures are only a 2.5 s '!' badge; the reason is hidden in the hover title | In showStatus the reset delay is now so failure badge and title persist 10 s; appended to the two reset calls so a closed tab does not log an unhandled rejection. |

## Android phone

| # | Before | After |
|---|---|---|
| 62 | Second MainActivity from share overwrites library.json | launchMode singleTop -> singleTask so shares route to the existing instance via onNewIntent; handleIntent now nulls intent.action after handling. |
| 63 | Every 1% of reader scroll rewrites the whole pretty-printed JSON on the UI thread | progress() now updates memory and sets dirty; added flush(); exportJson() drops toString(2) indentation. MainActivity debounces with saveLater (2 s) from the JS bridge and PDF render, flushes in onPause/showLibrary/openArticle/speed-reader dismiss. Disk write… |
| 64 | Footnote/in-page links open the external browser and ids are stripped | Safelist allows id on :all; MainActivity shouldOverrideUrlLoading (line 378) sets location.hash in place when the target is the article URL plus a fragment. |
| 65 | Find in article cannot step through matches | Dialog keeps findQuery, Find/Previous buttons no longer dismiss, FindListener shows 'N of M' / 'No match' in the title, listener cleared on dismiss. |
| 66 | Arabic titles left-aligned (Gravity.END on RTL paragraph) | Removed the gravity override; default START + FIRST_STRONG right-aligns Arabic. |
| 67 | Deleting a highlight or note has no confirmation | Both deletes wrapped in AlertDialog confirmations; note Cancel/cancel reopens the annotations list. |
| 68 | Shared link thrown away while busy; silent no-op download button | saveUrl always store.add()s first and only skips the download while busy; downloadArticle toasts when busy; downloadingId tracked and the empty reader shows 'Downloading reader copy…' with a ProgressBar and a disabled button. |
| 69 | Theme/Done in Reading appearance reloads the article and reopens the dialog | ReaderDocument exposes --bg/--fg/--detail/--size/--spacing/--family/--scheme CSS vars and data-sifr-theme; theme, size, spacing and built-in font changes apply in place via evaluateJavascript with checkmarks updated; Done is a plain dismiss. Custom-font select… |
| 70 | Back in the browser-download screen ignores WebView history | browser branch calls browser.goBack() when canGoBack(). |
| 71 | Empty sections/searches say 'Nothing here yet' + first-article CTA; search ignores section | Empty state now says 'No matches for "…"' with Clear search, or 'Nothing in <section>'; first-article CTA only when the library is empty. LibraryStore.visible() ANDs the section match into the search branch. |
| 72 | Read aloud keeps speaking after Back or article switch; menu never says Stop | destroyReader() stops TTS; speakingId tracks the spoken article so a tap on another article restarts instead of only stopping; menu label is 'Stop reading aloud' while speaking. |
| 73 | Mark read/unread from the reader reloads and jumps; completed articles open at the bottom | Branch 1 toasts 'Marked read'/'Marked unread' instead of openArticle; ReaderDocument restores scroll as 0 when readingProgress >= 1. |
| 74 | Long titles cut after three lines with no ellipsis | Added ellipsize=TruncateAt.END to the card title. |
| 75 | Recreated activity re-handles the share intent and loses section/search | handleIntent only when state == null and intent.action nulled afterwards; section and search saved in onSaveInstanceState and restored before showLibrary(). |
| 76 | One non-http(s) URL aborts the entire import | Added Article.fromOrNull; LibraryStore.decode(array/raw, skipInvalid) skips bad rows on import paths (importJson, BackupIO.unpack, MainActivity JSON import) while startup decode stays strict; lastImportInvalid counted and reported in the import toast. |
| 77 | AVIF/svg/jpg data images deleted at render; downloader rejects them | Render regex accepts any image/<token>;base64; ArticleDownloader accepts any image/* mime and normalises image/jpg to image/jpeg. |
| 78 | Backup export and library import run on the main thread | New exportLibrary()/importLibrary() run file I/O, unzip, parse and PDF writes on tasks with busy flag and toasts; store mutation (importArticles) and showLibrary stay on the UI thread. BackupIO.export(json,pdfs,output) and BackupIO.unpack(bytes,assets) added… |
| 79 | Charset read only from the HTTP header; meta charset ignored | When the header has no charset, Jsoup.parse(InputStream, null, url) sniffs BOM/meta charset; header path unchanged. |
| 80 | dir attributes stripped, mixed-direction paragraphs flip | Safelist allows dir on :all. |
| 81 | Imported font re-read and base64-encoded on the UI thread every open | @Volatile fontData cache filled once (now on the document build thread) and cleared in importFont. |
| 82 | Full-page jsoup parse and sanitise on the UI thread in save and open paths | extractHtml gets checked=true from downloadArticle to skip the duplicate challenge parse; sanitize/text/cacheImages now run inside tasks.execute; openArticle builds ReaderDocument on a Thread and loads it via runOnUiThread only if the reader is still current. |
| 83 | Import silently skips already-saved URLs | lastImportSkipped = incoming.size - added; import toast reports 'skipped N already in your library'. |
| 84 | Library search does not match the site domain | article.domain added to the search fields. |
| 85 | Back to the library resets list scroll to the top | libraryScroll/libraryScrollY fields; position captured in showLibrary() and openArticle() when the list is on screen, restored with scroll.post after populate(); reset to 0 on section change, demo load and import. |
| 86 | No Share link in the article menu | 'Share link' inserted before 'Move to trash' (index 11, ACTION_SEND chooser); trash moved to index 12. |
| 87 | Save dialog ignores a URL on the clipboard | promptSave prefills from the clipboard when the prefill is empty and the text is a valid HTTP(S) URL. The optional tags field was not added (feature, not a fix). |
| 88 | Search rebuilds every card on every keystroke | populate() debounced 250 ms via the main Handler; the pending Runnable is cancelled on the next showLibrary(). No result cap added. |

## Done by hand after the agents

| # | Before | After |
|---|---|---|
| 89 | ContentView was too big for the Swift 6 compiler after the fixes | Body split into three layers; builds clean |
| 90 | ⌘N opened the Save sheet on top of a browser verification sheet | ⌘N is ignored while verification is open |
| 91 | Note Save button worked on an empty note | Save is disabled until there is text |

## Still open (not fixed)

| Before | Why |
|---|---|
| A highlight paints every copy of the same sentence | Needs a position field on highlights; bigger change |
| Read aloud starts at word one, not where you are | Deferred |
| No keyboard shortcut for Save highlight | Deferred |
| Restore Backup keeps no dated copy of the old library | Confirmation added only |