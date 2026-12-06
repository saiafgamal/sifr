# State machines

Every piece of Sifr that moves through a fixed set of states is written as an explicit type, with its transitions in one place and a test beside it. Change behaviour by changing the type and its test, not by adding a flag to a view.

Run the tests with `./script/build_and_run.sh --test` (Swift) and `node --test BrowserExtensions/Chrome` (extension).

## macOS app

The types live in `Sources/Sifr/StateMachines/`; tests are in `Tests/SifrTests/StateMachineTests.swift`.

| Machine | Type | States | Owner |
|---|---|---|---|
| Where an article lives | `Article.Shelf` | library, archive, trash | `Article.apply(_:)`, called by `LibraryStore` |
| How far it was read | `Article.ReadingState` | unread, inProgress, completed | `Article.apply(_:)` |
| Reader copy download | `DownloadState` | idle, downloading, needsBrowser, failed | `LibraryStore.downloads` |
| What the reader pane shows | `ReaderContent` | pdf, interactiveSource, missing, structured, plainText | `LibraryStore.readerContent(for:)` |
| Library file health | `LibraryStorageState` | healthy, recovered, unreadable | `LibraryStore.storage` |
| Download Using Browser sheet | `BrowserCapture` | loading, ready, saving | `BrowserArticleDownloadView` |
| Embedded Facebook page | `PageLoad` | loading, loaded, failed | `FacebookSourceView` |
| Speed reader playback | `SpeedReaderSession` | empty, paused, playing, finished | `SpeedReaderView` |
| Find in article | `ReaderFind` | closed, open (no result or no match) | `ReaderView` |
| Notes and highlights panel | `InspectorPresentation` | hidden, sidebar, sheet | `ReaderView` |
| Read aloud | `SpeechController.State` | idle, speaking | `SpeechController` |
| Share extension request | `SifrShareViewController.Phase` | waiting, readingItem, openingApp, finished, failed | `Sources/SifrShareExtension` |

Rules that are easy to get wrong:

- The article fields `isArchived`, `trashedAt`, `completedAt` and `readingProgress` are the file format, shared with Android backups. Read `shelf` and `readingState`; write through `apply(_:)`.
- Trash wins over archive, and restoring returns an article to the shelf it left.
- Scrolling to the end does not complete an article. Only "Mark read" does.
- A `recovered` library must not copy the file on disk over `library.previous.json` on its next write; an `unreadable` one is never written.
- Download state is per article and lasts for the session. It is not saved.

## Chrome extension

`BrowserExtensions/Chrome/background.js` keeps one status per tab: idle, saving, saved, failed. Saved and failed return to idle on a timer; a click while saving is ignored.

## Not yet explicit

- **Android** (`android/.../MainActivity.kt`): the screen (`screen`), section, `busy` / `downloadingId`, `speakingId` and the library's `writable` / `dirty` / `warning` flags are still loose variables. The section is matched by its display string.
- **Library window sheets** (`ContentView`): "Save Article" and "Download Using Browser" are two separate sheets kept apart by `isPresentationAllowed`.
- **Selection repair** (`ContentView`): the selected section and article are kept valid by a chain of `onChange` handlers.
