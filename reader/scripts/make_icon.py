#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
在 CI 里生成 App 图标（不提交二进制）。
纯标准库手写 PNG：黑底 + 白色文字行，像一页纸上排好的正文。
所有元素都在安全区内，避开 iOS 的圆角裁切。
"""
import json
import os
import struct
import zlib

W = H = 1024
BG = (0x0A, 0x0A, 0x0A)
FG = (0xFF, 0xFF, 0xFF)
RULE = (0x4A, 0x4A, 0x4A)

# (x0, x1, y0, y1, color)
SHAPES = []
# 左侧的版心细线
SHAPES.append((228, 232, 300, 748, RULE))
# 标题一行（粗、短）
SHAPES.append((280, 620, 300, 344, FG))
# 正文若干行，长度参差
BODY = [(280, 784), (280, 740), (280, 784), (280, 700), (280, 784), (280, 640), (280, 420)]
y = 404
for x0, x1 in BODY:
    SHAPES.append((x0, x1, y, y + 24, FG))
    y += 56


def render():
    rows = []
    base = bytes(BG) * W
    for yy in range(H):
        row = bytearray(base)
        for x0, x1, y0, y1, color in SHAPES:
            if y0 <= yy < y1:
                row[x0 * 3:x1 * 3] = bytes(color) * (x1 - x0)
        rows.append(bytes(row))
    return rows


def write_png(path, rows):
    raw = b"".join(b"\x00" + r for r in rows)

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)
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
    assets = os.path.join(root, "Sources", "Assets.xcassets")
    out = os.path.join(assets, "AppIcon.appiconset")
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

    with open(os.path.join(assets, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)

    # 同一张图再导一份成 imageset，给「关于」页用（App 图标本身不能按名字加载）
    logo = os.path.join(assets, "Logo.imageset")
    os.makedirs(logo, exist_ok=True)
    write_png(os.path.join(logo, "Logo.png"), render())
    with open(os.path.join(logo, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump(
            {
                "images": [
                    {"filename": "Logo.png", "idiom": "universal", "scale": "1x"},
                    {"idiom": "universal", "scale": "2x"},
                    {"idiom": "universal", "scale": "3x"},
                ],
                "info": {"author": "xcode", "version": 1},
            },
            f,
            ensure_ascii=False,
            indent=2,
        )

    size = os.path.getsize(os.path.join(out, "AppIcon1024.png"))
    print("icon written: %d bytes" % size)
    assert size > 2000, "图标文件太小，可能没画上"


if __name__ == "__main__":
    main()
