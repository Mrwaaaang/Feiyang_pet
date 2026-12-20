#!/usr/bin/env python3
r"""把飞扬娘 Release 与图吧工具资源包发布为签名清单 + zip 文件。

在构建机/服务器上使用（需要 Python 3 与 cryptography）：

  python publish_release.py \
    --release-dir ..\build\release\FeiyangPet \
    --tubatu-dir ..\.tools\tuba\extracted\{app} \
    --data-dir data \
    --private-key ..\.tools\update-keys\ed25519_private.key \
    --key-id feiyang-local-v1 \
    --notes-file notes.txt

可选 --update-only 只发布应用热更新包，--dlc-only 只重建 DLC 资源包。
私钥必须保密；客户端只内置对应 Ed25519 公钥。
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import sys
import time
import zipfile
from pathlib import Path
from typing import Any

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

EXCLUDED_UPDATE_TOPS = {"tools", "dlc"}


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def load_private_key(path: Path) -> Ed25519PrivateKey:
    raw = base64.b64decode(path.read_text(encoding="utf-8").strip())
    if len(raw) == 64:
        raw = raw[:32]
    if len(raw) != 32:
        raise SystemExit("私钥文件应为 base64 的 32 字节 Ed25519 raw seed。")
    return Ed25519PrivateKey.from_private_bytes(raw)


def sign_envelope(payload: dict[str, Any], key: Ed25519PrivateKey, key_id: str) -> dict[str, Any]:
    raw = json.dumps(
        payload,
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")
    signature = key.sign(raw)
    return {
        "schema": 1,
        "keyId": key_id,
        "payload": base64.b64encode(raw).decode("ascii"),
        "signature": base64.b64encode(signature).decode("ascii"),
    }


def write_envelope(path: Path, payload: dict[str, Any], key: Ed25519PrivateKey, key_id: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    envelope = sign_envelope(payload, key, key_id)
    path.write_text(
        json.dumps(envelope, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def read_notes(path: Path | None) -> list[str]:
    if path is None:
        return []
    notes: list[str] = []
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        text = line.strip()
        if not text:
            continue
        if text[0] in "-*•":
            text = text[1:].strip()
        if text:
            notes.append(text)
    return notes


def build_hotupdate_zip(release_dir: Path, output: Path) -> dict[str, Any]:
    if not release_dir.is_dir():
        raise SystemExit(f"Release 目录不存在：{release_dir}")
    version_file = release_dir / "version.json"
    if not version_file.is_file():
        raise SystemExit(f"Release 目录缺少 version.json：{version_file}")
    version_info = json.loads(version_file.read_text(encoding="utf-8"))
    if not version_info.get("version") or not isinstance(version_info.get("build"), int):
        raise SystemExit("version.json 缺少 version 或 build。")
    for required in ("feiyang_pet.exe", "data/app.so"):
        if not (release_dir / required).is_file():
            raise SystemExit(f"Release 目录缺少必要文件：{required}")

    output.parent.mkdir(parents=True, exist_ok=True)
    temp = output.with_suffix(output.suffix + ".part")
    count = 0
    with zipfile.ZipFile(temp, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for file in sorted(release_dir.rglob("*")):
            if not file.is_file():
                continue
            rel = file.relative_to(release_dir)
            parts = rel.parts
            if not parts:
                continue
            if parts[0] in EXCLUDED_UPDATE_TOPS:
                continue
            name = file.name.lower()
            if name.startswith("unins") or name.startswith("unins0") or name.endswith(".log"):
                continue
            zf.write(file, rel.as_posix())
            count += 1
    os.replace(temp, output)
    return {
        "version": str(version_info["version"]),
        "build": int(version_info["build"]),
        "fileCount": count,
        "size": output.stat().st_size,
        "sha256": sha256_file(output),
    }


def build_dlc_catalog(
    specs: dict[str, Any],
    tubatu_dir: Path,
    data_dir: Path,
    key: Ed25519PrivateKey,
    key_id: str,
) -> dict[str, Any]:
    tools_root = (tubatu_dir / "tools").resolve()
    if not tools_root.is_dir():
        raise SystemExit(
            f"找不到图吧工具目录：{tools_root}\n"
            "请把 --tubatu-dir 指向解压后的图吧工具箱根目录（其下应有 tools 文件夹）。"
        )
    dlc_out = data_dir / "files" / "dlc"
    dlc_out.mkdir(parents=True, exist_ok=True)
    packs_public: list[dict[str, Any]] = []
    summary: list[tuple[str, int, int, str]] = []
    for spec in specs.get("packs", []):
        pack_id = spec["id"]
        version = spec["version"]
        folders = spec.get("folders", [])
        tools = spec.get("tools", [])
        if not folders or not tools:
            raise SystemExit(f"资源包 {pack_id} 缺少 folders 或 tools。")
        for folder in folders:
            folder_path = (tools_root / folder).resolve()
            try:
                folder_path.relative_to(tools_root)
            except ValueError as exc:
                raise SystemExit(f"资源包 {pack_id} 的目录越界：{folder}") from exc
            if not folder_path.is_dir():
                raise SystemExit(f"资源包 {pack_id} 缺少目录：{folder_path}")
        for tool in tools:
            exe = (tools_root / str(tool["executable"])).resolve()
            try:
                exe.relative_to(tools_root)
            except ValueError as exc:
                raise SystemExit(f"资源包 {pack_id} 的工具路径越界：{tool['executable']}") from exc
            if not exe.is_file():
                raise SystemExit(f"资源包 {pack_id} 缺少工具可执行文件：{exe}")

        archive_name = f"{pack_id}-{version}.zip"
        archive_path = dlc_out / archive_name
        temp = archive_path.with_suffix(archive_path.suffix + ".part")
        file_count = 0
        with zipfile.ZipFile(temp, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
            for folder in folders:
                folder_path = tools_root / folder
                for file in sorted(folder_path.rglob("*")):
                    if not file.is_file():
                        continue
                    arcname = file.relative_to(tools_root).as_posix()
                    zf.write(file, arcname)
                    file_count += 1
        os.replace(temp, archive_path)
        size = archive_path.stat().st_size
        digest = sha256_file(archive_path)
        packs_public.append(
            {
                "id": pack_id,
                "name": spec["name"],
                "version": version,
                "category": spec["category"],
                "description": spec.get("description", ""),
                "size": size,
                "sha256": digest,
                "url": f"/files/dlc/{archive_name}",
                "tools": [
                    {
                        "toolId": tool["toolId"],
                        "name": tool["name"],
                        "executable": str(tool["executable"]).replace("\\", "/"),
                    }
                    for tool in tools
                ],
            }
        )
        summary.append((pack_id, file_count, size, digest))
        print(
            f"  DLC {pack_id:<14} {version}  {file_count:>3} files  "
            f"{size / 1048576:6.1f} MB  {digest[:12]}…"
        )
    payload = {
        "schema": 1,
        "catalogVersion": str(specs.get("catalogVersion", "2026.08")),
        "source": str(specs.get("source", "")),
        "packs": packs_public,
    }
    write_envelope(data_dir / "dlc" / "catalog.json", payload, key, key_id)
    return payload


def build_chat_packs(
    specs: dict[str, Any],
    assets_dir: Path,
    models_out: Path,
    key: Ed25519PrivateKey,
    key_id: str,
) -> tuple[list[dict[str, Any]], str]:
    """把 llama.cpp 运行时 + GGUF 模型打成自包含聊天 DLC zip，输出到模型目录。

    聊天 DLC 体积可达数 GB，存放在服务器配置的 model_dir（本机 Z 盘共享目录），
    清单 URL 使用 `/models/<file>`。GGUF 已量化压缩，使用 ZIP_STORED 直接存储。
    """
    models_out.mkdir(parents=True, exist_ok=True)
    public_packs: list[dict[str, Any]] = []
    for spec in specs.get("packs", []):
        pack_id = str(spec["id"])
        version = str(spec["version"])
        chat = dict(spec["chat"])
        runtime_specs = list(spec.get("runtimes") or specs.get("defaultRuntimes") or [])
        if not runtime_specs:
            # 旧格式兼容：单一 runtimeSourceDir → runtime/<相对路径>。
            legacy_dir = specs.get("runtimeSourceDir", "runtime")
            runtime_specs = [
                {
                    "id": "",
                    "arch": "x64",
                    "backend": "cpu",
                    "dir": legacy_dir,
                    "label": "x64 CPU",
                }
            ]
        public_runtimes: list[dict[str, Any]] = []
        for runtime in runtime_specs:
            rid = str(runtime.get("id", "")).strip()
            run_dir = assets_dir / str(runtime.get("dir", f"runtime/{rid}"))
            if not run_dir.is_dir():
                raise SystemExit(f"聊天运行时目录不存在：{run_dir}")
            if not (run_dir / "llama-server.exe").is_file():
                raise SystemExit(f"聊天运行时目录缺少 llama-server.exe：{run_dir}")
            server_exe = f"runtime/{rid}/llama-server.exe" if rid else "runtime/llama-server.exe"
            public_runtimes.append(
                {
                    "id": rid or "x64-cpu",
                    "arch": str(runtime.get("arch", "x64")),
                    "backend": str(runtime.get("backend", "cpu")),
                    "label": str(
                        runtime.get("label")
                        or f"{runtime.get('arch', 'x64')} {runtime.get('backend', 'cpu')}"
                    ),
                    "serverExe": server_exe,
                }
            )
        chat["runtimes"] = public_runtimes
        archive_name = f"{pack_id}-{version}.zip"
        archive_path = models_out / archive_name
        temp = archive_path.with_suffix(archive_path.suffix + ".part")
        print(f"  聊天 DLC {pack_id} {version}：压缩运行时与模型（可能需要几分钟）…")
        runtime_files = 0
        with zipfile.ZipFile(
            temp, "w", zipfile.ZIP_DEFLATED, compresslevel=6, allowZip64=True
        ) as zf:
            for runtime, public_runtime in zip(runtime_specs, public_runtimes):
                rid = str(runtime.get("id", "")).strip()
                run_dir = assets_dir / str(runtime.get("dir", f"runtime/{rid}"))
                for file in sorted(run_dir.rglob("*")):
                    if not file.is_file():
                        continue
                    rel = file.relative_to(run_dir).as_posix()
                    arcname = f"runtime/{rid}/{rel}" if rid else f"runtime/{rel}"
                    zf.write(file, arcname, compress_type=zipfile.ZIP_DEFLATED)
                    runtime_files += 1
            for item in spec.get("files", []):
                source = assets_dir / str(item["source"])
                archive_path_in_zip = str(item["archivePath"]).replace("\\", "/")
                if not source.is_file():
                    raise SystemExit(f"聊天模型资源缺失：{source}")
                if archive_path_in_zip.lower().endswith(".gguf"):
                    zf.write(source, archive_path_in_zip, compress_type=zipfile.ZIP_STORED)
                else:
                    zf.write(source, archive_path_in_zip, compress_type=zipfile.ZIP_DEFLATED)
            names = set(zf.namelist())
            required = [
                chat["serverExe"],
                chat["modelFile"],
                *(item["serverExe"] for item in public_runtimes),
            ]
            if chat.get("mmprojFile"):
                required.append(chat["mmprojFile"])
            for name in required:
                if name not in names:
                    raise SystemExit(
                        f"聊天 DLC {pack_id} 的配置声明了 {name}，但打包文件里没有该路径。"
                    )
        os.replace(temp, archive_path)
        size = archive_path.stat().st_size
        digest = sha256_file(archive_path)
        public_packs.append(
            {
                "id": pack_id,
                "name": spec["name"],
                "version": version,
                "category": spec.get("category", "chat"),
                "description": spec.get("description", ""),
                "size": size,
                "sha256": digest,
                "url": f"/models/{archive_name}",
                "tools": [],
                "kind": "chat_model",
                "chat": chat,
            }
        )
        print(
            f"    {archive_name}：运行时 {runtime_files} 个文件，"
            f"包 {size / 1048576:.1f} MB，sha256 {digest[:16]}…"
        )
    return public_packs, str(specs.get("catalogVersion", ""))


def main(argv: list[str] | None = None) -> int:
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:  # noqa: BLE001
        pass
    here = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description="飞扬娘 0.3.0 更新与 DLC 发布工具")
    parser.add_argument("--release-dir", default=str(here.parent / "build" / "release" / "FeiyangPet"))
    parser.add_argument("--tubatu-dir", default=str(here.parent / ".tools" / "tuba" / "extracted" / "{app}"))
    parser.add_argument("--data-dir", default=str(here / "data"))
    parser.add_argument("--private-key", required=True)
    parser.add_argument("--key-id", default="feiyang-local-v1")
    parser.add_argument("--pack-specs", default=str(here / "pack_specs.json"))
    parser.add_argument("--chat-specs", default=None, help="聊天模型 DLC 配置 JSON")
    parser.add_argument("--chat-assets", default=None, help="聊天模型素材目录（runtime、GGUF、许可）")
    parser.add_argument("--models-out", default=None, help="聊天 DLC zip 输出目录，服务器 model_dir 应指向它")
    parser.add_argument("--notes-file", default=None)
    parser.add_argument("--min-supported-build", type=int, default=1)
    parser.add_argument(
        "--platform",
        choices=["windows-x64", "windows-arm64"],
        default="windows-x64",
        help="客户端平台（默认 windows-x64；ARM64 版本在 ARM64 Windows 上构建后传 windows-arm64）",
    )
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--update-only", action="store_true")
    group.add_argument("--dlc-only", action="store_true")
    args = parser.parse_args(argv)

    data_dir = Path(args.data_dir).expanduser().resolve()
    key = load_private_key(Path(args.private_key).expanduser().resolve())
    public_raw = key.public_key().public_bytes(
        serialization.Encoding.Raw, serialization.PublicFormat.Raw
    )
    print("公钥（base64 raw）：" + base64.b64encode(public_raw).decode("ascii"))
    print("keyId：" + args.key_id)

    if not args.dlc_only:
        release_dir = Path(args.release_dir).expanduser().resolve()
        platform = args.platform
        release_platform = json.loads(
            (release_dir / "version.json").read_text(encoding="utf-8-sig")
        ).get("platform", "")
        if release_platform and release_platform != platform:
            raise SystemExit(
                f"Release version.json 的平台（{release_platform}）与 --platform {platform} 不一致，"
                "拒绝把错误架构的包发布给该平台客户端。"
            )
        output = data_dir / "files" / "updates" / f"feiyang_pet-{platform}-hotupdate.zip"
        print(f"构建应用热更新包：{release_dir} → {output}")
        info = build_hotupdate_zip(release_dir, output)
        version_slug = f"feiyang_pet-{info['version']}-{platform}-hotupdate.zip"
        versioned = output.with_name(version_slug)
        if versioned != output:
            os.replace(output, versioned)
        info["file"] = versioned.name
        update_payload = {
            "schema": 1,
            "channel": "stable",
            "platform": platform,
            "version": info["version"],
            "build": info["build"],
            "minSupportedBuild": max(0, args.min_supported_build),
            "publishedAt": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
            "notes": read_notes(
                Path(args.notes_file).expanduser().resolve() if args.notes_file else None
            ),
            "package": {
                "url": f"/files/updates/{info['file']}",
                "sha256": info["sha256"],
                "size": info["size"],
            },
        }
        manifest_path = (
            data_dir / "update" / "stable.json"
            if platform == "windows-x64"
            else data_dir / "update" / platform / "stable.json"
        )
        write_envelope(manifest_path, update_payload, key, args.key_id)
        # 清理同一版本之前留下、但又不是本次清单引用的热更新包，避免 data 目录膨胀。
        updates_dir = data_dir / "files" / "updates"
        for old in updates_dir.glob(f"feiyang_pet-*-{platform}-hotupdate.zip"):
            if old.name != info["file"]:
                old.unlink(missing_ok=True)
        print(
            f"  {platform} 客户端 v{info['version']} / build {info['build']}："
            f"{info['fileCount']} files，{info['size'] / 1048576:.1f} MB，{info['sha256'][:12]}…"
        )

    if not args.update_only:
        specs = json.loads(
            Path(args.pack_specs).read_text(encoding="utf-8-sig")
        )
        tubatu_dir = Path(args.tubatu_dir).expanduser().resolve()
        print("构建图吧 DLC 资源包：")
        catalog = build_dlc_catalog(specs, tubatu_dir, data_dir, key, args.key_id)
        chat_args = [args.chat_specs, args.chat_assets, args.models_out]
        if any(chat_args) and not all(chat_args):
            raise SystemExit("--chat-specs、--chat-assets、--models-out 必须同时提供。")
        if all(chat_args):
            chat_specs = json.loads(
                Path(args.chat_specs).read_text(encoding="utf-8-sig")
            )
            chat_packs, chat_catalog_version = build_chat_packs(
                chat_specs,
                Path(args.chat_assets).expanduser().resolve(),
                Path(args.models_out).expanduser().resolve(),
                key,
                args.key_id,
            )
            catalog["packs"].extend(chat_packs)
            if chat_catalog_version:
                catalog["catalogVersion"] = chat_catalog_version
            write_envelope(
                data_dir / "dlc" / "catalog.json", catalog, key, args.key_id
            )
        # 清理本工具管理目录里已不存在的旧资源包 zip。
        valid = {Path(p["url"]).name for p in catalog["packs"]}
        for old in (data_dir / "files" / "dlc").glob("*.zip"):
            if old.name not in valid:
                old.unlink(missing_ok=True)
        chat_count = sum(1 for pack in catalog["packs"] if pack.get("kind") == "chat_model")
        print(
            f"  catalog：{len(catalog['packs'])} 个资源包"
            f"（图吧工具 {len(catalog['packs']) - chat_count}，聊天模型 {chat_count}），"
            f"catalogVersion={catalog['catalogVersion']}"
        )

    print(f"发布完成：{data_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
