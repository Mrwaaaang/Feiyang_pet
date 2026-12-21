import io
import json
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
import csmark_worker  # noqa: E402


def write_request(root: Path, inputs: list[str], protocol: int = 1) -> Path:
    request = {
        "protocol": protocol,
        "plugin": "csmark_remover",
        "action": "clean_pdf_watermark",
        "params": {"inputs": inputs, "outputDir": None},
    }
    path = root / "request.json"
    path.write_text(json.dumps(request), encoding="utf-8")
    return path


class TestCsMarkWorker(unittest.TestCase):
    def test_collect_pdfs_mixed_files_and_folder(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            f1 = root / "a.pdf"
            f2 = root / "b.PDF"
            f3 = root / "note.txt"
            cleaned = root / "a_clean.pdf"
            sub = root / "folder"
            sub.mkdir()
            f4 = sub / "c.pdf"
            for f in (f1, f2, f3, cleaned, f4):
                f.write_bytes(b"%PDF-1.4\n")

            collected = csmark_worker.collect_pdfs([str(f1), str(f1), str(f3), str(sub), str(root)])
            names = [p.name for p in collected]
            self.assertEqual(names, ["a.pdf", "c.pdf", "b.PDF"])

    def test_resolve_output_path_never_overwrites_source(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "scan.pdf"
            src.write_bytes(b"%PDF-1.4\n")
            dst = csmark_worker.resolve_output_path(src, None)
            self.assertEqual(dst.parent.name, "cleaned")
            self.assertEqual(dst.name, "scan_clean.pdf")
            self.assertNotEqual(dst.resolve(), src.resolve())

    def test_main_emits_ndjson_progress(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            src = root / "doc1.pdf"
            src.write_bytes(b"%PDF-1.4\n")
            request = write_request(root, [str(src)])
            buf = io.StringIO()
            with patch.object(
                csmark_worker,
                "remove_camscanner_watermark",
                return_value=(True, "已清理 2 处水印元素"),
            ):
                with redirect_stdout(buf):
                    code = csmark_worker.main(["--request", str(request)])

            self.assertEqual(code, 0)
            events = [json.loads(line) for line in buf.getvalue().strip().splitlines()]
            self.assertEqual(events[0]["event"], "progress")
            self.assertEqual(events[0]["total"], 1)
            self.assertEqual(events[1]["event"], "progress")
            self.assertEqual(events[1]["status"], "ok")
            self.assertEqual(events[-1]["event"], "result")
            self.assertEqual(events[-1]["status"], "ok")
            self.assertEqual(events[-1]["summary"]["success"], 1)
            self.assertEqual(events[-1]["outputs"], [str(src.parent / "cleaned")])

    def test_main_no_inputs_reports_ok_result(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            request = write_request(root, [])
            buf = io.StringIO()
            with redirect_stdout(buf):
                code = csmark_worker.main(["--request", str(request)])

            self.assertEqual(code, 0)
            events = [json.loads(line) for line in buf.getvalue().strip().splitlines()]
            self.assertEqual(events[0]["message"], "未发现可处理的 PDF 文件")
            self.assertEqual(events[-1]["event"], "result")
            self.assertEqual(events[-1]["status"], "ok")

    def test_main_rejects_unknown_protocol(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            request = write_request(root, ["whatever.pdf"], protocol=99)
            buf = io.StringIO()
            with redirect_stdout(buf):
                code = csmark_worker.main(["--request", str(request)])

            self.assertEqual(code, 1)
            events = [json.loads(line) for line in buf.getvalue().strip().splitlines()]
            self.assertEqual(len(events), 1)
            self.assertEqual(events[0]["event"], "result")
            self.assertEqual(events[0]["status"], "error")

    def test_is_camscanner_annotation_avoids_false_positives(self) -> None:
        self.assertTrue(
            csmark_worker.is_camscanner_annotation("Scanned by CamScanner", "")
        )
        self.assertTrue(csmark_worker.is_camscanner_annotation("扫描全能王", ""))
        self.assertTrue(csmark_worker.is_camscanner_annotation("", "CS_watermark"))
        self.assertFalse(
            csmark_worker.is_camscanner_annotation("Physics chapter 3", "docs")
        )
        self.assertFalse(
            csmark_worker.is_camscanner_annotation("CS101 lecture notes", "focus")
        )


if __name__ == "__main__":
    unittest.main()
