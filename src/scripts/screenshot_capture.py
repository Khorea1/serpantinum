#!/usr/bin/env python3
"""Capture a Niri window or crop the exact frozen output shown in QML."""

import json
import math
import os
from pathlib import Path
import socket
import subprocess
import sys
import time



def crop_box(selection, pixel_width, pixel_height):
    """Map output-local logical coordinates to physical pixels, clipping edges."""
    x, y, w, h, logical_w, logical_h = map(float, selection.split(","))
    if not all(math.isfinite(v) for v in (x, y, w, h, logical_w, logical_h)):
        raise ValueError("non-finite crop coordinates")
    if min(w, h, logical_w, logical_h, pixel_width, pixel_height) <= 0:
        raise ValueError("empty selection or output")
    left = max(0, math.floor(x * pixel_width / logical_w))
    top = max(0, math.floor(y * pixel_height / logical_h))
    right = min(pixel_width, math.ceil((x + w) * pixel_width / logical_w))
    bottom = min(pixel_height, math.ceil((y + h) * pixel_height / logical_h))
    if right <= left or bottom <= top:
        raise ValueError("selection is outside the captured output")
    return left, top, right - left, bottom - top


def crop(source, destination, selection):
    size = subprocess.check_output(
        ["magick", "identify", "-ping", "-format", "%w %h", source], text=True
    )
    x, y, w, h = crop_box(selection, *map(int, size.split()))
    subprocess.run(
        ["magick", source, "-crop", f"{w}x{h}+{x}+{y}", "+repage", destination],
        check=True,
    )


def send(sock, request):
    sock.sendall(json.dumps(request).encode() + b"\n")


def check_reply(stream):
    reply = json.loads(stream.readline())
    if not isinstance(reply, dict) or "Ok" not in reply:
        raise RuntimeError(f"Niri IPC rejected request: {reply}")


def capture_window(destination, window_id="", timeout=5):
    """Wait for Niri's completion event, not merely the action acknowledgement."""
    path = str(Path(destination).resolve())
    address = os.environ.get("NIRI_SOCKET")
    if not address:
        raise RuntimeError("Niri window capture requires NIRI_SOCKET")
    target = int(window_id) if window_id else None
    if target is not None and not 0 < target < 2**64:
        raise ValueError("invalid Niri window ID")
    action = {"Action": {"ScreenshotWindow": {
        "id": target, "write_to_disk": True, "show_pointer": False, "path": path,
    }}}
    deadline = time.monotonic() + timeout
    with socket.socket(socket.AF_UNIX) as events, socket.socket(socket.AF_UNIX) as command:
        events.settimeout(timeout)
        events.connect(address)
        send(events, "EventStream")
        with events.makefile("rb") as stream:
            check_reply(stream)
            command.settimeout(max(0.001, deadline - time.monotonic()))
            command.connect(address)
            send(command, action)
            with command.makefile("rb") as response:
                check_reply(response)
            while time.monotonic() < deadline:
                events.settimeout(max(0.001, deadline - time.monotonic()))
                line = stream.readline()
                if not line:
                    break
                event = json.loads(line)
                if event.get("ScreenshotCaptured", {}).get("path") == path:
                    if Path(path).stat().st_size == 0:
                        raise RuntimeError("Niri returned an empty screenshot")
                    return
    raise TimeoutError("Niri did not finish the requested window capture")


def main(args):
    try:
        if len(args) == 4 and args[0] == "crop":
            crop(*args[1:])
        elif len(args) == 3 and args[0] == "window":
            capture_window(*args[1:])
        else:
            raise ValueError("expected crop SOURCE DESTINATION SELECTION or window DESTINATION ID")
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"Screenshot: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
