#!/usr/bin/env python3
"""Enumerate local wallpaper files; stdout is one JSON array, not shell text."""
import argparse
import json
from pathlib import Path

IMAGES = {'.jpg', '.jpeg', '.png', '.webp', '.bmp'}
VIDEOS = {'.mp4', '.mkv', '.mov', '.webm'}


def list_files(directory, videos=False):
    directory = Path(directory).expanduser().absolute()
    extensions = IMAGES | VIDEOS if videos else IMAGES
    try:
        return sorted(str(p) for p in directory.iterdir()
                      if p.suffix.lower() in extensions and p.is_file())
    except (FileNotFoundError, NotADirectoryError):
        return []


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory')
    parser.add_argument('--videos', action='store_true')
    args = parser.parse_args()
    print(json.dumps(list_files(args.directory, args.videos)))


if __name__ == '__main__':
    main()
