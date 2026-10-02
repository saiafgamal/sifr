# Privacy

Sifr stores its library locally in `~/Library/Application Support/Sifr`. Library records include saved URLs, article text, reading progress, tags, folders, notes, and highlights. PDF documents are stored beside the library in its `Assets` folder.

Sifr does not include an analytics SDK, telemetry uploader, account service, cloud database, or subscription backend. Saving a URL downloads the page from the original website and may download a bounded set of article images. Those websites receive ordinary network requests and apply their own privacy policies.

The interactive browser for site verification or Facebook uses a persistent local WebKit website store. Sign-in state and site cookies are managed by WebKit on the Mac. Sifr captures the loaded page when you choose Save Loaded Article; it does not export the browser's cookies to the Chrome extension or a Sifr server.

The Chrome extension uses `activeTab`, `contextMenus`, and `nativeMessaging`. It sends the chosen HTTP/HTTPS URL and title to the app's local native host. It does not request full browsing history or access to every site. The extension passes a link, not your browser's page contents or login cookies.

Library backups include personal library data and saved documents. Keep your backups somewhere appropriate for that information. Deleting the app does not automatically delete the library or its backups.

Repository screenshots use an isolated demonstration library with generic folders and tags. Two article excerpts are shown with attribution. Personal libraries, browsing sessions, backups, downloaded article files, developer logs, and font files are excluded from this repository.
