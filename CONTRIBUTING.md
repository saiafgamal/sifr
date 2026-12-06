# Contributing

Use a Mac with an Xcode toolchain providing Swift 6.2 or later. Build with `./script/build_and_run.sh --build-only`, and run `./script/build_and_run.sh --test` before submitting a change. The parts of the app that move through fixed states are listed in [docs/state-machines.md](docs/state-machines.md); change those through their types.

Keep changes focused, preserve native macOS behavior, and check Arabic RTL and English LTR reading when changing the reader. Saved annotations should update without reloading the document or shifting its scroll position. Verify theme and font changes in the rendered app.

Use synthetic fixtures for tests. Do not commit real libraries, browser sessions, downloaded articles, credentials, private notes, backups, or local absolute home paths. Check screenshots for sidebar tags, annotations, account details, and identifying image metadata before adding them.

The Chrome extension and app must use the same native host name. Its public manifest key fixes the extension ID used by the install script. If you change that identity, update the permitted native-host origin together and verify the complete save flow.

To package the extension, run `python3 script/package_chrome_extension.py`. The script includes only the manifest, background script, extension guide, and the manifest's referenced icons.
