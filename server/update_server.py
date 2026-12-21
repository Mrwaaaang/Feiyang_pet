#!/usr/bin/env python3
"""飞扬娘本地更新服务器（Windows 10/11，纯标准库，可打成单目录 exe）。

提供：
  GET /health
  GET /api/update/windows-x64/stable.json
  GET /api/dlc/catalog.json
  GET /files/<path>        （支持单段 Range，用于校验后的断点下载）
  GET /                     （浏览器状态页）

服务器只读数据目录，不执行数据中的任何程序，也不接受上传。
"""

from __future__ import annotations

import argparse
import base64
import html
import json
import mimetypes
import posixpath
import re
import socket
import sys
import threading
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

SERVER_VERSION = "1.0.0"
SERVICE_NAME = "Feiyang Update Server"
LOG_LOCK = threading.Lock()


def app_dir() -> Path:
    if getattr(sys, "frozen", False):
        return Path(sys.executable).resolve().parent
    return Path(__file__).resolve().parent


def load_config(config_path: Path) -> dict[str, Any]:
    if not config_path.exists():
        raise SystemExit(
            f"找不到配置文件：{config_path}\n"
            "请确认 config.json 与 FeiyangUpdateServer.exe 位于同一目录。"
        )
    try:
        data = json.loads(config_path.read_text(encoding="utf-8-sig"))
    except Exception as exc:  # noqa: BLE001
        raise SystemExit(f"配置文件读取失败：{config_path}\n{exc}") from exc
    if not isinstance(data, dict):
        raise SystemExit("config.json 顶层必须是 JSON 对象。")
    return data


def decode_envelope_payload(path: Path) -> dict[str, Any]:
    envelope = json.loads(path.read_text(encoding="utf-8"))
    payload = envelope["payload"]
    return json.loads(base64.b64decode(payload).decode("utf-8"))


def format_size(num: int) -> str:
    if num < 1024:
        return f"{num} B"
    if num < 1024 * 1024:
        return f"{num / 1024:.1f} KB"
    if num >= 1024 * 1024 * 1024:
        return f"{num / (1024 * 1024 * 1024):.2f} GB"
    return f"{num / (1024 * 1024):.1f} MB"


def lan_ips() -> list[str]:
    result: set[str] = set()
    try:
        hostname = socket.gethostname()
        for item in socket.getaddrinfo(hostname, None, socket.AF_INET):
            ip = item[4][0]
            if not ip.startswith("127."):
                result.add(ip)
    except OSError:
        pass
    try:
        # UDP connect 不发送数据，只让系统选出默认出口地址。
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            sock.settimeout(0.2)
            sock.connect(("192.0.2.1", 9))
            ip = sock.getsockname()[0]
            if ip and not ip.startswith("127."):
                result.add(ip)
        finally:
            sock.close()
    except OSError:
        pass
    try:
        primary = socket.gethostbyname(socket.gethostname())
        if primary and not primary.startswith("127."):
            result.add(primary)
    except OSError:
        pass
    return sorted(result)


def write_log(log_file: Path | None, line: str) -> None:
    stamp = time.strftime("%Y-%m-%d %H:%M:%S")
    text = f"[{stamp}] {line}"
    with LOG_LOCK:
        print(text, flush=True)
        if log_file is not None:
            try:
                with log_file.open("a", encoding="utf-8") as handle:
                    handle.write(text + "\n")
            except OSError:
                pass


class UpdateHTTPServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def __init__(
        self,
        server_address: tuple[str, int],
        handler: type[BaseHTTPRequestHandler],
        *,
        data_dir: Path,
        model_dir: Path,
        server_name: str,
        log_file: Path | None,
    ) -> None:
        super().__init__(server_address, handler)
        self.data_dir = data_dir
        self.files_root = (data_dir / "files").resolve()
        self.model_root = model_dir.resolve()
        self.server_name = server_name
        self.log_file = log_file


