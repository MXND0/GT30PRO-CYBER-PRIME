#!/system/bin/sh
# GT 30 PRO CYBER PRIME — action.sh (v2.0.0)
# Author: CYBERxEVO
# Cycles profile modes via native Rust engine cyber_prime_d and prints live status.

STATE_DIR="/data/local/tmp/cyber_prime"
CTL="$STATE_DIR/cyber_ctl.sh"
[ -x "$CTL" ] || CTL="${0%/*}/cyber_ctl.sh"
STATUS_FILE="$STATE_DIR/status.txt"
PID_FILE="$STATE_DIR/service.pid"

_kv() {
    awk -F= -v k="$1" '$1 == k {sub(/^[^=]*=/, ""); print; exit}' "$STATUS_FILE" 2>/dev/null
}

CUR_CTRL=$(_kv control_mode)
CUR_PROF=$(_kv profile_mode)
[ -z "$CUR_CTRL" ] && CUR_CTRL="AUTO"
[ -z "$CUR_PROF" ] && CUR_PROF="BALANCED"

if [ "$CUR_CTRL" = "AUTO" ]; then
    NEXT_CTRL="MANUAL"; NEXT_PROF="ESPORTS"; NEXT_LABEL="MANUAL:ESPORTS"
else
    case "$CUR_PROF" in
        ESPORTS)  NEXT_CTRL="MANUAL"; NEXT_PROF="BALANCED"; NEXT_LABEL="MANUAL:BALANCED" ;;
        BALANCED) NEXT_CTRL="MANUAL"; NEXT_PROF="THERMAL_SAFE"; NEXT_LABEL="MANUAL:THERMAL_SAFE" ;;
        *)        NEXT_CTRL="AUTO"; NEXT_PROF="BALANCED"; NEXT_LABEL="AUTO-PILOT" ;;
    esac
fi

sh "$CTL" set "$NEXT_CTRL" "$NEXT_PROF" >/dev/null 2>&1
sh "$CTL" status >/dev/null 2>&1

DAEMON_STATE="OFFLINE"
if [ -f "$PID_FILE" ]; then
    DPID=$(cat "$PID_FILE" 2>/dev/null)
    [ -n "$DPID" ] && [ -d "/proc/$DPID" ] && DAEMON_STATE="ONLINE (PID $DPID, Rust)"
fi

sh "$CTL" banner
printf '  [>] Daemon      : %s\n' "$DAEMON_STATE"
printf '  [>] Mode Switch : %s:%s -> %s\n' "$CUR_CTRL" "$CUR_PROF" "$NEXT_LABEL"
printf '  [>] UI-CPU / SF : %s%% | ADPF:%s | HUD:%s | Src:%s\n' "$(_kv hwui_pct)" "$(_kv enable_sf_adpf)" "$(_kv hud_mode)" "$(_kv notif_src)"
printf '  [>] XOS Boost   : %s (Active:%s | tran_cpupower=%s)\n' "$(_kv xos_cpu_boost)" "$(_kv eff_cpu_boost)" "$(_kv tran_cpupower)"
printf '  [>] THERMAL_SAFE: %s [%s] | Sens:%s (RR:%s HWUI:%s%%)\n' "$(_kv ts_mode)" "$(_kv eff_ts_src)" "$(_kv eff_ts_sens)" "$(_kv eff_ts_rr)" "$(_kv eff_ts_hwui)"
printf '  [>] Panel / FPS : %s Hz | FPS:%s | P95:%sms Jank:%s%%\n' "$(_kv live_sf_hz)" "$(_kv live_fps)" "$(_kv frame_p95_ms)" "$(_kv jank_pct)"
printf '  [>] SoC / CPU   : %s / %s (dc)\n' "$(_kv soc_dc)" "$(_kv cpu_dc)"
printf '  [>] GPU / Skin  : %s / %s (dc) | Mali: %s/%s\n' "$(_kv gpu_dc)" "$(_kv skin_dc)" "$(_kv mali_throttle)" "$(_kv mali_throttle_max)"
printf '  [>] Bat / Power : %s (dc) | %s %s%% (%s / %smA)\n' "$(_kv temp_dc)" "$(_kv pwr_mode)" "$(_kv bat_level)" "$(_kv pwr_w)" "$(_kv pwr_ma)"
printf '  [>] CPU Clocks  : L:%sMHz B:%sMHz P:%sMHz\n' "$(_kv cpu_l_mhz)" "$(_kv cpu_b_mhz)" "$(_kv cpu_p_mhz)"
printf '  [>] HAL Status  : %s (%s)\n' "$(_kv thermal_tag)" "$(_kv thermal_label)"
printf '====================================================\n'

cmd activity start -a AxManager.TOAST -e text "CYBER PRIME v2.0.0 -> $NEXT_LABEL" >/dev/null 2>&1
