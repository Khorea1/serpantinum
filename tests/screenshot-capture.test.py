"""Offline screenshot tests: real PNG crop, mock Wayland tools and Niri IPC.

Run with python3 -B tests/screenshot-capture.test.py.
"""
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import tempfile
import threading
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "src/scripts/screenshot.sh"
spec = importlib.util.spec_from_file_location("screenshot_capture", ROOT / "src/scripts/screenshot_capture.py")
capture = importlib.util.module_from_spec(spec)
spec.loader.exec_module(capture)


class XdgUserDirTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.config = self.home / "config"
        self.config.mkdir()
        bin_dir = self.home / "bin"
        bin_dir.mkdir()
        (bin_dir / "grep").symlink_to(shutil.which("grep"))
        stub = bin_dir / "xdg-user-dir"
        stub.write_text("#!/bin/sh\nexit 1\n")
        stub.chmod(0o755)
        self.env = {"HOME": str(self.home), "XDG_CONFIG_HOME": str(self.config), "PATH": str(bin_dir)}
        match = re.search(r"^xdg_user_dir\(\) \{\n.*?^\}", SCRIPT.read_text(), re.MULTILINE | re.DOTALL)
        self.assertIsNotNone(match, "xdg_user_dir function not found")
        self.function = match.group()

    def resolve(self):
        result = subprocess.run(
            ["/bin/bash", "-c", self.function + "\nxdg_user_dir PICTURES Pictures"],
            env=self.env, text=True, capture_output=True, check=True,
        )
        return result.stdout.strip()

    def test_localized_directory(self):
        (self.config / "user-dirs.dirs").write_text('XDG_PICTURES_DIR="$HOME/Imagens"\n')
        self.assertEqual(self.resolve(), str(self.home / "Imagens"))

    def test_environment_overrides_file(self):
        (self.config / "user-dirs.dirs").write_text('XDG_PICTURES_DIR="$HOME/Imagens"\n')
        self.env["XDG_PICTURES_DIR"] = str(self.home / "Override")
        self.assertEqual(self.resolve(), str(self.home / "Override"))

    def test_disabled_directory_falls_back(self):
        (self.config / "user-dirs.dirs").write_text('XDG_PICTURES_DIR="$HOME/"\n')
        self.assertEqual(self.resolve(), str(self.home / "Pictures"))

    def test_missing_file_falls_back(self):
        self.assertEqual(self.resolve(), str(self.home / "Pictures"))

    def test_trailing_slash_is_removed(self):
        self.env["XDG_PICTURES_DIR"] = str(self.home / "Imagens") + "/"
        self.assertEqual(self.resolve(), str(self.home / "Imagens"))


class CropTests(unittest.TestCase):
    def test_fractional_scale(self):
        self.assertEqual(capture.crop_box("10,20,40,30,100,80", 150, 120), (15, 30, 60, 45))
        self.assertEqual(capture.crop_box("1,1,2,2,100,80", 125, 100), (1, 1, 3, 3))

    def test_clips_to_output(self):
        self.assertEqual(capture.crop_box("-10,70,30,30,100,80", 200, 160), (0, 140, 40, 20))

    def test_rejects_invalid(self):
        for box in ("nan,0,10,10,100,80", "0,0,0,10,100,80", "101,0,10,10,100,80", "1,2"):
            with self.subTest(box=box), self.assertRaises(ValueError):
                capture.crop_box(box, 200, 160)


class NiriServer:
    """A deterministic two-connection IPC peer, including unrelated events."""
    def __init__(self, directory, image, reject=False):
        self.path = str(Path(directory) / "niri.sock")
        self.image = image
        self.reject = reject
        self.action = None
        self.error = None
        self.listener = socket.socket(socket.AF_UNIX)
        self.listener.bind(self.path)
        self.listener.listen(2)
        self.listener.settimeout(5)
        self.thread = threading.Thread(target=self.run, daemon=True)

    def run(self):
        try:
            with self.listener.accept()[0] as events, events.makefile("rb") as stream:
                assert json.loads(stream.readline()) == "EventStream"
                events.sendall(b'{"Ok":"Handled"}\n')
                with self.listener.accept()[0] as command, command.makefile("rb") as request:
                    self.action = json.loads(request.readline())["Action"]["ScreenshotWindow"]
                    if self.reject:
                        command.sendall(b'{"Err":"no such window"}\n')
                        return
                    command.sendall(b'{"Ok":"Handled"}\n')
                events.sendall(b'{"ScreenshotCaptured":{"path":"/unrelated.png"}}\n')
                Path(self.action["path"]).write_bytes(self.image)
                events.sendall(json.dumps({"ScreenshotCaptured": {"path": self.action["path"]}}).encode() + b"\n")
        except Exception as error:
            self.error = error

    def __enter__(self):
        self.thread.start()
        return self

    def __exit__(self, *_):
        self.thread.join(6)
        self.listener.close()
        if self.error:
            raise self.error
        assert not self.thread.is_alive()


