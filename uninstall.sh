#!/system/bin/sh
# GT 30 PRO CYBER PRIME — uninstall.sh (v2.3.0)
# Author: CYBERxEVO
# Full marker-based rollback (Rust + shell fallback). Zero app/service removals.

STATE_DIR="/data/local/tmp/cyber_prime"
MARKER_DIR="$STATE_DIR/markers"
PID_FILE="$STATE_DIR/service.pid"
NOTIF_TAG_SYS="gt30pro_cyber_prime_v1"
NOTIF_TAG_LIVE="gt30pro_cyber_prime_live"
TERMUX_NOTIF_ID="3030"
BRAND_TITLE="GT 30 PRO CYBER PRIME"

if [ -f "$PID_FILE" ]; then
    OLD_PID=$(cat "$PID_FILE" 2>/dev/null)
    [ -n "$OLD_PID" ] && [ -d "/proc/$OLD_PID" ] && kill "$OLD_PID" >/dev/null 2>&1
    sleep 1
fi

if [ -f "$STATE_DIR/fg_watch.pid" ]; then
    FG_PID=$(cat "$STATE_DIR/fg_watch.pid" 2>/dev/null)
    [ -n "$FG_PID" ] && [ -d "/proc/$FG_PID" ] && kill "$FG_PID" >/dev/null 2>&1
fi

if [ -x "$STATE_DIR/cyber_prime_d" ]; then
    "$STATE_DIR/cyber_prime_d" ctl uninstall_rollback >/dev/null 2>&1
fi

_restore_setting() {
    local ns="$1" key="$2" marker="$MARKER_DIR/${ns}.${key}" orig
    [ -f "$marker" ] || return 0
    orig=$(cat "$marker" 2>/dev/null)
    if [ -z "$orig" ] || [ "$orig" = "null" ]; then
        settings delete "$ns" "$key" >/dev/null 2>&1
    else
        settings put "$ns" "$key" "$orig" >/dev/null 2>&1
    fi
}

_restore_setting global enable_diskstats_logging
_restore_setting global activity_starts_logging_enabled
_restore_setting global foreground_service_starts_logging_enabled

if [ -f "$MARKER_DIR/bg_consts_active" ]; then
    _restore_setting global activity_manager_constants
    _restore_setting global job_scheduler_constants
    _restore_setting global app_standby_constants
    rm -f "$MARKER_DIR/bg_consts_active"
fi

if [ -f "$MARKER_DIR/dnd_active" ]; then
    cmd notification set_dnd off >/dev/null 2>&1
    rm -f "$MARKER_DIR/dnd_active"
fi

if [ -f "$MARKER_DIR/display_pref_active" ]; then
    cmd display clear-user-preferred-display-mode 0 >/dev/null 2>&1
    rm -f "$MARKER_DIR/display_pref_active"
fi

if [ -f "$MARKER_DIR/rr_override_active" ]; then
    _restore_setting system peak_refresh_rate
    _restore_setting system min_refresh_rate
    _restore_setting system tran_need_recovery_refresh_rate
    _restore_setting system tran_refresh_mode
    rm -f "$MARKER_DIR/rr_override_active"
fi

if [ -f "$MARKER_DIR/cpuboost_active" ] || [ -f "$MARKER_DIR/system.tran_cpupower_mode" ]; then
    _restore_setting system tran_cpupower_mode
    rm -f "$MARKER_DIR/cpuboost_active"
fi

if [ -d "$MARKER_DIR" ]; then
    for pf in "$MARKER_DIR"/prop.*; do
        [ -f "$pf" ] || continue
        prop="${pf##*/prop.}"
        orig=$(cat "$pf" 2>/dev/null)
        if [ "$orig" = "__EMPTY__" ] || [ -z "$orig" ]; then
            setprop "$prop" "" >/dev/null 2>&1
        else
            setprop "$prop" "$orig" >/dev/null 2>&1
        fi
    done
fi

if cmd game help 2>&1 | grep -qi 'Game manager'; then
    for f in "$STATE_DIR/touched_interventions.txt" "$STATE_DIR/touched_temp_interventions.txt"; do
        if [ -f "$f" ]; then
            while IFS= read -r pkg; do
                [ -n "$pkg" ] && cmd game reset "$pkg" >/dev/null 2>&1
            done < "$f"
        fi
    done
    if [ -f "$STATE_DIR/touched_games.txt" ]; then
        while IFS= read -r pkg; do
            [ -n "$pkg" ] && cmd game mode standard "$pkg" >/dev/null 2>&1
        done < "$STATE_DIR/touched_games.txt"
    fi
fi

{
    cmd looper_stats enable
    logcat -G 256k
} >/dev/null 2>&1

for tag in "$NOTIF_TAG_LIVE" "$NOTIF_TAG_SYS"; do
    key="0|com.android.shell|2020|$tag|2000"
    if command -v su >/dev/null 2>&1; then
        su -lp 2000 -c "cmd notification cancel $tag >/dev/null 2>&1 || cmd notification snooze --for 86400000 '$key' >/dev/null 2>&1" >/dev/null 2>&1
    else
        cmd notification snooze --for 86400000 "$key" >/dev/null 2>&1
    fi
done

if command -v termux-notification-remove >/dev/null 2>&1; then
    termux-notification-remove "$TERMUX_NOTIF_ID" >/dev/null 2>&1
fi

rm -rf "$STATE_DIR"
cmd activity start -a AxManager.TOAST -e text "$BRAND_TITLE: v2.3.0 uninstalled cleanly. Reboot recommended." >/dev/null 2>&1
