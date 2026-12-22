#!/usr/bin/env python3
"""Generate the Windows app icon and installer branding images.

The icon is derived from the same chibi source art as the mascot sprites.
Run from the repository root:

    python tool/gen_app_icon.py
    python tool/gen_app_icon.py --check
"""

from __future__ import annotations

import argparse
import io
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "design" / "png" / "chibi" / "08_Chibi_Wink_Smirk.png"
APP_ICON = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
SMALL_BMP = ROOT / "tool" / "installer" / "assets" / "wizard-small.bmp"
WIZARD_BMP = ROOT / "tool" / "installer" / "assets" / "wizard.bmp"

S = 3
W = 256 * S
ICO_SIZES = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]


def _rounded_mask() -> Image.Image:
    mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, W - 1, W - 1], radius=49 * S, fill=255)
    return mask


def _build_icon() -> Image.Image:
    mask = _rounded_mask()
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    tile = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    td = ImageDraw.Draw(tile)
    for y in range(W):
        t = y / (W - 1)
        td.line(
            [(0, y), (W, y)],
            fill=(int(16 + 10 * t), int(26 + 15 * t), int(36 + 17 * t), 255),
        )
    img.alpha_composite(Image.composite(tile, Image.new("RGBA", (W, W)), mask))

    grid = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid)
    for x in range(14 * S, W, 22 * S):
        gd.line([(x, 0), (x, W)], fill=(64, 89, 110, 80), width=max(1, S // 2))
    for y in range(14 * S, W, 22 * S):
        gd.line([(0, y), (W, y)], fill=(64, 89, 110, 80), width=max(1, S // 2))
    grid.putalpha(Image.composite(grid.getchannel("A"), Image.new("L", (W, W), 0), mask))
    img.alpha_composite(grid)

    band = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(band).rectangle([0, 0, 12 * S, W], fill=(255, 90, 54, 255))
    band.putalpha(Image.composite(band.getchannel("A"), Image.new("L", (W, W), 0), mask))
    img.alpha_composite(band)

    spot = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(spot).ellipse([(42 * S, 62 * S), (236 * S, 244 * S)], fill=(255, 112, 76, 58))
    spot = spot.filter(ImageFilter.GaussianBlur(28 * S))
    spot.putalpha(Image.composite(spot.getchannel("A"), Image.new("L", (W, W), 0), mask))
    img.alpha_composite(spot)

    mascot = Image.open(SOURCE).convert("RGBA")
    mh = 222 * S
    mw = int(mascot.width * mh / mascot.height)
    mascot = mascot.resize((mw, mh), Image.Resampling.LANCZOS)
    mx = (W - mw) // 2 + 8 * S
    my = 26 * S
    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse(
        [(mx + 16 * S, my + mh - 9 * S), (mx + mw - 16 * S, my + mh + 2 * S)],
        fill=(0, 0, 0, 170),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(7 * S))
    img.alpha_composite(shadow)
    img.alpha_composite(mascot, (mx, my))

    img.putalpha(mask)
    ImageDraw.Draw(img).rounded_rectangle(
        [S, S, W - S - 1, W - S - 1],
        radius=48 * S,
        outline=(255, 122, 92, 120),
        width=S,
    )
    return img.resize((256, 256), Image.Resampling.LANCZOS)


def _app_version() -> str:
    pubspec = (ROOT / "pubspec.yaml").read_text(encoding="utf-8")
    match = re.search(r"(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)", pubspec)
    if not match:
        raise SystemExit("pubspec.yaml has no semantic version")
    return match.group(1)


def _load_font(path: Path, size: int):
    try:
        return ImageFont.truetype(str(path), size)
    except OSError:
        return ImageFont.load_default()


def _build_wizard(version: str) -> Image.Image:
    """Build the 164x314 Inno Setup side panel with the mascot artwork."""
    width, height, scale = 164, 314, 3
    w, h = width * scale, height * scale
    img = Image.new("RGB", (w, h), "#0b1016")
    draw = ImageDraw.Draw(img)
    for y in range(h):
        t = y / (h - 1)
        draw.line([(0, y), (w, y)], fill=(int(10 + 9 * t), int(15 + 13 * t), int(21 + 16 * t)))
    for x in range(12 * scale, w, 14 * scale):
        draw.line([(x, 0), (x, h)], fill=(31, 43, 54), width=1)
    for y in range(10 * scale, h, 14 * scale):
        draw.line([(0, y), (w, y)], fill=(27, 38, 49), width=1)
    draw.rectangle([0, 0, 5 * scale, h], fill="#ff5a36")

    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse(
        [(18 * scale, 120 * scale), (150 * scale, 275 * scale)], fill=(255, 90, 54, 48)
    )
    glow = glow.filter(ImageFilter.GaussianBlur(32 * scale))
    img = Image.alpha_composite(img.convert("RGBA"), glow).convert("RGB")
    draw = ImageDraw.Draw(img)

    mono = ROOT / "assets" / "fonts" / "ibm-plex-mono-600.ttf"
    mono_regular = ROOT / "assets" / "fonts" / "ibm-plex-mono-400.ttf"
    chakra = ROOT / "assets" / "fonts" / "chakra-petch-700.ttf"
    chinese = Path(r"C:\Windows\Fonts\msyhbd.ttc")
    if not chinese.exists():
        chinese = Path(r"C:\Windows\Fonts\msyh.ttc")

    def font(path: Path, size: int, fallback: Path = chakra):
        # Fall back to the Latin display font if Microsoft YaHei is unavailable.
        return _load_font(path if path.exists() else fallback, size * scale)

    draw.text((15 * scale, 15 * scale), "// FEIYANG PET", font=font(mono, 6), fill="#ff7a5c")
    draw.text((17 * scale, 33 * scale), "FLY WITH", font=font(chakra, 8), fill="#8fa4b7")
    draw.text((17 * scale, 45 * scale), "FEIYANG", font=font(chakra, 15), fill="#edf4fa")
    draw.text((15 * scale, 70 * scale), "飞扬娘", font=font(chinese, 25), fill="#ffffff")
    draw.text((16 * scale, 101 * scale), "桌面学习搭档 · 安装向导", font=font(chinese, 9), fill="#b9c8d6")

    mascot = Image.open(SOURCE.parent / "01_Chibi_Normal_Stand.png").convert("RGBA")
    mh = 157 * scale
    mw = int(mascot.width * mh / mascot.height)
    mascot = mascot.resize((mw, mh), Image.Resampling.LANCZOS)
    mx = (w - mw) // 2 + 4 * scale
    my = 136 * scale
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse(
        [(mx + 5 * scale, my + mh - 10 * scale), (mx + mw - 5 * scale, my + mh + 3 * scale)],
        fill=(0, 0, 0, 150),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(7 * scale))
    img = Image.alpha_composite(img.convert("RGBA"), shadow).convert("RGB")
    img.paste(mascot, (mx, my), mascot)
    draw = ImageDraw.Draw(img)

    draw.line([(15 * scale, 291 * scale), (148 * scale, 291 * scale)], fill="#344352", width=max(1, scale // 2))
    draw.text((15 * scale, 297 * scale), "WINDOWS DESKTOP", font=font(mono_regular, 6), fill="#8fa4b7")
    draw.text((119 * scale, 297 * scale), f"v{version}", font=font(mono_regular, 6), fill="#ff7a5c")
    return img.resize((width, height), Image.Resampling.LANCZOS)


def _render() -> dict[Path, bytes]:
    icon = _build_icon()
    ico_buf = io.BytesIO()
    icon.save(ico_buf, format="ICO", sizes=ICO_SIZES)

    small = Image.new("RGBA", (58, 58), (11, 16, 22, 255))
    small.alpha_composite(icon.resize((58, 58), Image.Resampling.LANCZOS))
    bmp_buf = io.BytesIO()
    small.convert("RGB").save(bmp_buf, format="BMP")

    wizard_buf = io.BytesIO()
    _build_wizard(_app_version()).save(wizard_buf, format="BMP")
    return {
        APP_ICON: ico_buf.getvalue(),
        SMALL_BMP: bmp_buf.getvalue(),
        WIZARD_BMP: wizard_buf.getvalue(),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Feiyang Pet Windows icons.")
    parser.add_argument("--check", action="store_true", help="Check generated files without writing")
    args = parser.parse_args()

    outputs = _render()
    stale: list[Path] = []
    for path, data in outputs.items():
        if args.check:
            if not path.exists() or path.read_bytes() != data:
                stale.append(path)
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        print(f"wrote {path.relative_to(ROOT)} ({len(data)} bytes)")

    if args.check:
        if stale:
            for path in stale:
                print(f"out of date: {path.relative_to(ROOT)}")
            return 1
        print("app icon and installer branding images are up to date")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
