#!/usr/bin/env python3
"""Build a deterministic Chrome extension ZIP from an explicit file allowlist."""

import hashlib
import json
from pathlib import Path
import zipfile


def main():
    root = Path(__file__).resolve().parent.parent
    source = root / "BrowserExtensions" / "Chrome"
    manifest = json.loads((source / "manifest.json").read_text())
    files = ["manifest.json", "background.js", "README.md"]
    icons = set(manifest["icons"].values()) | set(manifest["action"]["default_icon"].values())
    files.extend(sorted(icons))
    destination = root / "downloads" / f"Save-to-Sifr-Chrome-{manifest['version']}.zip"
    destination.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(destination, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for name in files:
            path = source / name
            if path.is_symlink() or not path.is_file() or not path.resolve().is_relative_to(source.resolve()):
                raise ValueError(f"Invalid extension file: {name}")
            info = zipfile.ZipInfo("Save-to-Sifr-Chrome/" + name, date_time=(2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            archive.writestr(info, path.read_bytes())
    digest = hashlib.sha256(destination.read_bytes()).hexdigest()
    print(f"Created {destination.name} ({destination.stat().st_size} bytes)")
    print(f"SHA-256: {digest}")


if __name__ == "__main__":
    main()
