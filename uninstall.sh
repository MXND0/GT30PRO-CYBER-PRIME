#!/system/bin/sh
# GT 30 PRO CYBER PRIME — uninstall.sh (v1.6.0)
# Author: CYBERxEVO
# Full marker-based rollback. Zero app/service removals.

STATE_DIR="/data/local/tmp/cyber_prime"
MARKER_DIR="$STATE_DIR/markers"
TOUCHED_GAMES="$STATE_DIR/touched_games.txt"
TOUCHED_INTERV="$STATE_DIR/touched_interventions.txt"
TOUCHED_TEMP_INTERV="$STATE_DIR/touched_temp_interventions.txt"
PID_FILE="$STATE_DIR/service.pid"
NOTIF_TAG_SYS="gt30pro_cyber_prime_v1"
NOTIF_TAG_LIVE="gt30pro_cyber_prime_live"
TERMUX_NOTIF_ID="3030"
BRAND_TITLE="GT 30 PRO CYBER PRIME"

_toast() {
    cmd activity start -a AxManager.TOAST -e text "$BRAND_TITLE: $1" >/dev/null 2>&1
}

if [ -f "$PID_FILE" ]; then
    OLD_PID=$(cat "$PID_FILE" 2>/dev/null)
    [ -n "$OLD_PID" ] && [ -d "/proc/$OLD_PID" ] && kill "$OLD_PID" >/dev/null 2>&1
    sleep 1
fi

_restore_setting() {
    local ns="$1" key="$2" marker="$MARKER_DIR/${ns}.${key}"
    [ -f "$marker" ] || return 0
    local orig
    orig=$(cat "$marker" 2>/dev/null)
    if [ -z "$orig" ] || [ "$orig" = "null" ]; then
        settings delete "$ns" "$key" >/dev/null 2>&1
    else
        settings put "$ns" "$key" "$orig" >/dev/null 2>&1
    fi
}

# Restore logging settings
_restore_setting global enable_diskstats_logging
_restore_setting global activity_starts_logging_enabled
_restore_setting global foreground_service_starts_logging_enabled

# Restore display refresh settings if overridden
if [ -f "$MARKER_DIR/rr_override_active" ]; then
    _restore_setting system peak_refresh_rate
    _restore_setting system min_refresh_rate
    _restore_setting system tran_need_recovery_refresh_rate
    _restore_setting system tran_refresh_mode
    rm -f "$MARKER_DIR/rr_override_active"
fi

# Restore tracked debug properties (HWUI, SF ADPF, Uncap)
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
    for f in "$TOUCHED_INTERV" "$TOUCHED_TEMP_INTERV"; do
        if [ -f "$f" ]; then
            while IFS= read -r pkg; do
                [ -n "$pkg" ] && cmd game reset "$pkg" >/dev/null 2>&1
            done < "$f"
        fi
    done

    if [ -f "$TOUCHED_GAMES" ]; then
        while IFS= read -r pkg; do
            [ -n "$pkg" ] && cmd game mode standard "$pkg" >/dev/null 2>&1
        done < "$TOUCHED_GAMES"
    fi
fi

{
    cmd looper_stats enable
    logcat -G 256k
} >/dev/null 2>&1

for tag in "$NOTIF_TAG_LIVE" "$NOTIF_TAG_SYS"; do
    if command -v su >/dev/null 2>&1; then
        su -lp 2000 -c "cmd notification cancel $tag" >/dev/null 2>&1
    else
        cmd notification cancel "$tag" >/dev/null 2>&1
    fi
done

if command -v termux-notification-remove >/dev/null 2>&1; then
    termux-notification-remove "$TERMUX_NOTIF_ID" >/dev/null 2>&1
fi

rm -rf "$STATE_DIR"

_toast "v1.6.0 uninstalled cleanly. Reboot recommended."