class UpdateHandler(BaseHTTPRequestHandler):
    server: UpdateHTTPServer
    protocol_version = "HTTP/1.1"
    server_version = f"FeiyangUpdateServer/{SERVER_VERSION}"

    # ------------------------------------------------------------------ logging
    def log_message(self, fmt: str, *args: Any) -> None:  # noqa: A003
        write_log(
            self.server.log_file,
            f'{self.client_address[0]} "{self.requestline}" {fmt % args}',
        )

    def _log_error(self, message: str) -> None:
        write_log(self.server.log_file, f"{self.client_address[0]} {message}")

    # ------------------------------------------------------------------ helpers
    def _send_bytes(
        self,
        status: int,
        body: bytes,
        content_type: str,
        *,
        send_body: bool,
        cache_control: str = "no-store",
        extra_headers: dict[str, str] | None = None,
    ) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", cache_control)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Connection", "close")
        for key, value in (extra_headers or {}).items():
            self.send_header(key, value)
        self.end_headers()
        if send_body and body:
            try:
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
                pass
        self.close_connection = True

    def _send_json(
        self,
        status: int,
        payload: Any,
        *,
        send_body: bool,
        cache_control: str = "no-store",
    ) -> None:
        body = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode(
            "utf-8"
        )
        self._send_bytes(
            status,
            body,
            "application/json; charset=utf-8",
            send_body=send_body,
            cache_control=cache_control,
        )

    def _send_disk_file(self, path: Path, *, send_body: bool) -> None:
        if not path.is_file():
            self._send_json(404, {"error": "not_found"}, send_body=send_body)
            return
        try:
            size = path.stat().st_size
            mime = mimetypes.guess_type(str(path))[0] or "application/octet-stream"
            self.send_response(200)
            self.send_header("Content-Type", mime)
            self.send_header("Content-Length", str(size))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Connection", "close")
            self.end_headers()
            if send_body:
                with path.open("rb") as handle:
                    while True:
                        chunk = handle.read(256 * 1024)
                        if not chunk:
                            break
                        try:
                            self.wfile.write(chunk)
                        except (
                            BrokenPipeError,
                            ConnectionResetError,
                            ConnectionAbortedError,
                        ):
                            break
        except OSError as exc:
            self._log_error(f"read error {path}: {exc}")
            try:
                self._send_json(500, {"error": "read_failed"}, send_body=False)
            except OSError:
                pass
        self.close_connection = True

    def _send_static(
        self,
        relative_path: str,
        *,
        send_body: bool,
        root: Path | None = None,
    ) -> None:
        decoded = urllib.parse.unquote(relative_path)
        if "\x00" in decoded:
            self._send_json(400, {"error": "bad_path"}, send_body=send_body)
            return
        normalized = posixpath.normpath(decoded.replace("\\", "/"))
        if (
            normalized in ("", ".", "..")
            or normalized.startswith("../")
            or normalized.startswith("/")
        ):
            self._send_json(400, {"error": "bad_path"}, send_body=send_body)
            return
        try:
            base_root = root if root is not None else self.server.files_root
            target = (base_root / Path(*normalized.split("/"))).resolve()
            target.relative_to(base_root)
        except (ValueError, OSError):
            self._send_json(403, {"error": "forbidden"}, send_body=send_body)
            return
        if not target.is_file():
            self._send_json(404, {"error": "not_found"}, send_body=send_body)
            return

        size = target.stat().st_size
        start, end = 0, size - 1
        status = 200
        range_header = self.headers.get("Range")
        if range_header:
            match = re.fullmatch(r"bytes=(\d*)-(\d*)", range_header.strip())
            if not match or (not match.group(1) and not match.group(2)):
                self._send_bytes(
                    416,
                    b"",
                    "application/octet-stream",
                    send_body=send_body,
                    extra_headers={"Content-Range": f"bytes */{size}"},
                )
                return
            try:
                if not match.group(1):
                    suffix = int(match.group(2))
                    if suffix <= 0:
                        raise ValueError
                    start = max(0, size - suffix)
                    end = size - 1
                else:
                    start = int(match.group(1))
                    end = int(match.group(2)) if match.group(2) else size - 1
                if start < 0 or end < start or start >= size:
                    raise ValueError
                end = min(end, size - 1)
            except ValueError:
                self._send_bytes(
                    416,
                    b"",
                    "application/octet-stream",
                    send_body=send_body,
                    extra_headers={"Content-Range": f"bytes */{size}"},
                )
                return
            status = 206
        length = end - start + 1 if size else 0
        mime = mimetypes.guess_type(str(target))[0] or "application/octet-stream"
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(length))
        self.send_header("Accept-Ranges", "bytes")
        if status == 206:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.send_header("ETag", f'"{size:x}-{target.stat().st_mtime_ns:x}"')
        self.send_header("Cache-Control", "public, max-age=31536000, immutable")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Connection", "close")
        self.end_headers()
        if send_body and length:
            try:
                with target.open("rb") as handle:
                    handle.seek(start)
                    remaining = length
                    while remaining > 0:
                        chunk = handle.read(min(256 * 1024, remaining))
                        if not chunk:
                            break
                        self.wfile.write(chunk)
                        remaining -= len(chunk)
            except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
                pass
            except OSError as exc:
                self._log_error(f"static read error {target}: {exc}")
        self.close_connection = True

    def _status_page(self) -> bytes:
        data_dir = self.server.data_dir
        host = self.headers.get("Host") or f"127.0.0.1:{self.server.server_port}"
        base = f"http://{host}"
        try:
            update = decode_envelope_payload(data_dir / "update" / "stable.json")
            package = update.get("package", {})
            update_html = (
                f"<p><b>最新客户端：</b>v{html.escape(str(update.get('version', '?')))}"
                f" · build {html.escape(str(update.get('build', '?')))}"
                f" · {html.escape(format_size(int(package.get('size', 0))))}</p>"
            )
            notes_html = "".join(
                f"<li>{html.escape(str(note))}</li>"
                for note in update.get("notes", [])
            )
            if notes_html:
                update_html += f"<ul>{notes_html}</ul>"
        except Exception as exc:  # noqa: BLE001
            update_html = f"<p>更新清单不可用：{html.escape(str(exc))}</p>"
        try:
            catalog = decode_envelope_payload(data_dir / "dlc" / "catalog.json")
            rows = []
            for pack in catalog.get("packs", []):
                name = html.escape(str(pack.get("name", "")))
                version = html.escape(str(pack.get("version", "")))
                size = html.escape(format_size(int(pack.get("size", 0))))
                description = html.escape(str(pack.get("description", "")))
                url = html.escape(str(pack.get("url", "")), quote=True)
                rows.append(
                    f"<tr><td>{name}</td><td>{version}</td><td>{size}</td>"
                    f"<td>{description}</td><td><a href=\"{url}\">下载</a></td></tr>"
                )
            packs_html = (
                "<table><thead><tr><th>资源包</th><th>版本</th><th>大小</th>"
                "<th>说明</th><th>文件</th></tr></thead><tbody>"
                + "".join(rows)
                + "</tbody></table>"
            )
            packs_count = len(catalog.get("packs", []))
            chat_count = sum(
                1
                for item in catalog.get("packs", [])
                if item.get("kind") == "chat_model"
            )
        except Exception as exc:  # noqa: BLE001
            packs_html = f"<p>资源包目录不可用：{html.escape(str(exc))}</p>"
            packs_count = 0
            chat_count = 0
        name = html.escape(self.server.server_name)
        page = f"""<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{name}</title>
<style>
body{{font-family:"Microsoft YaHei UI","Segoe UI",sans-serif;max-width:1000px;margin:36px auto;padding:0 20px;color:#18222c;line-height:1.6}}
h1{{margin-bottom:4px}} code{{background:#eef2f5;padding:2px 6px;border-radius:4px}}
.muted{{color:#607080}} .ok{{color:#167c46;font-weight:600}}
table{{border-collapse:collapse;width:100%;margin:12px 0}} th,td{{border:1px solid #dce4ea;padding:8px;text-align:left;vertical-align:top}}
th{{background:#f3f6f8}} a{{color:#b74620}}
</style></head><body>
<h1>{name}</h1>
<p class="muted">Feiyang Update Server v{SERVER_VERSION} · 本地局域网热更新、图吧工具与聊天模型 DLC 服务</p>
<p class="ok">● 服务正在运行</p>
<p><b>服务地址：</b><code>{html.escape(base)}</code>（在客户端「关于 → 软件更新」填写）</p>
<h2>客户端热更新</h2>{update_html}
<p>清单：<a href="/api/update/windows-x64/stable.json"><code>/api/update/windows-x64/stable.json</code></a>
· 健康检查：<a href="/health"><code>/health</code></a></p>
<h2>图吧工具与聊天模型 DLC 资源包（{packs_count} 个，其中聊天模型 {chat_count} 个）</h2>
<p>目录：<a href="/api/dlc/catalog.json"><code>/api/dlc/catalog.json</code></a>。图吧工具资源包由客户端「工具箱 → 查找工具 → 图吧工具资源包」按需下载安装；聊天模型在面板「聊天」页选择下载并加载。</p>
{packs_html}
<p class="muted">仅用于可信局域网。不要把本服务直接暴露到公网；服务器只提供只读文件，不接受上传。</p>
</body></html>"""
        return page.encode("utf-8")

    # ------------------------------------------------------------------ routing
    def _handle(self, *, send_body: bool) -> None:
        try:
            parsed = urllib.parse.urlsplit(self.path)
            path = parsed.path or "/"
            if path == "/health":
                payload: dict[str, Any] = {
                    "status": "ok",
                    "service": SERVICE_NAME,
                    "serverVersion": SERVER_VERSION,
                    "serverTime": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
                }
                try:
                    update = decode_envelope_payload(
                        self.server.data_dir / "update" / "stable.json"
                    )
                    payload["update"] = {
                        "version": update.get("version"),
                        "build": update.get("build"),
                    }
                except Exception:  # noqa: BLE001
                    payload["update"] = None
                arm64_manifest = (
                    self.server.data_dir / "update" / "windows-arm64" / "stable.json"
                )
                if arm64_manifest.is_file():
                    try:
                        arm_update = decode_envelope_payload(arm64_manifest)
                        payload["updateArm64"] = {
                            "version": arm_update.get("version"),
                            "build": arm_update.get("build"),
                        }
                    except Exception:  # noqa: BLE001
                        payload["updateArm64"] = None
                try:
                    catalog = decode_envelope_payload(
                        self.server.data_dir / "dlc" / "catalog.json"
                    )
                    packs = catalog.get("packs", [])
                    payload["dlcPacks"] = len(packs)
                    payload["chatModels"] = sum(
                        1 for item in packs if item.get("kind") == "chat_model"
                    )
                except Exception:  # noqa: BLE001
                    payload["dlcPacks"] = 0
                    payload["chatModels"] = 0
                self._send_json(200, payload, send_body=send_body)
            elif path in ("/", "/index.html"):
                self._send_bytes(
                    200,
                    self._status_page(),
                    "text/html; charset=utf-8",
                    send_body=send_body,
                )
            elif path == "/api/update/windows-x64/stable.json":
                self._send_disk_file(
                    self.server.data_dir / "update" / "stable.json",
                    send_body=send_body,
                )
            elif path == "/api/dlc/catalog.json":
                self._send_disk_file(
                    self.server.data_dir / "dlc" / "catalog.json",
                    send_body=send_body,
                )
            elif path in (
                "/api/update/windows-x64/stable.json",
                "/api/update/windows-arm64/stable.json",
            ):
                platform = path.split("/")[3]
                relative = (
                    Path("update") / "stable.json"
                    if platform == "windows-x64"
                    else Path("update") / platform / "stable.json"
                )
                self._send_disk_file(
                    self.server.data_dir / relative,
                    send_body=send_body,
                )
            elif path.startswith("/files/"):
                self._send_static(path[len("/files/") :], send_body=send_body)
            elif path.startswith("/models/"):
                self._send_static(
                    path[len("/models/") :],
                    send_body=send_body,
                    root=self.server.model_root,
                )
            else:
                self._send_json(
                    404,
                    {"error": "not_found", "path": path},
                    send_body=send_body,
                )
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
            self.close_connection = True
        except Exception as exc:  # noqa: BLE001
            self._log_error(f"internal error: {exc!r}")
            try:
                self._send_json(500, {"error": "internal_error"}, send_body=False)
            except OSError:
                pass

    def do_GET(self) -> None:  # noqa: N802
        self._handle(send_body=True)

    def do_HEAD(self) -> None:  # noqa: N802
        self._handle(send_body=False)

    def _method_not_allowed(self) -> None:
        self._send_json(
            405,
            {"error": "method_not_allowed"},
            send_body=False,
            cache_control="no-store",
        )

    do_POST = _method_not_allowed  # type: ignore[assignment]
    do_PUT = _method_not_allowed  # type: ignore[assignment]
    do_DELETE = _method_not_allowed  # type: ignore[assignment]
    do_PATCH = _method_not_allowed  # type: ignore[assignment]


