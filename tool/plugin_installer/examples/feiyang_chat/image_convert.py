"""聊天多模态图片预处理：把 HEIC/HEIF 等格式统一转成缩放后的 JPEG。"""
from __future__ import annotations

import os

MAX_DIMENSION = 1280
JPEG_QUALITY = 86


def convert_to_jpeg(input_path: str, output_path: str, max_dim: int = MAX_DIMENSION, quality: int = JPEG_QUALITY) -> tuple[int, int]:
    """将任意 Pillow/pillow-heif 支持的图片（含 HEIC/HEIF）转为 sRGB JPEG。"""
    if not os.path.isfile(input_path):
        raise FileNotFoundError(f"图片文件不存在：{input_path}")
    try:
        import pillow_heif

        pillow_heif.register_heif_opener()
    except Exception as exc:  # pragma: no cover - 仅在没有 HEIC 解码插件时触发
        raise RuntimeError(f"HEIC 解码组件不可用：{exc}") from exc
    from PIL import Image, ImageOps

    with Image.open(input_path) as source:
        try:
            source.seek(0)
        except Exception:
            pass
        source.load()
        image = ImageOps.exif_transpose(source)
        if image.mode in ("RGBA", "LA") or (image.mode == "P" and "transparency" in image.info):
            background = Image.new("RGB", image.size, (255, 255, 255))
            rgba = image.convert("RGBA")
            background.paste(rgba, mask=rgba.split()[-1])
            image = background
        else:
            image = image.convert("RGB")
        longest = max(image.size)
        if longest > max_dim:
            scale = max_dim / float(longest)
            size = (max(1, round(image.width * scale)), max(1, round(image.height * scale)))
            image = image.resize(size, Image.Resampling.LANCZOS)
        os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
        image.save(output_path, "JPEG", quality=quality, optimize=True)
        return image.width, image.height