@unittest.skipUnless(shutil.which("magick") and shutil.which("jq"), "ImageMagick and jq required")
class PipelineTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="screenshot test ")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.home = self.root / "home"
        self.runtime = self.root / "runtime"
        self.runtime.mkdir()
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.fixture = self.root / "fixture.png"
        subprocess.run(["magick", "-size", "150x120", "xc:red", "-fill", "blue", "-draw", "rectangle 15,30 74,74", str(self.fixture)], check=True)
        self.env = dict(os.environ, HOME=str(self.home), XDG_RUNTIME_DIR=str(self.runtime),
                        SERPANTINUM_DIR=str(ROOT / "src"), XDG_PICTURES_DIR=str(self.home / "Pictures"),
                        PATH=str(self.bin) + os.pathsep + os.environ["PATH"],
                        NIRI_SOCKET=str(self.root / "unused.sock"), TEST_ROOT=str(self.root), LC_ALL="C")
        self.stub("grim", 'printf "%s\\n" "$@" >> "$TEST_ROOT/grim.log"; cp "$TEST_ROOT/fixture.png" "${@: -1}"')
        self.stub("niri", 'printf \'{"name":"DP-1"}\\n\'')
        self.stub("notify-send", 'printf "%s\\n" "$@" >> "$TEST_ROOT/notify.log"')
        self.stub("wl-copy", 'cat > "$TEST_ROOT/clipboard.png"')
        self.stub("quickshell", 'printf "%s\\n" "$@" > "$TEST_ROOT/ipc.log"')
        self.stub("satty", 'while [[ $# -gt 0 ]]; do case "$1" in --filename) input="$2"; shift 2;; --output-filename) output="$2"; shift 2;; *) shift;; esac; done; cp "$input" "$output"')

    def stub(self, name, body):
        target = self.bin / name
        target.write_text("#!/usr/bin/env bash\n" + body + "\n")
        target.chmod(0o755)

    def invoke(self, *args, expected=0):
        result = subprocess.run(["bash", str(SCRIPT), *args], env=self.env, capture_output=True, text=True, timeout=12)
        self.assertEqual(result.returncode, expected, result.stderr)
        return result

    def saved(self):
        return list((self.home / "Pictures/Screenshots").glob("*.png"))

    def freeze(self):
        directory = self.runtime / "serpantinum/screenshot"
        directory.mkdir(parents=True, exist_ok=True)
        frame = directory / "freeze_test.png"
        shutil.copyfile(self.fixture, frame)
        return frame

    def test_frozen_crop_and_delivery_no_grim(self):
        frame = self.freeze()
        self.invoke("--frozen", str(frame), "--crop", "10,20,40,30,100,80")
        self.assertFalse(frame.exists())
        self.assertFalse((self.root / "grim.log").exists())
        image, = self.saved()
        self.assertEqual(image.read_bytes(), (self.root / "clipboard.png").read_bytes())
        result = subprocess.check_output(["magick", "identify", "-format", "%wx%h %[pixel:p{0,0}]", str(image)], text=True)
        self.assertTrue(result.startswith("60x45 "), result)
        self.assertIn("0,0,255", result)

    def test_copy_only(self):
        self.invoke("--frozen", str(self.freeze()), "--crop", "0,0,20,20,100,80", "--copy-only")
        self.assertFalse(self.saved())
        self.assertTrue((self.root / "clipboard.png").exists())

    def test_save_only(self):
        self.invoke("--full", "--save-only")
        self.assertEqual(len(self.saved()), 1)
        self.assertFalse((self.root / "clipboard.png").exists())
        self.assertIn("DP-1", (self.root / "grim.log").read_text())

    def test_all(self):
        self.invoke("--all")
        self.assertEqual(len(self.saved()), 1)
        self.assertNotIn("-o\n", (self.root / "grim.log").read_text())

    def test_capture_failure_does_not_publish(self):
        self.stub("grim", "exit 1")
        self.invoke("--full", expected=1)
        self.assertFalse(self.saved())
        self.assertFalse((self.root / "clipboard.png").exists())

    def test_region_quick_and_video_mode(self):
        cache = self.home / ".cache/serpantinum/screenshot"
        cache.mkdir(parents=True)
        (cache / "geometry").write_text("1,2,30,40")
        (cache / "video_mode").write_text("true")
        self.invoke("--region")
        args = (self.root / "ipc.log").read_text().splitlines()
        self.assertEqual(args[-1], "manual")
        self.assertEqual(args[-4], "false")
        self.assertEqual(args[-6], "1,2,30,40")
        self.invoke("--quick")
        args = (self.root / "ipc.log").read_text().splitlines()
        self.assertEqual(args[-1], "quick")
        self.assertEqual(args[-6], "")
        self.invoke("--video")
        args = (self.root / "ipc.log").read_text().splitlines()
        self.assertEqual(args[-1], "video")
        self.assertEqual(args[-4], "true")

    def test_edit_receives_crop(self):
        self.invoke("--frozen", str(self.freeze()), "--crop", "0,0,20,20,100,80", "--edit")
        image, = self.saved()
        self.assertEqual(subprocess.check_output(["magick", "identify", "-format", "%wx%h", str(image)], text=True), "30x30")

    def test_picker_ipc(self):
        self.invoke("--pick-window")
        self.assertTrue((self.root / "ipc.log").read_text().endswith("screenshotOverlay\nopenWindowPicker\n"))
        self.assertFalse((self.root / "grim.log").exists())

    def test_niri_selected_window(self):
        with NiriServer(self.root, self.fixture.read_bytes()) as server:
            self.env["NIRI_SOCKET"] = server.path
            self.invoke("--window-id", "42")
            self.assertEqual(server.action["id"], 42)
            self.assertFalse(server.action["show_pointer"])
            self.assertFalse(Path(server.action["path"]).exists())
        image, = self.saved()
        self.assertEqual(image.read_bytes(), self.fixture.read_bytes())

    def test_niri_focused_window(self):
        with NiriServer(self.root, self.fixture.read_bytes()) as server:
            self.env["NIRI_SOCKET"] = server.path
            self.invoke("--window")
            self.assertIsNone(server.action["id"])

    def test_niri_rejection(self):
        with NiriServer(self.root, self.fixture.read_bytes(), reject=True) as server:
            self.env["NIRI_SOCKET"] = server.path
            self.invoke("--window-id", "42", expected=1)
        self.assertFalse(self.saved())
        self.assertFalse((self.root / "clipboard.png").exists())

    def test_ocr_selector(self):
        self.stub("tesseract", "exit 99")
        self.invoke("--ocr")
        args = (self.root / "ipc.log").read_text().splitlines()
        self.assertEqual(args[-1], "ocr")
        self.assertEqual(args[-4], "false")
        self.assertFalse((self.root / "clipboard.png").exists())

    def test_ocr_frozen_crop_and_text_delivery(self):
        self.stub("tesseract", """if [[ "$1" == --list-langs ]]; then printf 'List of available languages:\neng\npor\n'; exit; fi
magick identify -format '%wx%h' "$1" > "$TEST_ROOT/ocr-dimensions"
printf '%s' 'Text with <markup> & accents: ação'""")
        self.env["SERPANTINUM_OCR_LANG"] = "por+eng"
        frame = self.freeze()
        self.invoke("--frozen", str(frame), "--crop", "10,20,40,30,100,80", "--ocr")
        self.assertEqual((self.root / "ocr-dimensions").read_text(), "60x45")
        self.assertEqual((self.root / "clipboard.png").read_text(), "Text with <markup> & accents: ação")
        self.assertNotIn("markup", (self.root / "notify.log").read_text())
        self.assertFalse(frame.exists())
        self.assertFalse(self.saved())
        self.assertFalse((self.root / "grim.log").exists())

    def test_ocr_empty_and_failure_preserve_clipboard(self):
        clipboard = self.root / "clipboard.png"
        clipboard.write_text("previous clipboard")
        self.stub("tesseract", "if [[ $1 == --list-langs ]]; then echo eng; else printf '   '; fi")
        self.invoke("--full", "--ocr")
        self.assertEqual(clipboard.read_text(), "previous clipboard")
        self.stub("tesseract", "if [[ $1 == --list-langs ]]; then echo eng; else exit 1; fi")
        self.invoke("--full", "--ocr", expected=1)
        self.assertEqual(clipboard.read_text(), "previous clipboard")
        self.assertFalse(self.saved())

    def test_ocr_rejects_incompatible_flags(self):
        self.invoke("--ocr", "--edit", expected=2)
        self.assertFalse((self.root / "grim.log").exists())

    @unittest.skipUnless(shutil.which("tesseract"), "Tesseract required")
    def test_real_ocr(self):
        langs = subprocess.check_output(["tesseract", "--list-langs"], text=True)
        if "eng" not in langs.splitlines():
            self.skipTest("English OCR model required")
        subprocess.run(["magick", "-size", "850x150", "xc:white", "-font", "DejaVu-Sans", "-pointsize", "48", "-fill", "black", "-gravity", "center", "-annotate", "+0+0", "Serpantinum OCR 123", str(self.fixture)], check=True)
        self.env["SERPANTINUM_OCR_LANG"] = "eng"
        self.invoke("--full", "--ocr")
        self.assertIn("Serpantinum OCR 123", (self.root / "clipboard.png").read_text())
        self.assertFalse(self.saved())

    def test_invalid_flag(self):
        self.invoke("--window-id", expected=2)


if __name__ == "__main__":
    unittest.main()
