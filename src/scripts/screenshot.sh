#!/usr/bin/env bash

EDIT_MODE=false
FULL_MODE=false
RECORD_MODE=false
SCAN_QR_MODE=false
OCR_MODE=false
GEOMETRY=""
DESK_VOL="1.0"
DESK_MUTE="false"
MIC_VOL="1.0"
MIC_MUTE="false"
MIC_DEVICE=""
VIDEO_BACKEND="gpu-screen-recorder"
TARGET_MON=""
ALL_MODE=false
WINDOW_MODE=false
WINDOW_ID=""
PICK_WINDOW=false
SELECT_MODE="default"
FROZEN=""
CROP=""
COPY_ONLY=false
SAVE_ONLY=false

while [[ "$#" -gt 0 ]]; do
    case $1 in
        --window-id|--frozen|--crop|--geometry|--desk-vol|--desk-mute|--mic-vol|--mic-mute|--mic-dev|--backend|--monitor)
            if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then
                printf 'Missing value for %s\n' "$1" >&2; exit 2
            fi ;;
    esac
    case $1 in
        --region) SELECT_MODE=manual; shift ;;
        --quick) SELECT_MODE=quick; shift ;;
        --video) SELECT_MODE=video; shift ;;
        --all) ALL_MODE=true; FULL_MODE=true; shift ;;
        --window) WINDOW_MODE=true; shift ;;
        --window-id) WINDOW_MODE=true; WINDOW_ID="$2"; shift 2 ;;
        --pick-window) PICK_WINDOW=true; shift ;;
        --frozen) FROZEN="$2"; shift 2 ;;
        --crop) CROP="$2"; shift 2 ;;
        --copy-only) COPY_ONLY=true; shift ;;
        --save-only) SAVE_ONLY=true; shift ;;
        --help|-h)
            cat <<'EOF'
Usage: serpantinum screenshot [--region | --quick | --full | --all | --window | --pick-window | --video] [--edit | --copy-only | --save-only | --ocr]
  --region       Select, move and resize; confirm manually.
  --quick        Select a new region and capture on release.
  --full         Capture the focused output (or --monitor NAME).
  --all          Capture all outputs.
  --window       Capture the focused Niri window (or --window-id ID).
  --pick-window  Choose a Niri window by title or application.
  --video        Open the recording selector or stop an active recording.
  --edit         Open the captured image in Satty.
  --ocr          Copy recognized text; without a capture mode, select a region.
Without a mode, open the screenshot selector using the configured confirmation preference.
EOF
            exit 0 ;;
        --edit) EDIT_MODE=true; shift ;;
        --full) FULL_MODE=true; shift ;;
        --record) RECORD_MODE=true; shift ;;
        --ocr) OCR_MODE=true; shift ;;
        --scan-qr) SCAN_QR_MODE=true; shift ;;
        --geometry) GEOMETRY="$2"; shift 2 ;;
        --desk-vol) DESK_VOL="$2"; shift 2 ;;
        --desk-mute) DESK_MUTE="$2"; shift 2 ;;
        --mic-vol) MIC_VOL="$2"; shift 2 ;;
        --mic-mute) MIC_MUTE="$2"; shift 2 ;;
        --mic-dev) MIC_DEVICE="$2"; shift 2 ;;
        --backend) VIDEO_BACKEND="$2"; shift 2 ;;
        --monitor) TARGET_MON="$2"; shift 2 ;;
        --verbose) shift ;;
        *) printf 'Unknown screenshot option: %s\n' "$1" >&2; exit 2 ;;
    esac
done

export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
SCRIPT_DIR="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
source "$SCRIPT_DIR/caching.sh"
source "$SCRIPT_DIR/i18n.sh"
qs_ensure_cache "screenshot"
qs_ensure_cache "recording"

xdg_user_dir() {
    local kind="$1" fallback="$2" var="XDG_${1}_DIR" dir line=""
    dir="${!var:-}"
    if [ -z "$dir" ] && command -v xdg-user-dir &>/dev/null; then
        dir="$(xdg-user-dir "$kind" 2>/dev/null)"
    fi
    if [ -z "${dir%/}" ] || [ "${dir%/}" = "$HOME" ]; then
        local dirs_file="${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs"
        if [ -f "$dirs_file" ]; then
            line="$(grep -m1 "^[[:space:]]*${var}[[:space:]]*=" "$dirs_file" 2>/dev/null || true)"
        fi
        if [ -n "$line" ]; then
            dir="${line#*=}"
            dir="${dir#\"}"
            dir="${dir%\"}"
            dir="${dir//\$\{HOME\}/$HOME}"
            dir="${dir//\$HOME/$HOME}"
        fi
    fi
    dir="${dir%/}"
    if [ -z "$dir" ] || [ "$dir" = "$HOME" ]; then dir="$HOME/$fallback"; fi
    printf '%s\n' "$dir"
}

