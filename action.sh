#!/system/bin/sh
# GT 30 PRO CYBER PRIME — action.sh (v1.6.0)
# Author: CYBERxEVO
# Uses shared cyber_ctl.sh + Per-Game T-SAFE + Calibrated ThermalHAL + Live FPS + XArena sync.

MODDIR="${0%/*}"
STATE_DIR="/data/local/tmp/cyber_prime"

if [ -f "$STATE_DIR/cyber_lib.sh" ]; then
    . "$STATE_DIR/cyber_lib.sh"
elif [ -f "$MODDIR/cyber_lib.sh" ]; then
    . "$MODDIR/cyber_lib.sh"
fi

CTL="$STATE_DIR/cyber_ctl.sh"
[ -x "$CTL" ] || CTL="$MODDIR/cyber_ctl.sh"

mkdir -p "$STATE_DIR"
_load_config_shared

CUR_CTRL="${CONTROL_MODE:-AUTO}"
CUR_PROF="${PROFILE_MODE:-BALANCED}"

if [ "$CUR_CTRL" = "AUTO" ]; then
    NEXT_CTRL="MANUAL"
    NEXT_PROF="ESPORTS"
    NEXT_LABEL="MANUAL:ESPORTS"
else
    case "$CUR_PROF" in
        ESPORTS)
            NEXT_CTRL="MANUAL"
            NEXT_PROF="BALANCED"
            NEXT_LABEL="MANUAL:BALANCED"
            ;;
        BALANCED)
            NEXT_CTRL="MANUAL"
            NEXT_PROF="THERMAL_SAFE"
            NEXT_LABEL="MANUAL:THERMAL_SAFE"
            ;;
        *)
            NEXT_CTRL="AUTO"
            NEXT_PROF="BALANCED"
            NEXT_LABEL="AUTO-PILOT"
            ;;
    esac
fi

sh "$CTL" set "$NEXT_CTRL" "$NEXT_PROF" >/dev/null 2>&1
sh "$CTL" rescan >/dev/null 2>&1

_probe_gamemanager_api
_read_thermal_hal
_read_battery_info
_read_live_rr
_read_cpu_clocks
T_TAG=$(_hal_tag "$HAL_TSTAT" "$HAL_SRC")
T_LBL=$(_thermal_label "$HAL_TSTAT")
BAT_STR="$((BAT_TEMP_DC / 10)).$((BAT_TEMP_DC % 10)) C"
BRD_STR="--"
[ "$BOARD_TEMP_DC" -gt 0 ] && BRD_STR="$((BOARD_TEMP_DC / 10)).$((BOARD_TEMP_DC % 10)) C"
SOC_STR="$((SOC_TEMP_DC / 10)).$((SOC_TEMP_DC % 10)) C"
CPU_STR="$((CPU_TEMP_DC / 10)).$((CPU_TEMP_DC % 10)) C"
GPU_STR="$((GPU_TEMP_DC / 10)).$((GPU_TEMP_DC % 10)) C"
SKIN_STR="$((SKIN_TEMP_DC / 10)).$((SKIN_TEMP_DC % 10)) C"
GCOUNT=$(wc -l < "$GAMES_ACTIVE" 2>/dev/null | tr -d ' ')
XCOUNT=$(wc -l < "$GAMES_XARENA" 2>/dev/null | tr -d ' ')
CUR_HWUI=$(awk -F= '/^hwui_pct=/{print $2; exit}' "$STATUS_FILE" 2>/dev/null)
CUR_FPS=$(awk -F= '/^live_fps=/{print $2; exit}' "$STATUS_FILE" 2>/dev/null)
CUR_TS_SRC=$(awk -F= '/^eff_ts_src=/{print $2; exit}' "$STATUS_FILE" 2>/dev/null)
GM_STR="SUPPORTED"
[ "$GM_API_OK" != "1" ] && GM_STR="BLOCKED (XOS 16)"

DAEMON_STATE="OFFLINE"
if [ -f "$PID_FILE" ]; then
    DPID=$(cat "$PID_FILE" 2>/dev/null)
    [ -n "$DPID" ] && [ -d "/proc/$DPID" ] && DAEMON_STATE="ONLINE (PID $DPID)"
fi

_print_cyber_banner
printf '  [>] Daemon      : %s\n' "$DAEMON_STATE"
printf '  [>] Mode Switch : %s:%s -> %s\n' "$CUR_CTRL" "$CUR_PROF" "$NEXT_LABEL"
printf '  [>] UI-CPU / SF : %s%% | ADPF:%s | HUD:%s\n' "${CUR_HWUI:-55}" "${ENABLE_SF_ADPF_HINT:-1}" "${HUD_MODE:-EVENT}"
printf '  [>] THERMAL_SAFE: %s [%s] | Sens:%s (RR:%s HWUI:%s%%)\n' "${TS_MODE:-AUTO}" "${CUR_TS_SRC:-GLOBAL}" "${EFF_TS_SENS:-ESTANDAR}" "${EFF_TS_RR:-90}" "${EFF_TS_HWUI:-52}"
printf '  [>] Panel / FPS : %s Hz (tran_refresh=%s) | FPS:%s\n' "${LIVE_SF_HZ:-0}" "${RR_SYS_MODE:-10000}" "${CUR_FPS:-0}"
printf '  [>] GameManager : %s\n' "$GM_STR"
printf '  [>] SoC / CPU   : %s / %s\n' "$SOC_STR" "$CPU_STR"
printf '  [>] GPU / Skin  : %s / %s (Mali: %s/%s)\n' "$GPU_STR" "$SKIN_STR" "$MALI_THROTTLE" "$CD_MALI_MAX"
printf '  [>] Bat / Board : %s / %s | %s (%s%% | %s / %smA)\n' "$BAT_STR" "$BRD_STR" "$PWR_MODE" "$BAT_LEVEL" "${PWR_W_STR:---}" "${PWR_MA:-0}"
printf '  [>] CPU Clocks  : L:%sMHz B:%sMHz P:%sMHz\n' "${CPU_L_MHZ:-0}" "${CPU_B_MHZ:-0}" "${CPU_P_MHZ:-0}"
printf '  [>] XOS Flags   : XArena=%s Esports=%s Bypass=%s RR-Cap=%s\n' "${XOS_GAME_MODE:-0}" "${XOS_ESPORTS:-0}" "${XOS_BYPASS:-0}" "${XOS_RR_CAP:-0}"
printf '  [>] HAL Status  : %s (%s)\n' "$T_TAG" "$T_LBL"
printf '  [>] Active Games: %s (XArena: %s)\n' "${GCOUNT:-0}" "${XCOUNT:-0}"
printf '====================================================\n'

cmd activity start -a AxManager.TOAST -e text "CYBER PRIME v1.6.0 -> $NEXT_LABEL" >/dev/null 2>&1
