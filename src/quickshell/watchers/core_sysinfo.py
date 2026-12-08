#!/usr/bin/env python3
"""Opt-in bridge from serpantinum-core v0.8.1 JSON to the fork's SysData feed."""
import json
import math
import os
import selectors
import shutil
import signal
import subprocess
import sys
import time

FIELDS = ("cpu", "ramPercent", "ramGb", "temp", "netRx", "netTx",
          "diskPercent", "diskUsedGb", "diskTotalGb")
MAX_RECORD = 65536


def decode_record(line, first=False):
    try:
        data = json.loads(line)
        if not isinstance(data, dict):
            return None
        values = [data[field] for field in FIELDS]
        if any(type(value) not in (int, float) or not math.isfinite(value) for value in values):
            return None
        for i in (0, 1, 6):
            if not 0 <= values[i] <= 100 or int(values[i]) != values[i]:
                return None
        if int(values[3]) != values[3] or not -(2**31) <= values[3] < 2**31:
            return None
        if any(values[i] < 0 for i in (2, 4, 5, 7, 8)):
            return None
        if first:
            values[4] = values[5] = 0
        return "|".join(str(value) for value in values)
    except (ValueError, KeyError, TypeError, OverflowError, RecursionError):
        return None


def stop(signum, _frame):
    raise SystemExit(128 + signum)


def stream_core(binary, interval, timeout=None):
    """Return a failure reason; the caller switches to the local collector.

    Only terminate the CLI watcher, not the shared D-Bus daemon.
    The watchdog is refreshed by valid records, not arbitrary stdout bytes.
    """
    timeout = timeout if timeout is not None else max(12, interval * 3)
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    signal.signal(signal.SIGHUP, stop)
    proc = None
    try:
        proc = subprocess.Popen([binary, "watch", "sysinfo", "--interval", str(interval)],
                                stdin=subprocess.DEVNULL, stdout=subprocess.PIPE)
        pending = b""
        first = True
        deadline = time.monotonic() + timeout
        with selectors.DefaultSelector() as sel:
            sel.register(proc.stdout, selectors.EVENT_READ)
            while True:
                remaining = deadline - time.monotonic()
                if remaining <= 0 or not sel.select(remaining):
                    return "timed out waiting for a valid sysinfo sample"
                chunk = os.read(proc.stdout.fileno(), 8192)
                if not chunk:
                    return "sysinfo stream closed"
                pending += chunk
                while b"\n" in pending:
                    line, pending = pending.split(b"\n", 1)
                    if len(line) > MAX_RECORD:
                        return "oversized sysinfo record"
                    record = decode_record(line, first=first)
                    if record is None:
                        continue
                    print(record, flush=True)
                    first = False
                    deadline = time.monotonic() + timeout
                if len(pending) > MAX_RECORD:
                    return "oversized sysinfo record"
    except BrokenPipeError:
        # The consumer closed stdout. Do not start another collector.
        raise SystemExit(0)
    except OSError as exc:
        return str(exc)
    finally:
        if proc is not None:
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=1)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()
            proc.stdout.close()


def main():
    fallback, raw_interval = sys.argv[1:]
    interval = float(raw_interval)
    if not math.isfinite(interval) or interval <= 0:
        return 2
    binary = shutil.which("serpantinum-core")
    # The Rust CLI accepts whole seconds; retain fractional local intervals.
    if binary and interval.is_integer():
        reason = stream_core(binary, int(interval))
    else:
        reason = "missing serpantinum-core or unsupported sampling interval"
    print(f"SysData: {reason}; using local collector", file=sys.stderr, flush=True)
    env = dict(os.environ, SERPANTINUM_SYSINFO_BACKEND="local")
    os.execvpe("bash", ["bash", fallback, "--stream", raw_interval], env)


if __name__ == "__main__":
    sys.exit(main())