CACHE_DIR="$QS_CACHE_RECORDING"
SAVE_DIR="$(xdg_user_dir PICTURES Pictures)/Screenshots"
RECORD_DIR="$(xdg_user_dir VIDEOS Videos)/Recordings"
umask 077
mkdir -p "$QS_RUN_SCREENSHOT" || exit 1

capture_error() {
    printf '%s\n' "$1" >&2
    notify-send -u critical -a "$(t "screenshot.notifications.system_app_name")" \
        "$(t "screenshot.notifications.capture_error_title")" "$1" 2>/dev/null || true
}

# A frozen frame is owned by the overlay until it transfers it to this process.
# Only accept private runtime frames produced by the screenshot selector.
if [[ -n "$FROZEN" ]]; then
    if [[ "$FROZEN" != "$QS_RUN_SCREENSHOT"/freeze_*.png || "${FROZEN#"$QS_RUN_SCREENSHOT"/}" == */* ]]; then
        capture_error "Invalid frozen frame path"; exit 2
    fi
    if [[ "$SCAN_QR_MODE" == false ]]; then trap 'rm -f -- "$FROZEN"' EXIT; fi
fi
if [[ "$COPY_ONLY" == true && "$SAVE_ONLY" == true ]]; then
    capture_error "Choose only one of --copy-only and --save-only"; exit 2
fi

if [[ "$OCR_MODE" == true ]]; then
    if [[ "$EDIT_MODE" == true || "$RECORD_MODE" == true || "$SCAN_QR_MODE" == true || "$COPY_ONLY" == true || "$SAVE_ONLY" == true || "$PICK_WINDOW" == true || "$SELECT_MODE" == video ]]; then
        capture_error "$(t "screenshot.notifications.ocr_conflict")"; exit 2
    fi
    SELECT_MODE=ocr
fi

SELECTOR=false
if [[ "$SCAN_QR_MODE" == false && "$RECORD_MODE" == false && "$FULL_MODE" == false && "$WINDOW_MODE" == false && "$PICK_WINDOW" == false && -z "$GEOMETRY" && -z "$FROZEN" ]]; then
    SELECTOR=true
fi

if [[ "$EDIT_MODE" == true && ( "$COPY_ONLY" == true || "$SAVE_ONLY" == true || "$PICK_WINDOW" == true || "$SELECT_MODE" == video ) || ( "$SELECTOR" == true || "$PICK_WINDOW" == true ) && ( "$COPY_ONLY" == true || "$SAVE_ONLY" == true ) ]]; then
    capture_error "Use delivery flags with immediate captures, or Ctrl+C / Ctrl+S in the region selector"; exit 2
fi

REQUIRED_CMDS=(notify-send jq)
if [[ "$OCR_MODE" == true ]]; then REQUIRED_CMDS+=(python3 tesseract wl-copy); fi
if [[ "$SELECTOR" == true || "$PICK_WINDOW" == true ]]; then
    REQUIRED_CMDS+=(quickshell flock)
fi
if [[ "$SELECTOR" == true && "$SELECT_MODE" != video ]]; then REQUIRED_CMDS+=(magick python3); fi
if [[ "$WINDOW_MODE" == true ]]; then
    REQUIRED_CMDS+=(python3)
elif [[ "$PICK_WINDOW" == false && "$RECORD_MODE" == false && -z "$FROZEN" && "$SELECT_MODE" != video ]]; then
    REQUIRED_CMDS+=(grim)
fi
if [[ "$SCAN_QR_MODE" == true ]]; then
    REQUIRED_CMDS+=(zbarimg python3)
elif [[ "$SELECTOR" == false && "$PICK_WINDOW" == false && "$RECORD_MODE" == false ]]; then
    [[ "$SAVE_ONLY" == false || "$EDIT_MODE" == true ]] && REQUIRED_CMDS+=(wl-copy)
    [[ "$EDIT_MODE" == true ]] && REQUIRED_CMDS+=(satty)
fi
if [[ -n "$FROZEN" ]]; then
    REQUIRED_CMDS+=(magick python3)
fi
MISSING_CMDS=()
for cmd in "${REQUIRED_CMDS[@]}"; do
    if ! command -v "$cmd" &> /dev/null; then
        MISSING_CMDS+=("$cmd")
    fi
done

if [ "$RECORD_MODE" = true ]; then
    if [[ "$VIDEO_BACKEND" != gpu-screen-recorder && "$VIDEO_BACKEND" != wf-recorder ]]; then
        capture_error "Unsupported recording backend"; exit 2
    fi
    if ! command -v pactl &>/dev/null; then MISSING_CMDS+=(pactl); fi
    if ! command -v "$VIDEO_BACKEND" &> /dev/null; then
        MISSING_CMDS+=("$VIDEO_BACKEND")
    fi
fi

if [ ${#MISSING_CMDS[@]} -ne 0 ]; then
    notif_app="$(t "screenshot.notifications.system_app_name")"
    notif_title="$(t "screenshot.notifications.missing_deps_title")"
    notif_body="$(t "screenshot.notifications.missing_deps_body" "cmds=${MISSING_CMDS[*]}")"
    printf '%s: %s\n' "$notif_title" "$notif_body" >&2
    notify-send -u critical -a "$notif_app" "$notif_title" "$notif_body" 2>/dev/null || true
    exit 1
fi

if [[ "$SELECTOR" == true && ( "$SELECT_MODE" == video || ( "$SELECT_MODE" == default && "$EDIT_MODE" == false ) ) || "$RECORD_MODE" == true ]] && [ -f "$CACHE_DIR/rec_pid" ]; then
    REC_PID=$(cat "$CACHE_DIR/rec_pid" 2>/dev/null)
    FINAL_FILE=$(cat "$CACHE_DIR/final_file" 2>/dev/null)
    
    if [ -n "$REC_PID" ] && kill -0 "$REC_PID" 2>/dev/null; then
        [ -f "$CACHE_DIR/processing.lock" ] && exit 0
        touch "$CACHE_DIR/processing.lock"
        
        kill -SIGINT "$REC_PID" 2>/dev/null
        timeout=30
        while kill -0 "$REC_PID" 2>/dev/null && [ $timeout -gt 0 ]; do
            sleep 0.1
            timeout=$((timeout - 1))
        done
        kill -9 "$REC_PID" 2>/dev/null
        
        if [ -f "$FINAL_FILE" ]; then
            (
                find "$QS_RUN_SCREENSHOT" -maxdepth 1 -name 'thumb_*.png' -mmin +10 -delete 2>/dev/null
                VIDEO_THUMB="$QS_RUN_SCREENSHOT/thumb_$$.png"
                if command -v ffmpeg &> /dev/null; then
                    ffmpeg -ss 00:00:00.500 -i "$FINAL_FILE" -vframes 1 "$VIDEO_THUMB" -y &>/dev/null
                    NOTIF_ICON="$VIDEO_THUMB"
                else
                    NOTIF_ICON=""
                fi
                notif_app="$(t "screenshot.notifications.recorder_app_name")"
                notif_action="$(t "screenshot.notifications.open_folder")"
                notif_title="$(t "screenshot.notifications.recording_saved_title")"
                notif_body="$(t "screenshot.notifications.recording_saved_body" "file=$(basename "$FINAL_FILE")" "folder=$RECORD_DIR")"
                # The shell opens the folder from the open-folder: action id,
                # so this sender must not wait for a click that may never come
                # (notify-send -A implies --wait; bound it).
                timeout 20 notify-send -a "$notif_app" -i "$NOTIF_ICON" -h "string:image-path:$NOTIF_ICON" -A "open-folder:$(jq -rn --arg p "$RECORD_DIR" '$p | @uri')=$notif_action" "$notif_title" "$notif_body" >/dev/null
            ) &
        else
            notif_app="$(t "screenshot.notifications.recorder_app_name")"
            notif_title="$(t "screenshot.notifications.recording_error_title")"
            notif_body="$(t "screenshot.notifications.recording_error_body")"
            notify-send -a "$notif_app" "$notif_title" "$notif_body"
        fi
        rm -f "$CACHE_DIR/processing.lock" "$CACHE_DIR/rec_pid" "$CACHE_DIR/final_file" "$CACHE_DIR/rec_start_epoch"
        exit 0
    else
        rm -f "$CACHE_DIR/processing.lock" "$CACHE_DIR/rec_pid" "$CACHE_DIR/final_file" "$CACHE_DIR/rec_start_epoch"
    fi
fi

get_active_monitor() {
    local mon=""
    if [[ -n "${NIRI_SOCKET:-}" ]]; then
        niri msg -j focused-output 2>/dev/null | jq -er '.name // empty'
        return
    fi
    if command -v hyprctl &>/dev/null; then
        mon=$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused == true) | .name' 2>/dev/null)
        if [ -z "$mon" ] || [ "$mon" = "null" ]; then
            mon=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.monitor // empty' 2>/dev/null)
        fi
    fi
    if [ -z "$mon" ] && command -v niri &>/dev/null; then
        mon=$(niri msg -j focused-output 2>/dev/null | jq -r '.name // empty' 2>/dev/null)
        if [ -z "$mon" ] || [ "$mon" = "null" ]; then
            mon=$(niri msg -j outputs 2>/dev/null | jq -r 'to_entries[]? | select(.value.is_focused == true) | .value.name // .key' 2>/dev/null)
        fi
    fi
    if [ -z "$mon" ] && command -v swaymsg &>/dev/null; then
        mon=$(swaymsg -t get_outputs 2>/dev/null | jq -r '.[] | select(.focused == true) | .name' 2>/dev/null)
    fi
    if [ -z "$mon" ] || [ "$mon" = "null" ]; then
        if [ -f "$SCRIPT_DIR/monitors_detect.sh" ]; then
            mon=$(bash "$SCRIPT_DIR/monitors_detect.sh" 2>/dev/null | head -n 1)
        fi
    fi
    echo "$mon"
}

if [[ "$PICK_WINDOW" == true ]]; then
    if [[ -z "${NIRI_SOCKET:-}" ]]; then capture_error "Window capture requires Niri"; exit 1; fi
    (
        flock -n 9 || exit 0
        quickshell -p "$MAIN_QML" ipc call screenshotOverlay openWindowPicker
    ) 9>"$QS_RUN_SCREENSHOT/selector.lock"
    exit $?
fi

if [[ -z "$TARGET_MON" && "$WINDOW_MODE" == false && "$ALL_MODE" == false && -z "$FROZEN" && ( "$SELECTOR" == true || "$FULL_MODE" == true || "$RECORD_MODE" == true ) ]]; then
    TARGET_MON=$(get_active_monitor)
fi
if [[ -z "$TARGET_MON" && ( "$SELECTOR" == true || ( "$FULL_MODE" == true && "$ALL_MODE" == false ) ) ]]; then
    capture_error "Could not determine focused output"; exit 1
fi

if [[ "$SELECTOR" == true ]]; then
    # Serialize capture + IPC handoff. The shell rejects a second active selector.
    exec 9>"$QS_RUN_SCREENSHOT/selector.lock"
    flock -n 9 || exit 0
    PREFS="$QS_STATE_SCREENSHOT/audio_prefs"
    if [ -f "$PREFS" ]; then
        IFS=',' read -r QS_DESK_VOL QS_DESK_MUTE QS_MIC_VOL QS_MIC_MUTE QS_MIC_DEV < "$PREFS"
    else
        QS_DESK_VOL="1.0"; QS_DESK_MUTE="false"; QS_MIC_VOL="1.0"; QS_MIC_MUTE="false"; QS_MIC_DEV=""
    fi

    CACHE_FILE="$QS_CACHE_SCREENSHOT/geometry"
    VIDEO_CACHE_FILE="$QS_CACHE_SCREENSHOT/geometry_video"
    BACKEND_CACHE_FILE="$QS_CACHE_SCREENSHOT/video_backend"
    [ -f "$CACHE_FILE" ] && QS_CACHED_GEOM=$(cat "$CACHE_FILE") || QS_CACHED_GEOM=""
    [ -f "$VIDEO_CACHE_FILE" ] && QS_CACHED_VIDEO_GEOM=$(cat "$VIDEO_CACHE_FILE") || QS_CACHED_VIDEO_GEOM=""
    [ -f "$BACKEND_CACHE_FILE" ] && QS_CACHED_BACKEND=$(cat "$BACKEND_CACHE_FILE") || QS_CACHED_BACKEND="gpu-screen-recorder"

    QS_CACHED_MODE=false
    [[ "$SELECT_MODE" == video ]] && QS_CACHED_MODE=true
    [[ "$SELECT_MODE" == quick ]] && QS_CACHED_GEOM=""
    [[ "$EDIT_MODE" == true ]] && SELECT_MODE=manual

    FREEZE_IMG=""
    if [[ "$QS_CACHED_MODE" == false ]]; then
        FREEZE_IMG=$(mktemp "$QS_RUN_SCREENSHOT/freeze_XXXXXXXX.png") || exit 1
        if ! grim -o "$TARGET_MON" -l 0 "$FREEZE_IMG" || [[ ! -s "$FREEZE_IMG" ]]; then
            rm -f -- "$FREEZE_IMG"
            capture_error "Could not capture output $TARGET_MON"; exit 1
        fi
    fi

    QS_AUDIO_PREFS="${QS_DESK_VOL},${QS_DESK_MUTE},${QS_MIC_VOL},${QS_MIC_MUTE},${QS_MIC_DEV}"

    if ! quickshell -p "$MAIN_QML" ipc call screenshotOverlay openSelector "$FREEZE_IMG" "$EDIT_MODE" "$QS_AUDIO_PREFS" "$QS_CACHED_GEOM" "$QS_CACHED_VIDEO_GEOM" "$QS_CACHED_MODE" "$QS_CACHED_BACKEND" "$TARGET_MON" "$SELECT_MODE"; then
        [[ -n "$FREEZE_IMG" ]] && rm -f -- "$FREEZE_IMG"
        capture_error "Could not open screenshot selector"; exit 1
    fi
    exit 0
fi

if [ "$SCAN_QR_MODE" = true ]; then
    RES_FILE="$QS_RUN_SCREENSHOT/qr_result"
    export DEBUG_LOG="$QS_LOG_DIR/qr_debug.log"
    rm -f "$RES_FILE" "$DEBUG_LOG"
    
    TMP_IMG=$(mktemp "$QS_RUN_SCREENSHOT/qr_temp_XXXXXXXX.png") || exit 1
    trap 'rm -f -- "$TMP_IMG"' EXIT
    if [[ -n "$FROZEN" ]]; then
        # QR borrows the frame; the overlay retains ownership.
        python3 "$SCRIPT_DIR/screenshot_capture.py" crop "$FROZEN" "$TMP_IMG" "$CROP" || { echo '0,0,0,0|||NOT_FOUND' > "$RES_FILE"; exit 1; }
    else
        grim -l 0 -g "$GEOMETRY" "$TMP_IMG"
    fi
    
    export XML_OUT=$(zbarimg --xml -q "$TMP_IMG" 2>>"$DEBUG_LOG")
    if [ -n "$XML_OUT" ]; then
        python3 << 'EOF' > "$RES_FILE"
import os, sys, logging, re
import xml.etree.ElementTree as ET
debug_log = os.environ.get("DEBUG_LOG", "/tmp/qs_qr_debug.log")
logging.basicConfig(filename=debug_log, level=logging.DEBUG, format="%(asctime)s - %(levelname)s - %(message)s")
raw_xml = os.environ.get("XML_OUT", "")
if not raw_xml.strip():
    print("0,0,0,0|||ERROR: Empty output from zbarimg. See log.")
    sys.exit(0)
try:
    xml_clean = re.sub(r'\sxmlns="[^"]+"', '', raw_xml)
    xml_clean = re.sub(r"\sxmlns='[^']+'", '', xml_clean)
    tree = ET.fromstring(xml_clean)
    found_any = False
    for elem in tree.iter():
        if elem.tag.endswith('symbol'):
            found_any = True
            data_text = ''
            min_x, min_y, max_x, max_y = float('inf'), float('inf'), -float('inf'), -float('inf')
            for child in elem:
                if child.tag.endswith('data'):
                    data_text = child.text if child.text else ''
                elif child.tag.endswith('polygon'):
                    pts_str = child.get('points', '')
                    if pts_str:
                        pt_pairs = pts_str.replace('+', '').split(' ')
                        for pair in pt_pairs:
                            if ',' in pair:
                                try:
                                    x_str, y_str = pair.split(',')
                                    x, y = int(x_str), int(y_str)
                                    min_x = min(min_x, x)
                                    max_x = max(max_x, x)
                                    min_y = min(min_y, y)
                                    max_y = max(max_y, y)
                                except ValueError:
                                    pass
            if min_x == float('inf'): min_x, min_y, max_x, max_y = 0, 0, 0, 0
            w, h = max_x - min_x, max_y - min_y
            encoded = data_text.replace('\\', '\\\\').replace('\n', '\\n').replace('\r', '')
            print(f"{int(min_x)},{int(min_y)},{int(w)},{int(h)}|||{encoded}")
    if not found_any: print("0,0,0,0|||NOT_FOUND")
except Exception as e:
    print(f"0,0,0,0|||ERROR: XML Parse failure: {e}. Check log.")
EOF
    else
        echo -e "0,0,0,0|||NOT_FOUND" > "$RES_FILE"
    fi
    rm -f "$TMP_IMG"
    exit 0
fi

unique_path() {
    local base="${1%.*}" ext="${1##*.}" candidate="$1" n=1
    while [ -e "$candidate" ]; do
        candidate="$base-$n.$ext"
        n=$((n + 1))
    done
    printf '%s' "$candidate"
}

time=$(date +'%Y-%m-%d-%H%M%S-%N')
FILENAME="$(unique_path "$SAVE_DIR/Screenshot_$time.png")"
VID_FILENAME="$(unique_path "$RECORD_DIR/Recording_$time.mp4")"

if [[ "$FULL_MODE" == true || "$WINDOW_MODE" == true || -n "$GEOMETRY" || -n "$FROZEN" ]]; then
    if [ "$RECORD_MODE" = true ]; then
        mkdir -p "$RECORD_DIR" || exit 1
        if [ "$VIDEO_BACKEND" = "wf-recorder" ]; then
            WF_ARGS=(-f "$VID_FILENAME")
            if [ -n "$GEOMETRY" ]; then
                WF_ARGS+=(-g "$GEOMETRY")
            elif [ -n "$TARGET_MON" ]; then
                WF_ARGS+=(-o "$TARGET_MON")
            fi
            if [ "$DESK_MUTE" != "true" ]; then
                DESK_SINK=$(pactl get-default-sink 2>/dev/null)
                if [ -n "$DESK_SINK" ]; then
                    WF_ARGS+=(--audio="${DESK_SINK}.monitor")
                else
                    WF_ARGS+=(--audio)
                fi
            elif [ "$MIC_MUTE" != "true" ]; then
                if [ -n "$MIC_DEVICE" ] && [ "$MIC_DEVICE" != "null" ]; then
                    MIC_DEV="$MIC_DEVICE"
                else
                    MIC_DEV=$(pactl get-default-source 2>/dev/null)
                fi
                if [ -n "$MIC_DEV" ]; then
                    WF_ARGS+=(--audio="$MIC_DEV")
                else
                    WF_ARGS+=(--audio)
                fi
            fi
            wf-recorder "${WF_ARGS[@]}" > /dev/null 2>&1 &
            REC_PID=$!
        else
            GSR_ARGS=(-w "${TARGET_MON:-screen}" -c "mp4" -f "60" -ac "aac")
            if [ "$DESK_MUTE" != "true" ]; then
                DESK_SINK=$(pactl get-default-sink 2>/dev/null)
                if [ -n "$DESK_SINK" ]; then
                    GSR_ARGS+=(-a "${DESK_SINK}.monitor")
                else
                    GSR_ARGS+=(-a "default_output")
                fi
            fi
            if [ "$MIC_MUTE" != "true" ]; then
                if [ -n "$MIC_DEVICE" ] && [ "$MIC_DEVICE" != "null" ]; then
                    MIC_DEV="$MIC_DEVICE"
                else
                    MIC_DEV=$(pactl get-default-source 2>/dev/null)
                fi
                if [ -n "$MIC_DEV" ]; then
                    GSR_ARGS+=(-a "$MIC_DEV")
                else
                    GSR_ARGS+=(-a "default_input")
                fi
            fi
            gpu-screen-recorder "${GSR_ARGS[@]}" -o "$VID_FILENAME" > /dev/null 2>&1 &
            REC_PID=$!
        fi
        date +%s > "$CACHE_DIR/rec_start_epoch"
        echo "$VID_FILENAME" > "$CACHE_DIR/final_file"
        echo "$REC_PID" > "$CACHE_DIR/rec_pid"
        notif_app="$(t "screenshot.notifications.recorder_app_name")"
        notif_title="$(t "screenshot.notifications.recording_started_title")"
        notif_body="$(t "screenshot.notifications.recording_started_body")"
        notify-send -a "$notif_app" "$notif_title" "$notif_body"
        exit 0
    fi

    # All photo modes converge here. Capture once, then deliver the result.
    TMP_SCREENSHOT=$(mktemp "$QS_RUN_SCREENSHOT/capture_XXXXXXXX.png") || exit 1
    trap 'rm -f -- "$TMP_SCREENSHOT"; [[ -z "$FROZEN" ]] || rm -f -- "$FROZEN"' EXIT
    if [[ -n "$FROZEN" ]]; then
        python3 "$SCRIPT_DIR/screenshot_capture.py" crop "$FROZEN" "$TMP_SCREENSHOT" "$CROP"
    elif [[ "$WINDOW_MODE" == true ]]; then
        python3 "$SCRIPT_DIR/screenshot_capture.py" window "$TMP_SCREENSHOT" "$WINDOW_ID"
    elif [[ -n "$GEOMETRY" ]]; then
        grim -l 0 -g "$GEOMETRY" "$TMP_SCREENSHOT"
    elif [[ "$ALL_MODE" == true ]]; then
        grim -l 0 "$TMP_SCREENSHOT"
    else
        grim -o "$TARGET_MON" -l 0 "$TMP_SCREENSHOT"
    fi
    if [[ $? != 0 || ! -s "$TMP_SCREENSHOT" ]]; then
        capture_error "$(t "screenshot.notifications.capture_error_body")"; exit 1
    fi

    if [[ "$OCR_MODE" == true ]]; then
        OCR_TEXT=$(python3 "$SCRIPT_DIR/screenshot_ocr.py" "$TMP_SCREENSHOT" "$(get_current_language)")
        OCR_STATUS=$?
        case "$OCR_STATUS" in
            0)
                printf '%s' "$OCR_TEXT" | wl-copy --type 'text/plain;charset=utf-8' || { capture_error "$(t "screenshot.notifications.ocr_clipboard_error")"; exit 1; }
                notify-send -a "$(t "screenshot.notifications.screenshot_app_name")" "$(t "screenshot.notifications.ocr_copied_title")" || true
                exit 0 ;;
            3)
                notify-send -a "$(t "screenshot.notifications.screenshot_app_name")" "$(t "screenshot.notifications.ocr_empty_title")" || true
                exit 0 ;;
            *) capture_error "$(t "screenshot.notifications.ocr_failed_body")"; exit 1 ;;
        esac
    fi

    if [[ "$EDIT_MODE" == true ]]; then
        mkdir -p "$SAVE_DIR" || exit 1
        # Satty owns the editor's save/copy actions. Do not publish an uncropped
        # image or manufacture a success notification if the editor is cancelled.
        GSK_RENDERER=gl satty --filename "$TMP_SCREENSHOT" --output-filename "$FILENAME" --init-tool brush --copy-command "wl-copy --type image/png" || exit 1
        [[ -s "$FILENAME" ]] || exit 0
    elif [[ "$COPY_ONLY" == false ]]; then
        mkdir -p "$SAVE_DIR" || exit 1
        cp -- "$TMP_SCREENSHOT" "$FILENAME" || exit 1
    fi

    if [[ "$COPY_ONLY" == true ]]; then
        wl-copy --type image/png < "$TMP_SCREENSHOT" || { capture_error "Clipboard write failed"; exit 1; }
        notify-send -a "$(t "screenshot.notifications.screenshot_app_name")" "$(t "screenshot.notifications.copied_title")"
        exit 0
    fi
    if [[ "$SAVE_ONLY" == false ]]; then
        wl-copy --type image/png < "$FILENAME" || { capture_error "Clipboard write failed; image saved at $FILENAME"; exit 1; }
    fi
    (
        notif_app="$(t "screenshot.notifications.screenshot_app_name")"
        notif_action="$(t "screenshot.notifications.open_folder")"
        notif_title="$(t "screenshot.notifications.screenshot_saved_title")"
        notif_body="$(t "screenshot.notifications.screenshot_saved_body" "file=$(basename "$FILENAME")" "folder=$SAVE_DIR")"
        timeout 20 notify-send -a "$notif_app" -i "$FILENAME" -h "string:image-path:$FILENAME" -A "open-folder:$(jq -rn --arg p "$SAVE_DIR" '$p | @uri')=$notif_action" "$notif_title" "$notif_body" >/dev/null
    ) &
    exit 0
fi