def validate_data(
    data_dir: Path, model_dir: Path | None = None
) -> tuple[bool, list[str]]:
    errors: list[str] = []
    files_root = (data_dir / "files").resolve()
    models_root = model_dir.resolve() if model_dir is not None else None
    # DLC catalog is optional: an update-only deployment has only update/stable.json.
    manifest_paths = [("update/stable.json", "update")]
    if (data_dir / "dlc" / "catalog.json").is_file():
        manifest_paths.append(("dlc/catalog.json", "dlc"))
    if (data_dir / "update" / "windows-arm64" / "stable.json").is_file():
        manifest_paths.insert(1, ("update/windows-arm64/stable.json", "update"))
    for name, key in manifest_paths:
        path = data_dir / name
        if not path.is_file():
            errors.append(f"缺少{key}清单：{path}")
            continue
        try:
            payload = decode_envelope_payload(path)
            items = (
                [payload.get("package", {})]
                if key == "update"
                else payload.get("packs", [])
            )
            for item in items:
                rel = str(item.get("url", "")).lstrip("/")
                if rel.startswith("files/"):
                    target = (data_dir / rel).resolve()
                    allowed_root = files_root
                elif rel.startswith("models/"):
                    if models_root is None:
                        errors.append(
                            f"{path.name} 引用了 /models/...，但 config.json 没有配置 model_dir：{rel}"
                        )
                        continue
                    target = (models_root / rel[len("models/") :]).resolve()
                    allowed_root = models_root
                else:
                    errors.append(
                        f"{path.name} 中的 url 不是 /files/... 或 /models/... 路径：{rel}"
                    )
                    continue
                try:
                    target.relative_to(allowed_root)
                except ValueError:
                    errors.append(f"不安全的资源路径：{item.get('url')}")
                    continue
                if not target.is_file():
                    errors.append(f"清单引用的文件不存在：{target}")
        except Exception as exc:  # noqa: BLE001
            errors.append(f"{path.name} 解析失败：{exc}")
    return (len(errors) == 0, errors)


