#!/usr/bin/env bash
# Keep external Matugen configs authoritative; the built-in fallback only themes the shell.
set -euo pipefail

kind=$1
state=$2
palette=$3
user_config=$4
fallback=$5
shift 5
mkdir -p -- "$state" "$(dirname -- "$palette")"
work=$(mktemp -d "$state/.matugen.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT

atomic_write() {
    local target=$1 tmp
    tmp=$(mktemp "${target}.XXXXXXXX")
    if ! printf '%s\n' "$2" > "$tmp" || ! mv -f -- "$tmp" "$target"; then
        rm -f -- "$tmp"
        return 1
    fi
}

# A successful Matugen exit alone does not prove its external templates wrote
# the shell palette. Compare metadata (not just bytes: identical colors are valid).
palette_stamp() {
    stat -L --printf='%d:%i:%s:%y:%z' -- "$palette" 2>/dev/null || true
}

validate_palette() {
    python3 - "$1" <<'PYTHON'
import json, re, sys
with open(sys.argv[1], encoding="utf-8") as file:
    data = json.load(file)
if isinstance(data, dict) and "colors" in data:
    data = data["colors"]
if not isinstance(data, dict):
    raise ValueError("shell palette must be a JSON object")
# Match ThemeBackend's flat and wrapped color formats; partial palettes are supported.
def valid(value):
    if isinstance(value, dict):
        default = value.get("default")
        value = value.get("hex") or value.get("color") or (default.get("hex") if isinstance(default, dict) else None)
    return isinstance(value, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", value)
roles = ("base", "mantle", "crust", "text", "subtext0", "subtext1",
         "surface0", "surface1", "surface2", "overlay0", "overlay1", "overlay2",
         "blue", "sapphire", "peach", "green", "red", "mauve", "pink", "yellow",
         "maroon", "teal", "accent", "subtle", "highlight")
if not any(valid(data.get(role)) for role in roles):
    raise ValueError("shell palette contains no recognized valid color")
PYTHON
}

config=$user_config
case "$kind" in
    image)
        image=$1 mode=$2 scheme=$3
        if [[ ! -f "$config" ]]; then
            # TOML basic strings use the same escaping as JSON for ordinary paths.
            config=$work/config.toml
            python3 - "$fallback" "$work/colors.json" > "$config" <<'PY'
import json, sys
print('[config]\nreload_apps = false\n\n[templates.quickshell]')
print('input_path = ' + json.dumps(sys.argv[1], ensure_ascii=False))
print('output_path = ' + json.dumps(sys.argv[2], ensure_ascii=False))
PY
            (cd -- "$(dirname -- "$config")" && nice -n 15 matugen image "$image" -c "$config" -m "$mode" -t "$scheme" --source-color-index 0)
            validate_palette "$work/colors.json"
            atomic_write "$palette" "$(cat -- "$work/colors.json")"
        else
            before=$(palette_stamp)
            (cd -- "$(dirname -- "$config")" && nice -n 15 matugen image "$image" -c "$config" -m "$mode" -t "$scheme" --source-color-index 0)
            after=$(palette_stamp)
            if [[ -z "$after" || "$before" == "$after" ]]; then
                echo 'Matugen external config did not update the shell palette' >&2
                exit 1
            fi
        fi
        # Copy once and validate that exact snapshot before publishing the cache.
        # Never replace a previous valid cache with malformed external output.
        cp -- "$palette" "$work/published.json"
        validate_palette "$work/published.json"
        atomic_write "$state/qs_matugen_colors.json" "$(cat -- "$work/published.json")"
        ;;
    static)
        raw=$1 md3=$2
        printf '%s\n' "$raw" > "$work/static.json"
        validate_palette "$work/static.json"
        atomic_write "$palette" "$raw"
        if [[ -f "$config" ]]; then
            printf '%s\n' "$md3" > "$work/colors.json"
            (cd -- "$(dirname -- "$config")" && matugen -c "$config" json "$work/colors.json")
        fi
        ;;
    *) exit 2 ;;
esac

# App themes are opt-in and only publish separate snippets under shell state.
# A broken optional theme must not fail or retry a successful shell generation.
if [[ -n ${SERPANTINUM_APP_THEMES:-} || -e "$state/app-themes-selection.json" || -L "$state/app-themes-selection.json" ]]; then
    python3 "$(dirname -- "$0")/../theming/app_themes.py" \
        --state-dir "$state" --palette "$palette" || echo 'Optional app theme generation failed' >&2
fi
