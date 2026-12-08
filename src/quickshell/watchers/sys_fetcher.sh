#!/usr/bin/env bash
# Nine pipe-separated fields: cpu|ram%|ramGB|temp|rx B/s|tx B/s|disk%|diskUsedGB|diskTotalGB.
# Based on upstream 011db22/70e1131/d999795: one fetcher, no per-tick cache writes.
# The first measurement has a short baseline; subsequent measurements use elapsed monotonic time.
export LC_ALL=C

declare -A prev_rx=() prev_tx=()
read_counters() {
    local cpu_id u n s i io ir so st rest line iface r t uptime seconds fraction
    read -r cpu_id u n s i io ir so st rest < /proc/stat
    cpu_total=$((u + n + s + i + io + ir + so + st))
    cpu_idle=$i
    read -r uptime rest < /proc/uptime
    seconds=${uptime%.*}; fraction=${uptime#*.}
    now_cs=$((10#$seconds * 100 + 10#$fraction))
    declare -gA current_rx=() current_tx=()
    while IFS= read -r line; do
        [[ $line == *:* ]] || continue
        iface=${line%%:*}; iface=${iface//[[:space:]]/}
        # Match the upstream physical Ethernet/Wi-Fi interface convention.
        [[ $iface == e* || $iface == w* ]] || continue
        read -r r _ _ _ _ _ _ _ t rest <<< "${line#*:}"
        [[ $r =~ ^[0-9]+$ && $t =~ ^[0-9]+$ ]] || continue
        current_rx["$iface"]=$r; current_tx["$iface"]=$t
    done < /proc/net/dev
}

remember_counters() {
    prev_total=$cpu_total; prev_idle=$cpu_idle; prev_cs=$now_cs
    prev_rx=(); prev_tx=()
    local iface
    for iface in "${!current_rx[@]}"; do
        prev_rx["$iface"]=${current_rx[$iface]}
        prev_tx["$iface"]=${current_tx[$iface]}
    done
}

compute_rates() {
    local total=$((cpu_total - prev_total)) idle=$((cpu_idle - prev_idle)) elapsed=$((now_cs - prev_cs))
    CPU_USAGE=0; RX_RATE=0; TX_RATE=0
    if (( total > 0 && idle >= 0 && idle <= total )); then
        CPU_USAGE=$((100 * (total - idle) / total))
    fi
    (( elapsed > 0 )) || return 0
    local iface rx=0 tx=0
    for iface in "${!current_rx[@]}"; do
        # New, removed or reset interfaces must not generate a rate spike.
        [[ -v 'prev_rx[$iface]' && -v 'prev_tx[$iface]' ]] || continue
        if (( current_rx[$iface] >= prev_rx[$iface] )); then
            rx=$((rx + current_rx[$iface] - prev_rx[$iface]))
        fi
        if (( current_tx[$iface] >= prev_tx[$iface] )); then
            tx=$((tx + current_tx[$iface] - prev_tx[$iface]))
        fi
    done
    RX_RATE=$((rx * 100 / elapsed)); TX_RATE=$((tx * 100 / elapsed))
}

read_mem() {
    local key val
    TOTAL_MEM=0
    AVAIL_MEM=0
    while IFS=":" read -r key val; do
        case "$key" in
            MemTotal)
                val="${val% kB}"
                TOTAL_MEM="${val//[[:space:]]/}"
                ;;
            MemAvailable)
                val="${val% kB}"
                AVAIL_MEM="${val//[[:space:]]/}"
                ;;
        esac
        [ "$TOTAL_MEM" -gt 0 ] && [ "$AVAIL_MEM" -gt 0 ] && break
    done < /proc/meminfo

    local used=$((TOTAL_MEM - AVAIL_MEM))
    (( used < 0 )) && used=0
    if [ "$TOTAL_MEM" -gt 0 ]; then
        RAM_PCT=$(( 100 * used / TOTAL_MEM ))
        RAM_GB="$(( used / 1048576 )).$(( (used % 1048576) * 10 / 1048576 ))"
    else
        RAM_PCT=0
        RAM_GB="0.0"
    fi
}

# Sets TEMP_PATH to the CPU temperature input, or leaves it empty.
find_temp_path() {
    local hwmon hwmon_name tz tz_type
    TEMP_PATH=""
    for hwmon in /sys/class/hwmon/hwmon*; do
        [ -f "$hwmon/name" ] || continue
        read -r hwmon_name < "$hwmon/name" 2>/dev/null
        case "$hwmon_name" in
            coretemp|k10temp|zenpower|cpu_thermal|bcm2835_thermal)
                if [ -f "$hwmon/temp1_input" ]; then
                    TEMP_PATH="$hwmon/temp1_input"
                    return
                fi
                ;;
        esac
    done

    for tz in /sys/class/thermal/thermal_zone*; do
        [ -f "$tz/type" ] || continue
        read -r tz_type < "$tz/type" 2>/dev/null
        case "$tz_type" in
            x86_pkg_temp|cpu_thermal|cpu-thermal)
                TEMP_PATH="$tz/temp"
                return
                ;;
        esac
    done

    if [ -r /sys/class/hwmon/hwmon0/temp1_input ]; then
        TEMP_PATH=/sys/class/hwmon/hwmon0/temp1_input
    elif [ -r /sys/class/thermal/thermal_zone0/temp ]; then
        TEMP_PATH=/sys/class/thermal/thermal_zone0/temp
    fi
}

