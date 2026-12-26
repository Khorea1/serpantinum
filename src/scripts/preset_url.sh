#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
qs="${SERPANTINUM_QUICKSHELL:-$(command -v quickshell || command -v qs || true)}"
[[ -n "$qs" ]] && command -v "$qs" >/dev/null 2>&1 || exit 1

if [[ "${1:-}" == --register ]]; then
    python3 -I - "$SCRIPT_DIR/preset_url.sh" "$qs" <<'PY'
import os
from pathlib import Path
import re
import sys

script, shell = sys.argv[1:]
data = Path(os.environ.get('XDG_DATA_HOME') or Path.home() / '.local/share')

def quoted(value):
    if any(ord(char) < 32 for char in value):
        raise ValueError('Control character in desktop entry argument')
    # Desktop Entry spec: quote only when the argument needs it; some
    # openers keep the quotes literally and then cannot run the handler.
    if value and re.fullmatch(r'[A-Za-z0-9._/+=:,-]+', value):
        return value.replace('%', '%%')
    value = value.replace('%', '%%').replace('\\', '\\\\').replace('"', '\\"').replace('`', '\\`').replace('$', '\\$')
    # The Exec argument grammar is parsed after the desktop string layer.
    # Escape that layer too, so an argument's literal backslash survives both.
    return '"' + value.replace('\\', '\\\\') + '"'

entry = ('[Desktop Entry]\nType=Application\nName=Serpantinum presets\nNoDisplay=true\nTerminal=false\n'
         + 'Exec=env ' + quoted('SERPANTINUM_QUICKSHELL=' + shell) + ' bash ' + quoted(script) + ' %u\n'
         + 'MimeType=x-scheme-handler/serpantinum;application/x-serpantinum-preset;\n')
xml = ('<?xml version="1.0" encoding="UTF-8"?>\n'
       '<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">\n'
       '<mime-type type="application/x-serpantinum-preset"><comment>Serpantinum preset</comment>'
       '<sub-class-of type="application/zip"/><glob pattern="*.serp.zip" weight="60"/>'
       '</mime-type></mime-info>\n')
for path, text in ((data / 'applications/serpantinum-url.desktop', entry),
                   (data / 'mime/packages/serpantinum-preset.xml', xml)):
    path.parent.mkdir(parents=True, exist_ok=True)
    if not path.exists() or path.read_text() != text:
        path.write_text(text)
PY
    data="${XDG_DATA_HOME:-$HOME/.local/share}"
    if command -v update-mime-database >/dev/null; then update-mime-database "$data/mime"; fi
    if command -v update-desktop-database >/dev/null; then update-desktop-database "$data/applications"; fi
    if command -v xdg-mime >/dev/null; then
        for mime in x-scheme-handler/serpantinum application/x-serpantinum-preset; do
            current="$(xdg-mime query default "$mime" 2>/dev/null || true)"
            [[ -n "$current" ]] || xdg-mime default serpantinum-url.desktop "$mime"
        done
    fi
    exit 0
fi

arg="${1:-}"
main="${MAIN_QML:-${SERPANTINUM_DIR:-$SCRIPT_DIR/..}/quickshell/Shell.qml}"
ipc() { exec "$qs" -p "$main" ipc call presets "$@"; }

if [[ "$arg" == serpantinum://preset/* ]]; then
    id="${arg#serpantinum://preset/}"
    id="${id%%[/?#]*}"
    [[ "$id" =~ ^[a-z0-9]{6,32}$ ]] || exit 1
    ipc install "$id"
fi

path="$arg"
if [[ "$path" == file://* ]]; then
    path="$(python3 -I - "$path" <<'PY'
from urllib.parse import unquote, urlsplit
import sys
u = urlsplit(sys.argv[1])
if u.netloc not in ('', 'localhost') or u.query or u.fragment:
    sys.exit(1)
p = unquote(u.path, errors='strict')
if '\0' in p or '\n' in p or '\r' in p:
    sys.exit(1)
print(p)
PY
    )" || exit 1
fi
[[ "${path,,}" == *.serp.zip ]] || exit 1
[[ "$path" != *$'\n'* && "$path" != *$'\r'* ]] || exit 1
path="$(realpath -e -- "$path")" || exit 1
[[ -f "$path" ]] || exit 1
ipc installFile "$path"
