#!/usr/bin/env bash
# Run regression suites without installing or launching the live desktop shell.
set -u
cd -- "$(dirname -- "$0")/.." || exit 1
mode=${1:---offline}
if [[ $# -gt 1 || ( $mode != --offline && $mode != --runtime ) ]]; then
    echo "Usage: $0 [--offline|--runtime]" >&2
    exit 2
fi
if [[ $mode == --runtime ]] && ! command -v qs >/dev/null; then
    echo 'Runtime validation requires qs and its Qt plugins; no runtime tests executed.' >&2
    exit 2
fi
failed=0
run() {
    printf '\n==> %s\n' "$*"
    if ! "$@"; then
        echo "FAILED: $*" >&2
        failed=1
    fi
}
run node --test tests/*.test.cjs
run python3 -B tests/screenshot-capture.test.py
run python3 -B src/quickshell/quickactions/actions/music/tests/test_music.py MusicTests
run python3 -B tests/core-sysinfo.test.py
run python3 -B tests/app-themes.test.py
run python3 -B tests/app-theming-manager.test.py
run python3 -B tests/native-audio.test.py
run python3 -B src/scripts/wallpaper/test_safe_fetch.py
run python3 -B src/scripts/wallpaper/test_search_worker.py
run git diff --check
run git diff --cached --check
if [[ $mode == --runtime ]]; then
    for test in dropshelf-fileview dropshelf-runtime expose-runtime quickactions-runtime sysinfo-runtime; do
        run python3 -B "tests/$test.test.py"
    done
    run python3 -B src/quickshell/quickactions/actions/music/tests/test_music.py MusicQmlTests
else
    echo 'SKIPPED: six offscreen QML suites (use --runtime).'
fi
if (( failed )); then exit 1; fi
echo 'Selected integration suites passed. Live Wayland acceptance remains separate.'