read_temp() {
    local raw=""
    [ -n "$TEMP_PATH" ] && read -r raw < "$TEMP_PATH" 2>/dev/null
    [[ $raw =~ ^-?[0-9]+$ ]] || raw=0
    if (( raw > 1000 || raw < -1000 )); then
        TEMP=$((raw / 1000))
    else
        TEMP=${raw:-0}
    fi
}

update_disk() {
    read -r DISK_PCT DISK_USED_GB DISK_TOTAL_GB <<< "$(df -Plk -x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs -x iso9660 2>/dev/null | awk '
    NR > 1 && $1 !~ /^\/dev\/loop/ && $1 != "udev" && $1 != "none" {
        if (!seen[$1]++) {
            total += $2
            used += $3
        }
    }
    END {
        if (total > 0) {
            pct = int((used / total) * 100 + 0.5)
            printf "%d %.1f %.1f\n", pct, used / 1048576, total / 1048576
        } else {
            print "0 0.0 0.0"
        }
    }')"
    DISK_PCT=${DISK_PCT:-0}
    DISK_USED_GB=${DISK_USED_GB:-0.0}
    DISK_TOTAL_GB=${DISK_TOTAL_GB:-0.0}
    DISK_TIME=$NOW
}

print_usage() {
    printf '%s|%s|%s|%s|%s|%s|%s|%s|%s\n' "$CPU_USAGE" "$RAM_PCT" "$RAM_GB" "$TEMP" "$RX_RATE" "$TX_RATE" "$DISK_PCT" "$DISK_USED_GB" "$DISK_TOTAL_GB"
}

main() {
    local interval=0.5
    if [[ ${1:-} == --stream ]]; then
        interval=${2:-2}
        [[ $interval =~ ^([0-9]+)(\.[0-9]+)?$ && $interval =~ [1-9] ]] || return 2
    elif [[ $# -ne 0 ]]; then
        return 2
    fi
    # An open pipe with no writer data provides a builtin timeout without a sleep fork per tick.
    exec {sleep_fd}<> <(:)
    find_temp_path
    read_counters
    remember_counters
    NOW=$((now_cs / 100))
    update_disk
    read -r -t 0.5 -u "$sleep_fd" || :
    while :; do
        read_counters
        compute_rates
        remember_counters
        NOW=$((now_cs / 100))
        read_mem
        read_temp
        if (( NOW - DISK_TIME >= 60 )); then update_disk; fi
        print_usage || return 0
        [[ ${1:-} == --stream ]] || return 0
        read -r -t "$interval" -u "$sleep_fd" || :
    done
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    # Keep the original collector as the default. Only stream consumers opt in.
    if [[ ${SERPANTINUM_SYSINFO_BACKEND:-} == core && ${1:-} == --stream && $# -le 2 ]] \
        && [[ ${2:-2} =~ ^([0-9]+)(\.[0-9]+)?$ && ${2:-2} =~ [1-9] ]] \
        && command -v python3 >/dev/null 2>&1; then
        exec python3 "$(dirname -- "$0")/core_sysinfo.py" "$0" "${2:-2}"
    fi
    main "$@"
fi
