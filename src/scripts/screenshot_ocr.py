#!/usr/bin/env python3
"""Recognize a private screenshot using locally installed Tesseract models."""
import os
import re
import subprocess
import sys

UI_LANGUAGES = dict(pt="por", en="eng", es="spa", de="deu", fr="fra", it="ita",
                    ru="rus", ua="ukr", uk="ukr", zh="chi_sim", zh_tw="chi_tra",
                    ja="jpn", ko="kor", ar="ara", hi="hin", pl="pol", nl="nld",
                    tr="tur", fa="fas", id="ind", vi="vie", bg="bul", hy="hye", az="aze")
MODEL = re.compile(r"[a-zA-Z][a-zA-Z0-9_]*\Z")


def recognize(image, ui_language, override=""):
    env = dict(os.environ, OMP_THREAD_LIMIT="1")
    installed = subprocess.run(["tesseract", "--list-langs"], env=env,
                               capture_output=True, text=True, check=True, timeout=5)
    models = [line.strip() for line in installed.stdout.splitlines()
              if MODEL.fullmatch(line.strip()) and line.strip() not in ("osd", "equ")]
    if override:
        chosen = override.split("+")
        if any(not MODEL.fullmatch(lang) or lang not in models for lang in chosen):
            raise ValueError("Requested OCR language model is not installed")
    else:
        preferred = UI_LANGUAGES.get(ui_language, "eng")
        chosen = list(dict.fromkeys(lang for lang in (preferred, "eng") if lang in models))
        if not chosen and models:
            chosen = models[:1]
    if not chosen:
        raise ValueError("No OCR language model installed")
    result = subprocess.run(["tesseract", image, "stdout", "-l", "+".join(chosen)],
                            env=env, capture_output=True, text=True, encoding="utf-8",
                            check=True, timeout=30)
    return result.stdout.strip()


def main():
    try:
        text = recognize(sys.argv[1], sys.argv[2], os.environ.get("SERPANTINUM_OCR_LANG", ""))
    except (OSError, ValueError, subprocess.SubprocessError):
        return 1
    if not text:
        return 3
    sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
