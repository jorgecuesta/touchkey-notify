"""Generate the package PNG icons with the standard library only.

Design: a green disc (the touch sensor) with a lighter ring, on transparency.
"""
import struct
import sys
import zlib
from pathlib import Path


def png(size: int) -> bytes:
    c = (size - 1) / 2
    rows = []
    for y in range(size):
        row = bytearray([0])
        for x in range(size):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5 / (size / 2)
            if d < 0.55:
                px = (46, 160, 67, 255)
            elif d < 0.70:
                px = (0, 0, 0, 0)
            elif d < 0.90:
                px = (120, 200, 130, 255)
            else:
                px = (0, 0, 0, 0)
            row += bytes(px)
        rows.append(bytes(row))

    def chunk(kind: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b""))


out = Path(sys.argv[1])
for name, size in {"Square44x44Logo.png": 44, "Square150x150Logo.png": 150, "StoreLogo.png": 50}.items():
    (out / name).write_bytes(png(size))
