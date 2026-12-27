# Sifr

**A free, open-source alternative to Instapaper for macOS and Android.**

Save articles for later, read them offline, and make the reading experience your own. Sifr combines a native sidebar library with natural English LTR and Arabic RTL reading, 35 themes, and your choice of any font family installed on your Mac.

https://github.com/user-attachments/assets/196ef842-b90b-49bf-8483-b15c0508ea38

The [Android app](android/README.md) brings the local library, reader, annotations, themes, font-file import, and Android sharing to phones. Its source, emulator tests, and APK build instructions are in [`android/`](android/).

No Sifr account or subscription is required. Your library, progress, notes, and highlights stay on your Mac.

![Sifr reading an English article in the Paper theme with Georgia, alongside the library sidebar](docs/screenshots/english-ltr-paper.jpg)

## A sidebar designed for a reading library

The three-column layout keeps your library, article list, and current article together. The sidebar gives you quick access to **Inbox, In Progress, Completed, Favorites, and All Articles**, followed by your **folders and tags**. Article counts make the library easy to scan; Archive and Trash keep older reading recoverable.

Search reaches across the whole library, including article text and your annotations. Keyboard shortcuts let you save, find, favorite, archive, and move between articles without leaving the reader.

## English and Arabic, in the same library

Sifr detects the article's reading direction and lays out the reader accordingly. Arabic text keeps its natural RTL order, English stays LTR, and mixed text, numbers, and links remain readable. You can also choose the direction for an individual article.

The screenshot below shows **“الذكاء الاصطناعي: لم نعد وحدنا” by عامر محسن** in the Midnight theme. Both screenshots use a demonstration library with generic folders and tags.

![The requested Arabic article in Sifr’s RTL reader, with the sidebar and a mixed-language article list](docs/screenshots/arabic-rtl-midnight.jpg)

## Make it comfortable to read

**35 reading themes** cover deep black gradients, colored dark surfaces, warm light backgrounds, and fine paper textures. Switch themes from the reading appearance control, then adjust text size, line spacing, and column width.

| Family | Themes |
| --- | --- |
| Black gradients | Obsidian, Onyx, Eclipse, Abyss, Carbon, Soot, Black Pearl, Void |
| Dark | Dusk, Slate, Ocean, Forest, Cocoa, Charcoal, Night, Ink, Midnight, Graphite, Plum, Aubergine, Moss, Espresso, Aurora, Ember, Tide, Fjord, Nebula, Velvet, Burgundy, Copper, Pine, Moonlight |
| Light | Paper, Linen, Sand |

| Black and dark themes | More dark themes and light themes |
| --- | --- |
| ![Black gradient and dark theme picker](docs/screenshots/themes-dark.jpg) | ![Dark and light theme picker with Paper selected](docs/screenshots/themes-light.jpg) |

**Use any installed font family.** The searchable font picker reads the fonts available on your Mac, including fonts you install through Font Book. You are not limited to a short bundled list. System Serif and System Sans are also available, with Arabic fallback fonts for mixed-language reading.

![Searching installed fonts and choosing Georgia in Sifr](docs/screenshots/font-picker.jpg)

## More reading features

- Save article text and bounded images for offline reading; keep the original link accessible.
- Keep local PDF copies and read them inside the app.
- Save highlights and notes. Highlights update in place, preserving the article and reading position.
- Resume reading with saved progress, and use article find, read-aloud, or the speed reader.
- Import an Instapaper CSV export, and export or restore a self-contained `.sifrbackup` library backup.
- Save links through macOS sharing, the app's Save Article dialog, or the Chrome extension.
- Use **Download Using Browser** for sites that need JavaScript or browser verification. After completing the site's check, choose **Save Loaded Article** to save the loaded page.

Sifr provides local libraries on macOS and Android. It does not provide cloud sync, an iPhone app, or an Instapaper account connection. Website sign-in, verification, and access restrictions still apply.

## Build and run

Requirements: **macOS 14 or later**, an Xcode toolchain with **Swift 6.2 or later**, and Python 3 only if you want to package the Chrome extension. Swift Package Manager downloads the pinned dependencies during the first build.

```bash
git clone https://github.com/saiafgamal/sifr.git
cd sifr
./script/build_and_run.sh --verify
```

The script builds the Swift package, packages the macOS app and share extension, signs the local bundle, and launches Sifr. The locally built app is at `dist/Sifr.app`.

To build without launching:

```bash
./script/build_and_run.sh --build-only
```

To install Sifr in `/Applications` and register the Chrome native messaging bridge:

```bash
./script/build_and_run.sh --install
```

The local build is ad-hoc signed for development. This repository does not currently ship a notarized macOS installer.

## Chrome extension

The **Save to Sifr** extension saves the active page or a right-clicked link to the app. Use the toolbar button, context menu, or **Control-Shift-S** on macOS.

1. Build and install the app using the command above.
2. Download and unzip [Save to Sifr for Chrome 0.2.1](downloads/Save-to-Sifr-Chrome-0.2.1.zip), or use the source folder [BrowserExtensions/Chrome](BrowserExtensions/Chrome).
3. Open `chrome://extensions`, enable **Developer mode**, choose **Load unpacked**, and select the folder containing `manifest.json`.
4. Pin **Save to Sifr** to the Chrome toolbar.

The source and ready-to-load ZIP are both included. To rebuild the ZIP:

```bash
python3 script/package_chrome_extension.py
```

See the [extension guide](BrowserExtensions/Chrome/README.md) for its permissions and local bridge details.

## Development

```bash
swift test
```

The Swift Testing suites cover imports, article direction, reader structure, theme contrast, installed fonts, annotations without reloads, browser verification, and library persistence and recovery.

| Directory | Contents |
| --- | --- |
| `Sources/Sifr` | SwiftUI app, library model, extraction, and reader |
| `Sources/SifrShareExtension` | macOS share extension |
| `Sources/SifrNativeHost` | Chrome native messaging bridge |
| `BrowserExtensions/Chrome` | Manifest V3 extension |
| `Tests/SifrTests` | Automated tests with synthetic fixtures |
| `script` | App build and extension packaging |
| `docs/screenshots` | Native product screenshots |

For demos or local testing, `SIFR_LIBRARY_PATH` accepts an absolute path to a separate library JSON file. Normal launches use `~/Library/Application Support/Sifr/library.json`. Demo data and backups are excluded from Git.

## Privacy and licensing

Sifr has no Sifr-hosted service, analytics SDK, or subscription backend. Saving an article contacts its website and image hosts; the interactive browser uses its own local WebKit session. The Chrome extension sends only the selected URL and title to the app's local native messaging bridge. See [PRIVACY.md](PRIVACY.md) for details.

Sifr is released under the [MIT License](LICENSE). Dependency licenses and screenshot article credits are documented in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The article excerpts shown in screenshots remain the property of their authors and publishers.

Sifr is an independent project and is not affiliated with Instapaper.
