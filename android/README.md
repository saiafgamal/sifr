# Sifr for Android

A native Android version of Sifr: a local reading library with Arabic RTL and English LTR, offline articles, annotations, and customizable reading appearance.

## What is included

- Phone-friendly library drawer: Inbox, In Progress, Completed, Favorites, All Articles, folders, tags, Archive, and Trash.
- Save a URL directly, or share a link to Sifr from an Android browser or another app.
- Mozilla Readability article extraction, restricted reader HTML, and bounded offline image caching.
- Browser-assisted capture for websites that require JavaScript or a verification step. Complete the site's check, then tap **Save article**.
- Automatic RTL/LTR detection and a per-article direction override.
- All **35** themes currently defined in Sifr's macOS source, plus adjustable text size and line spacing.
- System Sans, System Serif, Monospace, and local TTF/OTF font import.
- Highlights, notes, highlight comments, favorites, saved progress, and article search.
- PDF import/viewing with page navigation, read-aloud using installed Android voices, and a speed reader.
- Instapaper CSV import, Sifr JSON import, and a ZIP backup containing the library and local PDF assets.
- Optional synthetic English and Arabic demo articles, added only when you choose **Try the demo library**.

## Build

Requirements:

- Java 17
- Android SDK platform 36 and build tools
- A network connection for the first Gradle/dependency download

```bash
./build.sh
```

The wrapper pins Gradle 8.14 with its SHA-256 checksum. Android Gradle Plugin is 8.11.1 and Kotlin is 2.2.20.

APK output:

```text
app/build/outputs/apk/release/app-release.apk
```

The local release build uses the Android development signing key. It is installable for testing and is not a Play Store release. A production distribution should use its own maintained signing key.

## Install

Open the APK on an Android 8.0 or newer device and follow Android's installation prompts, or install with ADB:

```bash
adb install -r app/build/outputs/apk/release/app-release.apk
```

Package name: `org.sifrapp.sifr`.

## Tests and emulator

```bash
./gradlew :app:testDebugUnitTest
./gradlew :app:assembleDebug :app:assembleDebugAndroidTest
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb install -r app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk
adb shell am instrument -w org.sifrapp.sifr.test/androidx.test.runner.AndroidJUnitRunner
```

The emulator tests use synthetic articles and a local HTTP fixture. They exercise English/Arabic reading, in-place highlighting, theme changes, reopening, Android sharing, browser capture after a simulated verification response, PDF page rendering, and backup/recovery. They do not solve a live CAPTCHA.

Screenshots are saved on the emulator under the app's external files `qa` directory and can be pulled with:

```bash
adb pull /sdcard/Android/data/org.sifrapp.sifr/files/qa qa/emulator
```

## Data and platform differences

The library and PDF assets are stored in the app's private storage. There is no cloud sync or analytics service. Android automatic cloud backup is disabled; use the explicit export option to keep a backup before uninstalling.

Android sharing replaces the desktop Chrome native-messaging extension. Fonts are imported as files because Android does not expose a desktop-style Font Book library. PDF pages can be viewed and annotated with article notes; PDF text selection and inline PDF highlighting are not implemented. Read-aloud requires an Android text-to-speech engine and a voice for the chosen language.

An Android ZIP backup can be reimported into Android. The library JSON uses Sifr's existing article fields and can be used for interchange. To restore its assets on macOS, extract the ZIP into a folder named with the `.sifrbackup` extension before using the macOS backup importer.

Website access restrictions still apply. Some sites reject embedded browsers; support for browser verification is site-dependent. HTTP links are allowed to support original article URLs; HTTPS is used when the scheme is omitted in the save dialog.

## Licenses

Sifr source: MIT (see the repository license).

- Mozilla Readability 0.6.0: Apache-2.0. Source and license are bundled under `app/src/main/assets`.
- jsoup 1.18.3: MIT. The license is included in the same assets directory.
- Android and Kotlin dependencies retain their respective upstream licenses.

No personal reading library or proprietary font files are bundled in the APK.
