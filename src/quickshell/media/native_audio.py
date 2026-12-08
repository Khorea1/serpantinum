#!/usr/bin/env python3
"""Explicit opt-in adapter for serpantinum-audio v0.4.1's local CLI."""
import fcntl
import json
import math
import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys


PRESETS = {
    'Flat': [0] * 10, 'Bass': [5, 7, 5, 2, 1, 0, 0, 0, 1, 2],
    'Treble': [-2, -1, 0, 1, 2, 3, 4, 5, 6, 6],
    'Vocal': [-2, -1, 1, 3, 5, 5, 4, 2, 1, 0],
    'Pop': [2, 4, 2, 0, 1, 2, 4, 2, 1, 2],
    'Rock': [5, 4, 2, -1, -2, -1, 2, 4, 5, 6],
    'Jazz': [3, 3, 1, 1, 1, 1, 2, 1, 2, 3],
    'Classic': [0, 1, 2, 2, 2, 2, 1, 2, 3, 4],
}


def result(status, **fields):
    return {'backend': 'native', 'status': status, **fields}


def run(args, timeout=3):
    return subprocess.run(args, text=True, capture_output=True, timeout=timeout, check=False)


def gains(values):
    if len(values) != 10:
        raise ValueError('expected ten bands')
    out = [float(value) for value in values]
    if any(not math.isfinite(v) or not -12 <= v <= 12 for v in out):
        raise ValueError('gain outside slider range')
    return out


def parse_state(line):
    parts = line.split()
    if len(parts) not in (16, 17) or parts[0] != 'set':
        raise ValueError('invalid engine reply')
    bands = gains(parts[1:11])
    balance = float(parts[11])
    if (not math.isfinite(balance) or not -1 <= balance <= 1 or
            parts[12] not in ('0', '1') or parts[13] not in ('0', '1') or
            parts[14] not in ('off', 'balanced', 'night') or
            parts[15] not in ('0', '1') or (len(parts) == 17 and parts[16] not in ('0', '1'))):
        raise ValueError('invalid engine settings')
    return {**{f'b{i+1}': v for i, v in enumerate(bands)},
            'preset': next((k for k, v in PRESETS.items() if v == bands), 'Custom'),
            'pending': False, 'balance': balance, 'mono': parts[12] == '1',
            'swap': parts[13] == '1', 'dynamics': parts[14], 'bypass': parts[15] == '1',
            'dynamic': len(parts) == 17 and parts[16] == '1',
            'dynamicSupported': len(parts) == 17}


def conflict():
    # Fail closed if the process check is unavailable. Never stop another service.
    check = run(['pgrep', '-u', str(os.getuid()), '-x', 'easyeffects'])
    return 'conflict' if check.returncode == 0 else ('error' if check.returncode != 1 else None)


def read_engine(binary):
    reply = run([binary, 'ctl', 'get'])
    if reply.returncode != 0:
        return result('offline')
    state = parse_state(reply.stdout)
    return result('ready', **state)


def parse_dsp(args):
    """Translate one validated control into the upstream CLI and expected value."""
    if len(args) != 2:
        raise ValueError('expected DSP control and value')
    name, value = args
    if name == 'balance':
        number = float(value)
        if not math.isfinite(number) or not -1 <= number <= 1:
            raise ValueError('invalid balance')
        return name, str(number), name, number
    if name == 'dynamics' and value in ('off', 'balanced', 'night'):
        return name, value, name, value
    if name in ('mono', 'swap', 'bypass', 'dyneq') and value in ('0', '1'):
        return name, value, 'dynamic' if name == 'dyneq' else name, value == '1'
    raise ValueError('invalid DSP control')


def execute(args):
    if not args or args[0] not in ('get', 'start', 'apply', 'dsp'):
        return result('error')
    action = args[0]
    if action == 'apply':
        bands = gains(args[1:])
    elif action == 'dsp':
        control, value, field, expected = parse_dsp(args[1:])
    elif len(args) != 1:
        return result('error')
    binary = shutil.which('serpantinum-audio')
    if not binary:
        return result('missing')
    blocked = conflict()
    if blocked:
        return result(blocked)
    if action == 'get':
        return read_engine(binary)
    # A private runtime directory is required for safe concurrent mutations.
    runtime = os.environ.get('XDG_RUNTIME_DIR')
    if not runtime:
        return result('error')
    directory = Path(runtime)
    if directory.stat().st_uid != os.getuid() or directory.stat().st_mode & 0o077:
        return result('error')
    fd = os.open(directory / 'serpantinum-native-audio.lock',
                 os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    with os.fdopen(fd, 'rb') as lock:
        info = os.fstat(lock.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid():
            return result('error')
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        blocked = conflict()
        if blocked:
            return result(blocked)
        current = read_engine(binary)
        if action == 'start':
            if current['status'] == 'ready':
                return current
            if os.path.lexists(directory / 'serpantinum-audio.sock'):
                return result('error')
            started = run([binary, 'start'], timeout=10)
            if started.returncode != 0:
                return result('error')
            return read_engine(binary)
        if current['status'] != 'ready':
            return current
        if action == 'dsp':
            if control == 'dyneq' and not current['dynamicSupported']:
                return result('unsupported')
            reply = run([binary, 'ctl', control, value])
            if reply.returncode != 0 or reply.stdout.strip() != 'ok':
                return result('error')
            actual = read_engine(binary)
            if actual['status'] != 'ready':
                return result('error')
            if field == 'balance':
                matches = abs(actual[field] - expected) <= 0.001
            else:
                matches = actual[field] == expected
            return actual if matches else result('error')
        if current['dynamic'] or current['bypass']:
            return result('mode_blocked')
        reply = run([binary, 'ctl', 'eq', *[str(v) for v in bands]])
        if reply.returncode != 0 or reply.stdout.strip() != 'ok':
            return result('error')
        actual = read_engine(binary)
        if actual['status'] != 'ready' or any(abs(actual[f'b{i+1}'] - v) > 0.001 for i, v in enumerate(bands)):
            return result('error')
        return actual


if __name__ == '__main__':
    try:
        response = execute(sys.argv[1:])
    except (OSError, ValueError, subprocess.TimeoutExpired):
        response = result('error')
    print(json.dumps(response, allow_nan=False))
    sys.exit(0 if response['status'] == 'ready' else 1)
