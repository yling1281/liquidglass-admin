#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
在 CI 里生成 App 图标（不提交二进制）。
只依赖标准库：手写 PNG（zlib + struct），1024x1024 逐像素渲染约 1~2 秒。

图案与网页同一套语言：纯黑底 + 三根白色竖条（强度刻度）。
所有元素都在中心区域，避开 iOS 的圆角裁切。
"""
import json
import os
import struct
import zlib

W = H = 1024
BG = (0x0A, 0x0A, 0x0A)
FG = (0xFF, 0xFF, 0xFF)

# x, top, width, height —— 三根递增的竖条，底边对齐
BOTTOM = 740
BARS = [
    (252, BOTTOM - 200, 120, 200),
    (452, BOTTOM - 320, 120, 320),
    (652, BOTTOM - 440, 120, 440),
]


def render():
    rows = []
    base = bytes(BG) * W
    for y in range(H):
        row = bytearray(base)
        for x, top, w, h in BARS:
            if top <= y < top + h:
                off = x * 3
                row[off:off + w * 3] = bytes(FG) * w
        rows.append(bytes(row))
    return rows


def write_png(path, rows):
    raw = b"".join(b"\x00" + r for r in rows)  # 每行 filter=0

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)  # 8bit RGB
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )
    with open(path, "wb") as f:
        f.write(png)


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(root, "Sources", "Assets.xcassets", "AppIcon.appiconset")
    os.makedirs(out, exist_ok=True)

    write_png(os.path.join(out, "AppIcon1024.png"), render())

    with open(os.path.join(out, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump(
            {
                "images": [
                    {
                        "filename": "AppIcon1024.png",
                        "idiom": "universal",
                        "platform": "ios",
                        "size": "1024x1024",
                    }
                ],
                "info": {"author": "xcode", "version": 1},
            },
            f,
            ensure_ascii=False,
            indent=2,
        )

    # 让 Assets.xcassets 被当成资源目录
    with open(os.path.join(root, "Sources", "Assets.xcassets", "Contents.json"), "w", encoding="utf-8") as f:
        json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)

    size = os.path.getsize(os.path.join(out, "AppIcon1024.png"))
    print("icon written: %d bytes" % size)
    assert size > 2000, "图标文件太小，可能没画上"


if __name__ == "__main__":
    main()
