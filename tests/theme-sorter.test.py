#!/usr/bin/env python3
"""Broken theme files are skipped, not fatal (upstream 2d1b64fd).

Prepared post-QA slice: do not merge before the physical QA of the
v2.7.4 backport (serp-qa-fisico-backport-v274-src).
"""
import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location(
    "theme_sorter", ROOT / "src/quickshell/guide/theme/theme_sorter.py")
theme_sorter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(theme_sorter)


class BrokenThemeTests(unittest.TestCase):
    def test_broken_files_do_not_lose_the_list(self):
        with tempfile.TemporaryDirectory() as tmp:
            sys_dir = Path(tmp) / "sys"
            user_dir = Path(tmp) / "user"
            sys_dir.mkdir()
            user_dir.mkdir()
            (sys_dir / "good.json").write_text(json.dumps(
                {"name": "Good", "colors": {"base": "#101010"}}))
            (sys_dir / "syntax.json").write_text("{not json")
            (sys_dir / "list.json").write_text(json.dumps(["not", "a", "dict"]))
            (sys_dir / "colors.json").write_text(json.dumps(
                {"name": "BadColors", "colors": "red"}))
            (sys_dir / "name.json").write_text(json.dumps(
                {"name": 42, "colors": {}}))
            (user_dir / "unreadable.json").write_text(json.dumps(
                {"name": "Unreadable", "colors": {}}))
            os.chmod(user_dir / "unreadable.json", 0)
            try:
                result = theme_sorter.sort_themes(
                    str(sys_dir), str(user_dir), str(Path(tmp) / "cache.json"))
            finally:
                os.chmod(user_dir / "unreadable.json", 0o644)
            names = [item.get("name") for item in result if not item.get("isDivider")]
            # Root can still read chmod-0 files; only the good theme is
            # required, the broken shapes must never appear or crash.
            self.assertIn("Good", names)
            for broken in ("BadColors", 42):
                self.assertNotIn(broken, names)


if __name__ == "__main__":
    unittest.main()
