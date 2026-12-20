#!/usr/bin/env python3
"""Generate head-only multi-resolution Windows .ico icons from chibi mascot art.

Usage:
    python tool/gen_icon.py           # regenerate app_icon.ico and tray.ico
    python tool/gen_icon.py --check   # verify icon files exist and are valid
"""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "design" / "png" / "chibi" / "08_Chibi_Wink_Smirk.png"
APP_ICON_OUT = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
TRAY_ICON_OUT = ROOT / "assets" / "icon" / "tray.ico"

APP_SIZES = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
TRAY_SIZES = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64)]


def add_light_rim(img: Image.Image, width: int = 2) -> Image.Image:
    """Add a subtle light outer rim so dark hair/accents stay readable on dark bars."""
    alpha = img.getchannel("A")
    dilated = alpha.filter(ImageFilter.MaxFilter(width * 2 + 1))
    ring = ImageChops.subtract(dilated, alpha)
    rim = Image.new("RGBA", img.size, (242, 241, 236, 0))
    rim.putalpha(ring.point(lambda p: int(p * 0.55)))
    return Image.alpha_composite(rim, img)


def crop_head_square(src: Path, canvas_size: int = 512) -> Image.Image:
    img = Image.open(src).convert("RGBA")
    bbox = img.getchannel("A").getbbox() or (0, 0, img.width, img.height)
    left, top, right, bottom = bbox
    content_h = bottom - top

    # Keep only the chibi head & hair/accessories (top ~56% of full-body height)
    # so the icon reads boldly in taskbars and trays without torso clutter.
    head_bottom = top + int(content_h * 0.56)
    head = img.crop((left, top, right, head_bottom))

    # Trim any trailing transparent rows inside the cropped head region.
    head_bbox = head.getchannel("A").getbbox()
    if head_bbox:
        head = head.crop(head_bbox)

    # Fit inside a square canvas with comfortable padding.
    pad = max(1, int(canvas_size * 0.06))
    inner = canvas_size - pad * 2
    scale = min(inner / head.width, inner / head.height)
    new_w = max(1, round(head.width * scale))
    new_h = max(1, round(head.height * scale))
    resized = head.resize((new_w, new_h), Image.Resampling.LANCZOS)
    outlined = add_light_rim(resized, width=max(2, round(canvas_size / 140)))

    canvas = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    ox = (canvas_size - new_w) // 2
    oy = (canvas_size - new_h) // 2
    canvas.paste(outlined, (ox, oy), outlined)
    return canvas


def save_ico(master: Image.Image, out_path: Path, sizes: list[tuple[int, int]]) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    frames = [
        master.resize(sz, Image.Resampling.LANCZOS)
        for sz in sorted(sizes, key=lambda s: s[0])
    ]
    base = frames[-1]
    base.save(
        out_path,
        format="ICO",
        sizes=sorted(sizes, key=lambda s: s[0]),
        append_images=frames[:-1],
    )


def check() -> int:
    ok = True
    for path, expected in ((APP_ICON_OUT, APP_SIZES), (TRAY_ICON_OUT, TRAY_SIZES)):
        if not path.exists():
            print(f"MISSING {path}")
            ok = False
            continue
        with Image.open(path) as im:
            sizes = sorted(im.info.get("sizes") or [im.size])
            print(f"{path.relative_to(ROOT)}: sizes={sizes} bytes={path.stat().st_size}")
            for req in expected:
                if req not in sizes:
                    print(f"  WARN missing size {req}")
    return 0 if ok else 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Verify generated icons.")
    args = parser.parse_args()
    if args.check:
        return check()

    if not SOURCE.exists():
        raise FileNotFoundError(f"Source image not found: {SOURCE}")

    master = crop_head_square(SOURCE, canvas_size=512)
    save_ico(master, APP_ICON_OUT, APP_SIZES)
    save_ico(master, TRAY_ICON_OUT, TRAY_SIZES)
    return check()


if __name__ == "__main__":
    raise SystemExit(main())
