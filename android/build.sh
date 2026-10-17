#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

if [[ -z "${JAVA_HOME:-}" && -d /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home ]]; then
  export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
fi
if [[ -z "${ANDROID_HOME:-}" ]]; then
  if [[ -d "$HOME/Library/Android/sdk" ]]; then
    export ANDROID_HOME="$HOME/Library/Android/sdk"
  elif [[ -d /opt/homebrew/share/android-commandlinetools/platforms ]]; then
    export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools
  fi
fi

./gradlew :app:assembleRelease :app:testDebugUnitTest --console=plain "$@"
echo "APK: app/build/outputs/apk/release/app-release.apk"
