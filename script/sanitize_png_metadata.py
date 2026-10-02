#!/usr/bin/env python3
"""Remove descriptive PNG metadata without decoding or changing image pixels."""

from pathlib import Path
import struct
import sys

REMOVED_CHUNKS = {b"eXIf", b"tEXt", b"zTXt", b"iTXt", b"tIME"}
SIGNATURE = b"\x89PNG\r\n\x1a\n"


def sanitize(path):
    data = path.read_bytes()
    if not data.startswith(SIGNATURE):
        raise ValueError(f"Not a PNG: {path.name}")
    output = bytearray(SIGNATURE)
    position = len(SIGNATURE)
    removed = []
    while position < len(data):
        length = struct.unpack(">I", data[position:position + 4])[0]
        end = position + 12 + length
        if end > len(data):
            raise ValueError(f"Truncated PNG: {path.name}")
        kind = data[position + 4:position + 8]
        if kind in REMOVED_CHUNKS:
            removed.append(kind.decode("ascii"))
        else:
            output.extend(data[position:end])
        position = end
    if removed:
        path.write_bytes(output)
    print(f"{path.name}: removed {', '.join(removed) if removed else 'no metadata'}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit("usage: sanitize_png_metadata.py FILE.png [FILE.png ...]")
    for argument in sys.argv[1:]:
        sanitize(Path(argument))
