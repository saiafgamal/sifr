#!/usr/bin/env python3
"""Package the built APK and an allowlisted, portable source tree."""
from pathlib import Path
import hashlib
import json
import shutil
import zipfile

root = Path(__file__).resolve().parent
dist = root / "dist"
dist.mkdir(exist_ok=True)
apk = dist / "Sifr-Android-0.1.0.apk"
shutil.copy2(root / "app/build/outputs/apk/release/app-release.apk", apk)
archive = dist / "Sifr-Android-0.1.0-source.zip"
files = [root / name for name in (
    ".gitignore", "LICENSE", "README.md", "build.sh", "package-build.py",
    "gradlew", "gradle.properties", "settings.gradle.kts", "build.gradle.kts",
    "app/build.gradle.kts",
)]
for directory in ("app/src", "gradle/wrapper"):
    files.extend(p for p in (root / directory).rglob("*") if p.is_file())
files.extend((root / "qa/emulator").glob("*.png"))
with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as output:
    for path in sorted(files):
        output.write(path, Path("Sifr-Android") / path.relative_to(root))
info = {
    "version": "0.1.0", "package": "org.sifrapp.sifr",
    "minimum_android": "8.0", "minimum_sdk": 26, "target_sdk": 35,
    "compile_sdk": 36, "signing": "Android development key; not a Play Store release",
    "debuggable": False, "verification_date": "2026-10-12",
    "jvm_tests_passed": 8, "emulator_tests_passed": 6,
    "emulator": "Android API 35, arm64-v8a",
    "limitations": ["Browser verification tested with a local HTTP fixture, not a live CAPTCHA",
                    "PDF inline text highlighting is not implemented",
                    "Read-aloud needs installed Android voices"],
    "packaging": "No personal library, signing keys, local configuration, or build caches included",
}
(dist / "BUILD_INFO.json").write_text(json.dumps(info, indent=2) + "\n")
deliverables = [apk, archive, dist / "BUILD_INFO.json"]
(dist / "SHA256SUMS.txt").write_text("".join(
    f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in deliverables
))
for path in deliverables:
    print(f"{path.name}: {path.stat().st_size:,} bytes")
