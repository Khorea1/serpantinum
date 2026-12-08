#!/usr/bin/env python3
"""Apply wallpaper requests and maintain the existing cache layout."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


VIDEOS = {'.mp4', '.mkv', '.mov', '.webm'}
TRANSITIONS = {'none', 'simple', 'fade', 'wipe', 'wave', 'grow', 'random'}


def atomic_write(path, writer):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, name = tempfile.mkstemp(prefix='.' + path.name + '.', dir=path.parent)
    try:
        with os.fdopen(fd, 'wb') as output:
            writer(output)
        os.replace(name, path)
    finally:
        Path(name).unlink(missing_ok=True)


def write_text(path, text):
    atomic_write(path, lambda output: output.write(text.encode()))


def copy_file(source, dest):
    def copy(output):
        with source.open('rb') as data:
            shutil.copyfileobj(data, output)
    atomic_write(dest, copy)


def video_snapshot(cache, output, source):
    fd, tmp = tempfile.mkstemp(prefix='.video-', suffix='.png', dir=cache)
    os.close(fd)
    temp = Path(tmp)
    try:
        for seek in (['-ss', '1'], []):
            try:
                result = subprocess.run(
                    ['ffmpeg', '-y', '-hide_banner', '-loglevel', 'error', *seek,
                     '-i', str(source), '-frames:v', '1', str(temp)],
                    timeout=10, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                    check=False,
                )
            except (OSError, subprocess.TimeoutExpired):
                return False
            if result.returncode == 0 and temp.stat().st_size:
                copy_file(temp, cache / ('current_wallpaper_' + output + '.png'))
                copy_file(temp, cache / 'current_wallpaper.png')
                return True
        return False
    finally:
        temp.unlink(missing_ok=True)


def apply(cache, output, source, backend, transition, restore=False):
    source = Path(source)
    if not source.is_absolute() or not source.is_file():
        raise ValueError('wallpaper must be an existing absolute file path')
    video = source.suffix.lower() in VIDEOS
    if not restore:
        copy_file(source, cache / ('copy_' + output) / ('wallpaper' + source.suffix))
        if not video:
            copy_file(source, cache / ('current_wallpaper_' + output + '.png'))
            copy_file(source, cache / 'current_wallpaper.png')
        history = cache / 'history.txt'
        names = history.read_text().splitlines() if history.exists() else []
        write_text(history, '\n'.join([source.name] + [n for n in names if n != source.name]) + '\n')
        write_text(cache / ('current_' + output + '_name'), source.name)
        write_text(cache / ('current_' + output), str(source))
    snapshot = video_snapshot(cache, output, source) if video else False
    external = False
    if backend == 'awww' and not video:
        try:
            result = subprocess.run(
                ['awww', 'img', '--outputs', output, '--transition-type',
                 transition if transition in TRANSITIONS else 'fade',
                 '--transition-duration', '1', str(source)],
                timeout=10, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                check=False,
            )
            external = result.returncode == 0
        except (OSError, subprocess.TimeoutExpired):
            pass
    return {'external': external, 'path': str(source), 'name': source.name,
            'video': video, 'snapshot': snapshot}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['apply', 'restore', 'clear', 'read'])
    parser.add_argument('cache', type=Path)
    parser.add_argument('output')
    parser.add_argument('--path', default='')
    parser.add_argument('--backend', choices=['awww', 'qml'], default='qml')
    parser.add_argument('--transition', default='fade')
    args = parser.parse_args()
    if not args.output or args.output in {'.', '..'} or '/' in args.output or '\x00' in args.output:
        parser.error('invalid output name')
    args.cache.mkdir(parents=True, exist_ok=True)
    with (args.cache / '.wallpaper.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        state = args.cache / ('current_' + args.output)
        name = args.cache / ('current_' + args.output + '_name')
        if args.action == 'clear':
            state.unlink(missing_ok=True)
            name.unlink(missing_ok=True)
            (args.cache / ('current_wallpaper_' + args.output + '.png')).unlink(missing_ok=True)
            result = {}
        elif args.action == 'read':
            result = {'path': state.read_text() if state.exists() else '',
                      'name': name.read_text() if name.exists() else ''}
        else:
            result = apply(args.cache, args.output, args.path, args.backend,
                           args.transition, restore=args.action == 'restore')
    print(json.dumps(result))


if __name__ == '__main__':
    main()
