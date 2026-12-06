# Save to Sifr for Chrome

Save the active page or a right-clicked link directly to the local Sifr app. The extension sends the chosen URL and title to the app's local native messaging bridge.

## Install once

1. From the repository root, build and install Sifr with `./script/build_and_run.sh --install`.
2. Open `chrome://extensions` and enable **Developer mode**.
3. Click **Load unpacked** and choose this `BrowserExtensions/Chrome` folder, or the extracted `Save-to-Sifr-Chrome` ZIP folder.
4. Pin **Save to Sifr** to the Chrome toolbar.

Click the icon, use **Save page/link to Sifr** in the context menu, or press Control-Shift-S on macOS.

## Ready-to-load package

The repository includes [Save-to-Sifr-Chrome-0.2.1.zip](../../downloads/Save-to-Sifr-Chrome-0.2.1.zip). Unzip it before choosing Load unpacked. A ZIP is not a Chrome Web Store package or a signed CRX.

Build the same archive with:

```bash
python3 script/package_chrome_extension.py
```

## Permissions and bridge

- `activeTab` supplies the URL and title of the page you choose to save.
- `contextMenus` adds Save page/link to Sifr to the right-click menu.
- `nativeMessaging` connects to `org.sifrapp.sifr` on this Mac.

The app install script registers the local bridge with Chrome. The extension's manifest contains a public key to keep its ID stable across unpacked installations; it is not a private signing key or an account credential.

If Chrome reports that Sifr could not connect, rerun the app install script and reload the extension. The extension passes the link, so websites that require verification may need Sifr's Download Using Browser flow.
