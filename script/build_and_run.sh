#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="Sifr"
BUNDLE_ID="org.sifrapp.Sifr"
MIN_SYSTEM_VERSION="14.0"

if [[ -d "/Applications/Xcode-beta.app/Contents/Developer" ]]; then
  export DEVELOPER_DIR="/Applications/Xcode-beta.app/Contents/Developer"
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_HELPERS="$APP_CONTENTS/Helpers"
APP_PLUGINS="$APP_CONTENTS/PlugIns"
SHARE_APPEX="$APP_PLUGINS/SifrShareExtension.appex"
SHARE_CONTENTS="$SHARE_APPEX/Contents"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"

if [[ "$MODE" != "--build-only" && "$MODE" != "build-only" && "$MODE" != "--test" && "$MODE" != "test" ]]; then
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
fi

# Newer macOS SDKs declare SwiftUI's property wrappers as macros whose plugin
# ships only with Xcode. When the toolchain cannot compile SwiftUI state
# against the default SDK (the Command Line Tools alone), build against the
# newest installed SDK it can.
sdk_compiles_swiftui() {
  printf 'import SwiftUI\nstruct Probe: View { @State private var on = false; var body: some View { Toggle("", isOn: $on) } }\n' \
    | xcrun swiftc -typecheck -sdk "$1" -target "$(uname -m)-apple-macos$MIN_SYSTEM_VERSION" - >/dev/null 2>&1
}
if [[ -z "${SDKROOT:-}" ]]; then
  DEFAULT_SDK="$(cd "$(xcrun --sdk macosx --show-sdk-path)" && pwd -P)"
  if ! sdk_compiles_swiftui "$DEFAULT_SDK"; then
    FALLBACK_SDK=""
    while IFS= read -r candidate; do
      [[ -L "$candidate" || "$candidate" == "$DEFAULT_SDK" ]] && continue
      if sdk_compiles_swiftui "$candidate"; then FALLBACK_SDK="$candidate"; break; fi
    done < <(ls -d "$(dirname "$DEFAULT_SDK")"/MacOSX[0-9]*.sdk 2>/dev/null | sort -rV)
    if [[ -z "$FALLBACK_SDK" ]]; then
      echo "This toolchain cannot compile SwiftUI against $DEFAULT_SDK. Its macro plugin ships only with Xcode: install Xcode, or an older macOS SDK." >&2
      exit 1
    fi
    echo "Using $FALLBACK_SDK: this toolchain cannot compile SwiftUI against $DEFAULT_SDK"
    export SDKROOT="$FALLBACK_SDK"
  fi
fi

cd "$ROOT_DIR"
if [[ "$MODE" == "--test" || "$MODE" == "test" ]]; then
  # Without Xcode the build only sometimes finds the Swift Testing macro
  # plugin on its own, so name its directory whenever the toolchain has one.
  TEST_FLAGS=()
  TESTING_PLUGINS="$(dirname "$(xcrun --find swiftc)")/../lib/swift/host/plugins/testing"
  if [[ -d "$TESTING_PLUGINS" ]]; then
    TEST_FLAGS=(-Xswiftc -plugin-path -Xswiftc "$TESTING_PLUGINS")
  fi
  exec xcrun swift test ${TEST_FLAGS[@]+"${TEST_FLAGS[@]}"}
fi
xcrun swift build
BUILD_BINARY="$(xcrun swift build --show-bin-path)/$APP_NAME"
HOST_BINARY="$(xcrun swift build --show-bin-path)/SifrNativeHost"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES" "$APP_HELPERS" "$SHARE_CONTENTS/MacOS"
cp "$BUILD_BINARY" "$APP_BINARY"
cp "$HOST_BINARY" "$APP_HELPERS/SifrNativeHost"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_RESOURCES/AppIcon.icns"
chmod +x "$APP_BINARY"
chmod +x "$APP_HELPERS/SifrNativeHost"

xcrun swiftc \
  -application-extension \
  -parse-as-library \
  -emit-executable \
  -module-name SifrShareExtension \
  "$ROOT_DIR/Sources/SifrShareExtension/ShareViewController.swift" \
  -o "$SHARE_CONTENTS/MacOS/SifrShareExtension" \
  -framework AppKit \
  -framework UniformTypeIdentifiers \
  -Xlinker -e -Xlinker _NSExtensionMain
cp "$ROOT_DIR/Resources/SifrShareExtension-Info.plist" "$SHARE_CONTENTS/Info.plist"
chmod +x "$SHARE_CONTENTS/MacOS/SifrShareExtension"

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>$APP_NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>Sifr</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.5.5</string>
  <key>CFBundleVersion</key><string>21</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_SYSTEM_VERSION</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>org.sifrapp.Sifr.save</string>
      <key>CFBundleURLSchemes</key><array><string>sifr</string></array>
      <key>CFBundleTypeRole</key><string>Viewer</string>
    </dict>
  </array>
  <key>NSServices</key>
  <array>
    <dict>
      <key>NSMenuItem</key><dict><key>default</key><string>Save to Sifr</string></dict>
      <key>NSMessage</key><string>saveToSifr</string>
      <key>NSPortName</key><string>Sifr</string>
      <key>NSSendTypes</key>
      <array><string>public.url</string><string>public.utf8-plain-text</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST

/usr/bin/codesign --force --sign - --identifier "$BUNDLE_ID.NativeHost" "$APP_HELPERS/SifrNativeHost"
/usr/bin/codesign --force --sign - \
  --identifier "$BUNDLE_ID.ShareExtension" \
  --entitlements "$ROOT_DIR/Resources/SifrShareExtension.entitlements" \
  "$SHARE_APPEX"
/usr/bin/codesign --force --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"

open_app() { /usr/bin/open -n "$APP_BUNDLE"; }

case "$MODE" in
  --build-only|build-only) echo "Built $APP_BUNDLE" ;;
  run) open_app ;;
  --debug|debug) lldb -- "$APP_BINARY" ;;
  --logs|logs) open_app; /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\"" ;;
  --telemetry|telemetry) open_app; /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\"" ;;
  --verify|verify) open_app; sleep 1; pgrep -x "$APP_NAME" >/dev/null; echo "$APP_NAME is running from $APP_BUNDLE" ;;
  --install|install)
    /usr/bin/ditto "$APP_BUNDLE" "/Applications/$APP_NAME.app"
    NATIVE_HOST_DIR="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts"
    mkdir -p "$NATIVE_HOST_DIR"
    cat >"$NATIVE_HOST_DIR/org.sifrapp.sifr.json" <<HOST_MANIFEST
{
  "name": "org.sifrapp.sifr",
  "description": "Local bridge from Chrome to Sifr",
  "path": "/Applications/Sifr.app/Contents/Helpers/SifrNativeHost",
  "type": "stdio",
  "allowed_origins": ["chrome-extension://laknhpflacocakidinjenfaogghpidcg/"]
}
HOST_MANIFEST
    chmod 644 "$NATIVE_HOST_DIR/org.sifrapp.sifr.json"
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/$APP_NAME.app"
    /usr/bin/open -n "/Applications/$APP_NAME.app"
    ;;
  *) echo "usage: $0 [run|--build-only|--test|--debug|--logs|--telemetry|--verify|--install]" >&2; exit 2 ;;
esac
