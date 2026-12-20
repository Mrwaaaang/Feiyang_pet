#!/usr/bin/env python3
"""
Feiyang_pet PDF CamScanner Watermark Remover Worker.

Adapted from crabfeather/CSMarkRemover (MIT License) for batch-removing
CamScanner watermarks on single PDFs, multiple PDFs, or folders without
overwriting original files. Emits NDJSON progress lines on stdout.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path
from typing import Iterable


_CS_STANDALONE_RE = re.compile(r"(?:^|[\s_\-/])cs(?:$|[\s_\-/])", re.IGNORECASE)


def is_camscanner_annotation(content: str, title: str = "") -> bool:
    """Strictly match CamScanner watermark annotations without false positives."""
    combined = f"{content} {title}".strip().lower()
    if not combined:
        return False
    if "camscanner" in combined or "扫描全能王" in combined or "intsig" in combined:
        return True
    return _CS_STANDALONE_RE.search(combined) is not None


def emit(payload: dict) -> None:
    """Write a single NDJSON event line to stdout and flush immediately."""
    print(json.dumps(payload, ensure_ascii=False), flush=True)


def collect_pdfs(inputs: Iterable[str]) -> list[Path]:
    """Collect unique PDF files from a mix of file and directory paths."""
    seen: set[Path] = set()
    pdfs: list[Path] = []
    for raw in inputs:
        p = Path(raw).expanduser()
        if not p.exists():
            continue
        if p.is_file():
            if p.suffix.lower() == ".pdf":
                resolved = p.resolve()
                if resolved not in seen:
                    seen.add(resolved)
                    pdfs.append(resolved)
        elif p.is_dir():
            for child in sorted(p.iterdir()):
                if child.is_file() and child.suffix.lower() == ".pdf":
                    # Avoid reprocessing already-cleaned files in nested runs.
                    if child.stem.endswith("_clean"):
                        continue
                    resolved = child.resolve()
                    if resolved not in seen:
                        seen.add(resolved)
                        pdfs.append(resolved)
    return pdfs


def resolve_output_path(
    src: Path, output_dir: Path | None, suffix: str = "_clean"
) -> Path:
    """Compute a non-overwriting output path for a given source PDF."""
    target_dir = output_dir if output_dir is not None else (src.parent / "cleaned")
    target_dir.mkdir(parents=True, exist_ok=True)
    candidate = target_dir / f"{src.stem}{suffix}.pdf"
    if candidate.resolve() == src.resolve():
        candidate = target_dir / f"{src.stem}{suffix}_out.pdf"
    return candidate


def remove_camscanner_watermark(src: Path, dst: Path) -> tuple[bool, str]:
    """
    Remove CamScanner watermark layers/elements from a PDF using PyMuPDF (fitz).

    Returns (success, message).
    """
    try:
        import pymupdf as fitz  # PyMuPDF 1.24+
    except ImportError as exc:
        return False, f"缺少 PyMuPDF 依赖: {exc}"

    doc = None
    try:
        doc = fitz.open(str(src))
        if doc.needs_pass:
            return False, "PDF 已加密，跳过处理"

        removed_count = 0
        for page in doc:
            # 1. Remove annotations / links commonly injected by CamScanner.
            for annot in list(page.annots() or []):
                info = annot.info or {}
                if is_camscanner_annotation(
                    str(info.get("content", "")),
                    str(info.get("title", "")),
                ):
                    page.delete_annot(annot)
                    removed_count += 1

            for link in list(page.get_links() or []):
                uri = str(link.get("uri", "")).lower()
                if "camscanner" in uri or "intsig" in uri:
                    page.delete_link(link)
                    removed_count += 1

            # 2. Remove watermark text blocks (redaction / clean) if present.
            for block in page.get_text("blocks"):
                text = str(block[4]).lower()
                if (
                    "scanned by camscanner" in text
                    or "camscanner" in text
                    or "扫描全能王" in text
                ):
                    rect = fitz.Rect(block[:4])
                    page.add_redact_annot(rect, fill=(1, 1, 1))
                    removed_count += 1
            if removed_count > 0:
                page.apply_redactions(images=fitz.PDF_REDACT_IMAGE_NONE)

            # 3. Remove trailing small watermark XObject images or signature overlays.
            images = page.get_images(full=True)
            if len(images) > 1:
                page_rect = page.rect
                for img in images:
                    xref = img[0]
                    rects = page.get_image_rects(xref)
                    for r in rects:
                        # CamScanner watermarks are typically placed in the bottom strip
                        # or cover a small corner banner relative to the full page scan.
                        is_bottom_banner = (
                            r.y0 >= page_rect.height * 0.85
                            and r.height <= page_rect.height * 0.15
                        )
                        if is_bottom_banner:
                            page.delete_image(xref)
                            removed_count += 1
                            break

        doc.save(str(dst), garbage=4, deflate=True)
        return True, f"已清理 {removed_count} 处水印元素"
    except Exception as exc:  # noqa: BLE001
        return False, str(exc)
    finally:
        if doc is not None:
            doc.close()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Feiyang_pet CamScanner PDF watermark remover worker."
    )
    parser.add_argument(
        "--input",
        "-i",
        action="append",
        required=True,
        help="Input PDF file or folder path (repeatable).",
    )
    parser.add_argument(
        "--output-dir",
        "-o",
        default=None,
        help="Optional unified output directory. Defaults to <parent>/cleaned.",
    )
    parser.add_argument(
        "--suffix",
        default="_clean",
        help="Output filename suffix (default: _clean).",
    )
    args = parser.parse_args(argv)

    pdfs = collect_pdfs(args.input)
    if not pdfs:
        emit({"event": "start", "total": 0})
        emit(
            {
                "event": "done",
                "success": 0,
                "skipped": 0,
                "errors": 0,
                "output_dirs": [],
            }
        )
        return 0

    output_dir = Path(args.output_dir).expanduser().resolve() if args.output_dir else None
    emit({"event": "start", "total": len(pdfs)})

    success = 0
    skipped = 0
    errors = 0
    output_dirs: list[str] = []
    seen_dirs: set[str] = set()

    for idx, src in enumerate(pdfs, start=1):
        dst = resolve_output_path(src, output_dir, suffix=args.suffix)
        ok, msg = remove_camscanner_watermark(src, dst)
        if ok:
            success += 1
            status = "ok"
            out_dir_str = str(dst.parent)
            if out_dir_str not in seen_dirs:
                seen_dirs.add(out_dir_str)
                output_dirs.append(out_dir_str)
        elif "加密" in msg:
            skipped += 1
            status = "skipped"
        else:
            errors += 1
            status = "error"

        emit(
            {
                "event": "progress",
                "current": idx,
                "total": len(pdfs),
                "file": src.name,
                "output": str(dst) if ok else "",
                "status": status,
                "message": msg,
            }
        )

    emit(
        {
            "event": "done",
            "success": success,
            "skipped": skipped,
            "errors": errors,
            "output_dirs": output_dirs,
        }
    )
    return 0 if errors == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
