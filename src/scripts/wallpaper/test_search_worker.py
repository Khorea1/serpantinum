import io
import json
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import search_worker as worker


class SearchTests(unittest.TestCase):
    def setUp(self):
        worker.STOP_EVENT.clear()
        worker.PAUSED_EVENT.clear()
        worker.WAKE_EVENT.clear()

    def test_web_falls_back_on_failure_and_deduplicates(self):
        def ddg(query, **kwargs):
            yield {"image": "https://example.org/a.jpg"}
            kwargs["status_out"]["state"] = "rate_limited"

        def bing(query, **kwargs):
            yield {"image": "https://example.org/a.jpg"}
            yield {"image": "https://example.org/b.jpg"}
            kwargs["status_out"]["state"] = "done"

        status = {}
        with patch.object(worker.get_ddg_links, "iter_ddg_results", ddg), patch.object(worker.get_bing_links, "iter_bing_results", bing):
            results = list(worker.iter_web_results("mountains", 1920, 1080, 1, "/missing", status))
        self.assertEqual([item["image"] for item in results], ["https://example.org/a.jpg", "https://example.org/b.jpg"])
        self.assertEqual(status["state"], "done")

    def test_worker_streams_valid_results_and_records_mapping(self):
        candidate = {"thumb": "https://example.org/thumb", "image": "https://example.org/full", "referer": "https://example.org/"}
        def source(*args):
            args[-1]["state"] = "done"
            yield candidate
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            args = SimpleNamespace(search_dir=str(root / "thumbs"), cache_dir=str(root / "cache"), run_dir=str(root / "run"), session=7, query="mountains", provider="ddg", width=1920, height=1080, max_results=0, max_pages=1, batch_size=20, on_demand=False)
            out = io.StringIO()
            with patch.object(worker, "iter_web_results", source), patch.object(worker, "download_thumb_task", return_value=(candidate, b"image", "jpg")), patch("sys.stdout", out):
                worker.run_search(args)
            events = [json.loads(line) for line in out.getvalue().splitlines()]
            self.assertEqual([event["type"] for event in events], ["status", "item", "status"])
            self.assertEqual(events[-1]["state"], "done")
            item = events[1]["item"]
            self.assertEqual((root / "thumbs" / item["fileName"]).read_bytes(), b"image")
            self.assertEqual(json.loads((root / "cache" / "search_meta.json").read_text())["items"][0]["fullUrl"], candidate["image"])
            self.assertIn(candidate["image"], (root / "cache" / "search_map.txt").read_text())

    def test_private_targets_are_never_fetched(self):
        for url in ("http://127.0.0.1:9/x.jpg", "http://169.254.169.254/latest/meta-data/",
                    "http://[::1]/x.jpg", "file:///etc/passwd"):
            self.assertIsNone(worker.fetch_bytes(url), url)
            self.assertFalse(worker.full_image_reachable(url), url)

    def test_failed_download_does_not_emit_item(self):
        def source(*args):
            args[-1]["state"] = "done"
            yield {"thumb": "bad", "image": "bad"}
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            args = SimpleNamespace(search_dir=str(root / "thumbs"), cache_dir=str(root / "cache"), run_dir=str(root / "run"), session=1, query="x", provider="ddg", width=1920, height=1080, max_results=0, max_pages=1, batch_size=20, on_demand=False)
            out = io.StringIO()
            with patch.object(worker, "iter_web_results", source), patch.object(worker, "download_thumb_task", return_value=None), patch("sys.stdout", out):
                worker.run_search(args)
            events = [json.loads(line) for line in out.getvalue().splitlines()]
            self.assertEqual([event["type"] for event in events], ["status", "status"])
            self.assertEqual(events[-1]["state"], "empty")


if __name__ == "__main__":
    unittest.main()