def main(argv: list[str] | None = None) -> int:
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:  # noqa: BLE001
        pass
    parser = argparse.ArgumentParser(description="Feiyang local update server")
    parser.add_argument(
        "--config",
        default=str(app_dir() / "config.json"),
        help="配置文件路径（默认：程序同目录 config.json）",
    )
    parser.add_argument("--host", default=None, help="覆盖绑定地址")
    parser.add_argument("--port", type=int, default=None, help="覆盖监听端口")
    parser.add_argument("--check", action="store_true", help="校验数据和清单后退出")
    parser.add_argument("--version", action="version", version=SERVER_VERSION)
    args = parser.parse_args(argv)

    config_path = Path(args.config).expanduser().resolve()
    config = load_config(config_path)
    config_dir = config_path.parent
    data_dir = Path(str(config.get("data_dir", "data")))
    if not data_dir.is_absolute():
        data_dir = (config_dir / data_dir).resolve()
    model_dir_value = str(config.get("model_dir", "models")).strip() or "models"
    model_dir = Path(model_dir_value)
    if not model_dir.is_absolute():
        model_dir = (config_dir / model_dir).resolve()
    host = args.host or str(config.get("bind_host", "0.0.0.0"))
    port = args.port or int(config.get("port", 8787))
    server_name = str(config.get("server_name", "飞扬娘本地更新服务器"))
    log_file_value = str(config.get("log_file", "")).strip()
    log_file = (
        (config_dir / log_file_value).resolve()
        if log_file_value
        else None
    )
    if log_file is not None:
        log_file.parent.mkdir(parents=True, exist_ok=True)

    ok, errors = validate_data(data_dir, model_dir)
    if args.check:
        if ok:
            print(f"数据校验通过：{data_dir}")
            try:
                update = decode_envelope_payload(data_dir / "update" / "stable.json")
                catalog = decode_envelope_payload(data_dir / "dlc" / "catalog.json")
                chat_count = sum(
                    1
                    for item in catalog.get("packs", [])
                    if item.get("kind") == "chat_model"
                )
                print(
                    f"客户端 v{update.get('version')} / build {update.get('build')}，"
                    f"资源包 {len(catalog.get('packs', []))} 个"
                    f"（图吧工具 {len(catalog.get('packs', [])) - chat_count}，"
                    f"聊天模型 {chat_count}）"
                )
            except Exception:  # noqa: BLE001
                pass
            return 0
        for error in errors:
            print("校验失败：" + error, file=sys.stderr)
        return 1
    if not ok:
        for error in errors:
            print("警告：" + error, file=sys.stderr)

    try:
        httpd = UpdateHTTPServer(
            (host, port),
            UpdateHandler,
            data_dir=data_dir,
            model_dir=model_dir,
            server_name=server_name,
            log_file=log_file,
        )
    except OSError as exc:
        print(
            f"无法监听 {host}:{port}：{exc}\n"
            "请检查端口是否被占用、是否有权限绑定该地址。",
            file=sys.stderr,
        )
        return 1

    print("=" * 62)
    print(f" {server_name} · v{SERVER_VERSION}")
    print(f" 数据目录：{data_dir}")
    print(f" 模型目录：{model_dir}")
    print(f" 本机访问：http://127.0.0.1:{port}/")
    for ip in lan_ips():
        print(f" 局域网访问：http://{ip}:{port}/")
    print(" 在飞扬娘「关于 → 软件更新」填写上面的地址（不含末尾斜杠）。")
    print(" 按 Ctrl+C 停止服务器。仅用于可信局域网，不要直接暴露到公网。")
    print("=" * 62)
    write_log(
        log_file,
        f"server start version={SERVER_VERSION} bind={host}:{port} data={data_dir}",
    )
    try:
        httpd.serve_forever(poll_interval=0.4)
    except KeyboardInterrupt:
        print("\n正在停止服务器…")
    finally:
        httpd.server_close()
        write_log(log_file, "server stopped")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
