#!/system/bin/sh
# GT 30 PRO CYBER PRIME — cyber_lib.sh (v1.6.0)
# Author: CYBERxEVO
# Real-verified MT6897 / Android 16 / XOS 16.3.0 helpers:
# Real Battery Power (W/mA), Live CPU Cluster Clocks (L/B/P MHz), XOS Bypass & RR-Cap telemetry,
# Per-Game Independent THERMAL_SAFE overrides, ThermalHAL AIDL 3 + Board NTC,
# BLAST-prioritized SurfaceFlinger FPS telemetry, GPU+SoC hysteresis, anti-spike ESPORTS persistence,
# ADPF CPU + SF hint, reversible tran_refresh_mode, safe screen-off ART & marker rollback.

MODULE_VER="1.6.0"
IS_ROOT=0
[ "$(id -u 2>/dev/null)" = "0" ] && IS_ROOT=1

STATE_DIR="/data/local/tmp/cyber_prime"
MARKER_DIR="$STATE_DIR/markers"
CONFIG_FILE="$STATE_DIR/config.conf"
STRINGSLOG="$STATE_DIR/stringslog"
GAMES_AUTO="$STATE_DIR/games_auto.txt"
GAMES_XARENA="$STATE_DIR/games_xarena.txt"
GAMES_CUSTOM="$STATE_DIR/games_custom.txt"
GAMES_EXCLUDE="$STATE_DIR/games_exclude.txt"
GAMES_ACTIVE="$STATE_DIR/games_active.txt"
GAMES_EXTRA="$STATE_DIR/games_extra.txt"
GAME_RULES="$STATE_DIR/game_rules.conf"
GAME_TS_RULES="$STATE_DIR/game_ts_rules.conf"
GAME_LABELS="$STATE_DIR/game_labels.conf"
AOT_STAMPS="$STATE_DIR/aot_stamps.conf"
AOT_STATUS_FILE="$STATE_DIR/aot_status.txt"
USER_SD_GAMES="/storage/emulated/0/Download/CYBER_PRIME_games.txt"
TOUCHED_GAMES="$STATE_DIR/touched_games.txt"
TOUCHED_INTERV="$STATE_DIR/touched_interventions.txt"
TOUCHED_TEMP_INTERV="$STATE_DIR/touched_temp_interventions.txt"
SESSION_LOG="$STATE_DIR/session_log.txt"
PID_FILE="$STATE_DIR/service.pid"
RELOAD_FLAG="$STATE_DIR/reload.flag"
RESCAN_FLAG="$STATE_DIR/rescan.flag"
STATUS_FILE="$STATE_DIR/status.txt"
MODDIR_FILE="$STATE_DIR/moddir.txt"

# Live sensor globals in tenths of C (updated directly without subshell loss)
SOC_TEMP_DC=0
CPU_TEMP_DC=0
GPU_TEMP_DC=0
SKIN_TEMP_DC=0
HAL_BAT_DC=0
BOARD_TEMP_DC=0
MALI_THROTTLE=0
CD_MALI_MAX=64

# Effective HAL severity vs Chassis severity (isolates SOC spikes from body/skin heat)
HAL_TSTAT=0
HAL_SYS_TSTAT=0
HAL_CHASSIS_STAT=0
HAL_SRC="NONE"
SOC_STAT=0
CPU_STAT=0
GPU_STAT=0
SKIN_STAT=0
BAT_STAT=0

BAT_TEMP_DC=350
BAT_LEVEL=50
BAT_STATUS=3
PWR_MODE="BAT"
PWR_MA=0
PWR_MV=0
PWR_MW=0
PWR_W_STR="--"

# Passive XOS 16.3.0 native flags & CPU cluster clocks (read-only, uid=2000 verified)
XOS_BYPASS=0
XOS_RR_CAP=0
XOS_GAME_MODE=0
XOS_ESPORTS=0
CPU_L_MHZ=0
CPU_B_MHZ=0
CPU_P_MHZ=0

# Live display, FPS & ADPF globals
RR_SYS_MODE="10000"
LIVE_SF_HZ="0"
LIVE_FPS="0"
RR_OVERRIDE_ON="0"
EFF_RR="off"
EFF_UNCAP="0"
EFF_USE_HINT="true"
EFF_SF_ADPF="true"

# Thermal anti-spike streaks & trigger diagnostics
SUST_STREAK=0
GUARD_STREAK=0
THERMAL_TRIGGER="NONE"
CYBER_ONESHOT=0

# Per-game rule & runtime orchestration globals
RULE_CLASS="AUTO"
RULE_FPS="off"
RULE_DOWN="off"
RULE_RR="off"
RULE_UNCAP="0"
RULE_AOT="1"
CURRENT_HWUI=55
EFF_FPS="off"
EFF_DOWN="off"
EFF_SOURCE="NONE"
EFF_GM_MODE="none"
GAME_CAP_MODES=""
GM_API_OK=""

# Per-game THERMAL_SAFE override globals (parsed by _get_game_ts_rule)
GTS_HAS=0
GTS_SENS="ESTANDAR"
GTS_RR="90"
GTS_HWUI="52"
GTS_HINT="1"
GTS_SF_ADPF="1"
GTS_KEEP_UNCAP="0"
GTS_OVERRIDE_RR="0"
GTS_TRIM="0"

# Effective THERMAL_SAFE globals (computed by _resolve_effective_ts_params)
EFF_TS_SRC="GLOBAL"
EFF_TS_RR="90"
EFF_TS_HWUI="52"
EFF_TS_HINT="1"
EFF_TS_SF_ADPF="1"
EFF_TS_KEEP_UNCAP="0"
EFF_TS_OVERRIDE_RR="0"
EFF_TS_TRIM="0"
EFF_TS_SENS="ESTANDAR"

# ── Pure-symbol ASCII Banner spelling CYBERxEVO ────────────────
_print_cyber_banner() {
    printf '%s\n' \
        "====================================================" \
        " #### ## ## ####  #### ####       #### ## ##  ### " \
        "##    ## ## ## ## ##   ## ## \\\\// ##   ## ## ## ##" \
        "##     ###  ####  ###  ####   ><  ###  ## ## ## ##" \
        "##      #   ## ## ##   ## #  //\\\\ ##    ###  ## ##" \
        " ####   #   ####  #### ## ##      ####   #    ### " \
        "====================================================" \
        " GT 30 PRO CYBER PRIME v1.6.0 | MT6897 / XOS16      " \
        "===================================================="
}

# ── Shared Configuration Loader & Sanitizers ───────────────────
_load_config_shared() {
    CONTROL_MODE="AUTO"
    PROFILE_MODE="BALANCED"
    HUD_MODE="EVENT"
    NOTIFY_ON_EXIT=1
    ENABLE_GAME_MODE_API=1
    ENABLE_TASK_PRIORITY=1
    ENABLE_EMU_MEM_PREP=1
    KEEP_ADPF_ENABLED=1
    ENABLE_SF_ADPF_HINT=1
    GLOBAL_UNCAP_60HZ=0
    ENABLE_IDLE_AOT=1
    ENABLE_THERMAL_GUARD=1
    ENABLE_NOTIFICATIONS=1
    ENABLE_LIVE_FPS=1
    IDLE_CHECK_INTERVAL=10
    GAME_CHECK_INTERVAL=3
    FG_VERIFY_INTERVAL=15

    TS_MODE="AUTO"
    TS_SENS="ESTANDAR"
    TS_RR="90"
    TS_HWUI="52"
    TS_HINT="1"
    TS_SF_ADPF="1"
    TS_KEEP_UNCAP="0"
    TS_OVERRIDE_RR="0"
    TS_TRIM="0"

    [ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"

    case "$CONTROL_MODE" in AUTO|MANUAL) ;; *) CONTROL_MODE="AUTO" ;; esac
    case "$PROFILE_MODE" in BALANCED|ESPORTS|THERMAL_SAFE) ;; *) PROFILE_MODE="BALANCED" ;; esac
    case "$HUD_MODE" in EVENT|HUD_60S|TOAST_60S|OFF) ;; *) HUD_MODE="EVENT" ;; esac
    case "$NOTIFY_ON_EXIT" in 0|1) ;; *) NOTIFY_ON_EXIT=1 ;; esac
    case "$ENABLE_GAME_MODE_API" in 0|1) ;; *) ENABLE_GAME_MODE_API=1 ;; esac
    case "$ENABLE_TASK_PRIORITY" in 0|1) ;; *) ENABLE_TASK_PRIORITY=1 ;; esac
    case "$ENABLE_EMU_MEM_PREP" in 0|1) ;; *) ENABLE_EMU_MEM_PREP=1 ;; esac
    case "$KEEP_ADPF_ENABLED" in 0|1) ;; *) KEEP_ADPF_ENABLED=1 ;; esac
    case "$ENABLE_SF_ADPF_HINT" in 0|1) ;; *) ENABLE_SF_ADPF_HINT=1 ;; esac
    case "$GLOBAL_UNCAP_60HZ" in 0|1) ;; *) GLOBAL_UNCAP_60HZ=0 ;; esac
    case "$ENABLE_IDLE_AOT" in 0|1) ;; *) ENABLE_IDLE_AOT=1 ;; esac
    case "$ENABLE_THERMAL_GUARD" in 0|1) ;; *) ENABLE_THERMAL_GUARD=1 ;; esac
    case "$ENABLE_NOTIFICATIONS" in 0|1) ;; *) ENABLE_NOTIFICATIONS=1 ;; esac
    case "$ENABLE_LIVE_FPS" in 0|1) ;; *) ENABLE_LIVE_FPS=1 ;; esac

    case "$TS_MODE" in AUTO|CUSTOM) ;; *) TS_MODE="AUTO" ;; esac
    case "$TS_SENS" in CONSERVADOR|ESTANDAR|GAMING) ;; *) TS_SENS="ESTANDAR" ;; esac
    case "$TS_RR" in off|60|90|120) ;; *) TS_RR="90" ;; esac
    case "$TS_HWUI" in ''|*[!0-9]*) TS_HWUI="52" ;; esac
    [ "$TS_HWUI" -lt 45 ] && TS_HWUI="45"
    [ "$TS_HWUI" -gt 65 ] && TS_HWUI="65"
    case "$TS_HINT" in 0|1) ;; *) TS_HINT="1" ;; esac
    case "$TS_SF_ADPF" in 0|1) ;; *) TS_SF_ADPF="1" ;; esac
    case "$TS_KEEP_UNCAP" in 0|1) ;; *) TS_KEEP_UNCAP="0" ;; esac
    case "$TS_OVERRIDE_RR" in 0|1) ;; *) TS_OVERRIDE_RR="0" ;; esac
    case "$TS_TRIM" in 0|1) ;; *) TS_TRIM="0" ;; esac

    _resolve_effective_ts_params ""
}

# ── Per-Game Independent THERMAL_SAFE Rules (game_ts_rules.conf) ─
# Format: pkg|sens|rr|hwui|hint|sf_adpf|keep_uncap|override_rr|trim
_get_game_ts_rule() {
    local pkg="$1" line
    GTS_HAS=0
    GTS_SENS="$TS_SENS"
    GTS_RR="$TS_RR"
    GTS_HWUI="$TS_HWUI"
    GTS_HINT="$TS_HINT"
    GTS_SF_ADPF="$TS_SF_ADPF"
    GTS_KEEP_UNCAP="$TS_KEEP_UNCAP"
    GTS_OVERRIDE_RR="$TS_OVERRIDE_RR"
    GTS_TRIM="$TS_TRIM"

    [ -n "$pkg" ] && [ "$pkg" != "none" ] && [ -s "$GAME_TS_RULES" ] || return 0
    line=$(awk -F'|' -v p="$pkg" '$1 == p {print; exit}' "$GAME_TS_RULES" 2>/dev/null)
    [ -n "$line" ] || return 0

    local _p s rr hw hi sf ku ov tr
    IFS='|' read -r _p s rr hw hi sf ku ov tr <<EOF
$line
EOF

    case "$s" in CONSERVADOR|ESTANDAR|GAMING) GTS_SENS="$s" ;; *) GTS_SENS="ESTANDAR" ;; esac
    case "$rr" in off|60|90|120) GTS_RR="$rr" ;; *) GTS_RR="90" ;; esac
    case "$hw" in ''|*[!0-9]*) hw="52" ;; esac
    [ "$hw" -lt 45 ] && hw="45"
    [ "$hw" -gt 65 ] && hw="65"
    GTS_HWUI="$hw"
    case "$hi" in 0|1) GTS_HINT="$hi" ;; *) GTS_HINT="1" ;; esac
    case "$sf" in 0|1) GTS_SF_ADPF="$sf" ;; *) GTS_SF_ADPF="1" ;; esac
    case "$ku" in 0|1) GTS_KEEP_UNCAP="$ku" ;; *) GTS_KEEP_UNCAP="0" ;; esac
    case "$ov" in 0|1) GTS_OVERRIDE_RR="$ov" ;; *) GTS_OVERRIDE_RR="0" ;; esac
    case "$tr" in 0|1) GTS_TRIM="$tr" ;; *) GTS_TRIM="0" ;; esac
    GTS_HAS=1
}

_save_game_ts_rule() {
    local pkg="$1" s="$2" rr="$3" hw="$4" hi="$5" sf="$6" ku="$7" ov="$8" tr="$9"
    mkdir -p "$STATE_DIR"
    touch "$GAME_TS_RULES"
    awk -F'|' -v p="$pkg" '$1 != p' "$GAME_TS_RULES" > "$GAME_TS_RULES.tmp" 2>/dev/null || : > "$GAME_TS_RULES.tmp"
    printf '%s|%s|%s|%s|%s|%s|%s|%s|%s\n' "$pkg" "$s" "$rr" "$hw" "$hi" "$sf" "$ku" "$ov" "$tr" >> "$GAME_TS_RULES.tmp"
    mv -f "$GAME_TS_RULES.tmp" "$GAME_TS_RULES"
    chmod 644 "$GAME_TS_RULES" 2>/dev/null
}

_del_game_ts_rule() {
    local pkg="$1"
    [ -f "$GAME_TS_RULES" ] && [ -n "$pkg" ] || return 0
    awk -F'|' -v p="$pkg" '$1 != p' "$GAME_TS_RULES" > "$GAME_TS_RULES.tmp" 2>/dev/null || : > "$GAME_TS_RULES.tmp"
    mv -f "$GAME_TS_RULES.tmp" "$GAME_TS_RULES"
    chmod 644 "$GAME_TS_RULES" 2>/dev/null
}

_resolve_effective_ts_params() {
    local pkg="$1"
    if [ -n "$pkg" ] && [ "$pkg" != "none" ]; then
        _get_game_ts_rule "$pkg"
        if [ "$GTS_HAS" = "1" ]; then
            EFF_TS_SRC="GAME"
            EFF_TS_SENS="$GTS_SENS"
            EFF_TS_RR="$GTS_RR"
            EFF_TS_HWUI="$GTS_HWUI"
            EFF_TS_HINT="$GTS_HINT"
            EFF_TS_SF_ADPF="$GTS_SF_ADPF"
            EFF_TS_KEEP_UNCAP="$GTS_KEEP_UNCAP"
            EFF_TS_OVERRIDE_RR="$GTS_OVERRIDE_RR"
            EFF_TS_TRIM="$GTS_TRIM"
            return 0
        fi
    fi

    EFF_TS_SRC="GLOBAL"
    EFF_TS_SENS="$TS_SENS"
    if [ "$TS_MODE" = "AUTO" ]; then
        EFF_TS_RR="90"
        EFF_TS_HWUI="52"
        EFF_TS_HINT="1"
        EFF_TS_SF_ADPF="1"
        EFF_TS_KEEP_UNCAP="0"
        EFF_TS_OVERRIDE_RR="0"
        EFF_TS_TRIM="0"
    else
        EFF_TS_RR="$TS_RR"
        EFF_TS_HWUI="$TS_HWUI"
        EFF_TS_HINT="$TS_HINT"
        EFF_TS_SF_ADPF="$TS_SF_ADPF"
        EFF_TS_KEEP_UNCAP="$TS_KEEP_UNCAP"
        EFF_TS_OVERRIDE_RR="$TS_OVERRIDE_RR"
        EFF_TS_TRIM="$TS_TRIM"
    fi
}

# ── Clear human-readable trigger labels (zero confusion with battery mode) ─
_trigger_pretty() {
    case "$1" in
        BAT)        printf 'TempBat' ;;
        SKIN)       printf 'Skin' ;;
        SOC)        printf 'SoC' ;;
        GPU)        printf 'GPU' ;;
        MALI)       printf 'Mali' ;;
        HAL_MOD)    printf 'HAL-Mod' ;;
        HAL_SEV)    printf 'HAL-Sev' ;;
        LOW_BAT)    printf 'BatBaja' ;;
        EMERG_BAT)  printf 'EmergBat' ;;
        EMERG_SKIN) printf 'EmergSkin' ;;
        EMERG_SOC)  printf 'EmergSoC' ;;
        MANUAL)     printf 'Manual' ;;
        COOLING)    printf 'Enfriando' ;;
        *)          printf 'NONE' ;;
    esac
}

# ── UI-CPU (HWUI) thread budget per mode ───────────────────────
_hwui_for_mode() {
    case "$1" in
        ESPORTS)      printf '68\n' ;;
        SUSTAINED)    printf '60\n' ;;
        THERMAL_SAFE) printf '%s\n' "${EFF_TS_HWUI:-52}" ;;
        *)            printf '55\n' ;;
    esac
}

# ── Atomic package list helpers ────────────────────────────────
_list_has_pkg() {
    [ -s "$1" ] && grep -Fxq "$2" "$1" 2>/dev/null
}

_list_add_pkg() {
    local f="$1" p="$2"
    [ -n "$p" ] || return 0
    mkdir -p "$STATE_DIR"
    touch "$f" 2>/dev/null
    grep -Fxq "$p" "$f" 2>/dev/null || printf '%s\n' "$p" >> "$f"
}

_list_del_pkg() {
    local f="$1" p="$2"
    [ -f "$f" ] && [ -n "$p" ] || return 0
    awk -v p="$p" '$0 != p' "$f" > "$f.tmp" 2>/dev/null || : > "$f.tmp"
    mv -f "$f.tmp" "$f"
}

# ── Marker-backed debug property & display refresh helpers ─────
_backup_prop_once() {
    local prop="$1" marker="$MARKER_DIR/prop.${1}" cur
    [ -f "$marker" ] && return 0
    mkdir -p "$MARKER_DIR"
    cur=$(getprop "$prop" 2>/dev/null)
    if [ -z "$cur" ]; then
        printf '__EMPTY__\n' > "$marker"
    else
        printf '%s\n' "$cur" > "$marker"
    fi
}

_set_debug_prop_tracked() {
    local prop="$1" val="$2" cur
    _backup_prop_once "$prop"
    cur=$(getprop "$prop" 2>/dev/null)
    [ "$cur" = "$val" ] && return 0
    setprop "$prop" "$val" >/dev/null 2>&1
}

_restore_backed_props() {
    local f prop orig
    [ -d "$MARKER_DIR" ] || return 0
    for f in "$MARKER_DIR"/prop.*; do
        [ -f "$f" ] || continue
        prop="${f##*/prop.}"
        orig=$(cat "$f" 2>/dev/null)
        if [ "$orig" = "__EMPTY__" ] || [ -z "$orig" ]; then
            setprop "$prop" "" >/dev/null 2>&1
        else
            setprop "$prop" "$orig" >/dev/null 2>&1
        fi
        rm -f "$f"
    done
}

_read_live_rr() {
    local rm sf
    rm=$(settings get system tran_refresh_mode 2>/dev/null | tr -d ' \r')
    case "$rm" in ''|*[!0-9]*) ;; *) RR_SYS_MODE="$rm" ;; esac
    [ "$rm" = "null" ] && RR_SYS_MODE="null"

    sf=$(dumpsys SurfaceFlinger 2>/dev/null | awk '
        /activeMode=/ {
            s = $0
            sub(/^.*vsyncRate=/, "", s)
            sub(/[[:space:]]*Hz.*$/, "", s)
            if (s ~ /^[0-9]+(\.[0-9]+)?$/) {
                printf "%d", int(s + 0.5)
                exit
            }
        }
    ')
    case "$sf" in ''|*[!0-9]*) sf=0 ;; esac
    LIVE_SF_HZ="$sf"

    if [ -f "$MARKER_DIR/rr_override_active" ]; then
        RR_OVERRIDE_ON="1"
    else
        RR_OVERRIDE_ON="0"
    fi
}

# ── Real-Time Android 16 SurfaceFlinger FPS Reader (Pure Shell) ─
_read_live_fps() {
    local pkg="$1"
    LIVE_FPS="0"
    [ "${ENABLE_LIVE_FPS:-1}" = "1" ] || return 0
    [ -n "$pkg" ] && [ "$pkg" != "none" ] || return 0

    local layers layer res f_val t_val best_fps=0 best_ts="0" cnt=0
    layers=$(dumpsys SurfaceFlinger --list 2>/dev/null | grep -F "$pkg" | awk '
        /ActivityRecord\{|ActivityRecordInputSink|Bounds for - |Background for |_transition-leash|animation-leash/ { next }
        {
            s = $0
            sub(/^RequestedLayerState\{/, "", s)
            sub(/[[:space:]]+parentId=.*$/, "", s)
            sub(/[[:space:]]+relativeParentId=.*$/, "", s)
            sub(/[[:space:]]+z=.*$/, "", s)
            sub(/\}$/, "", s)
            if (s == "") next
            if (s ~ /\(BLAST\)/) {
                p1[++n1] = s
            } else if (s ~ /SurfaceView\[/) {
                p2[++n2] = s
            } else if (s !~ /^[0-9a-fA-F]{5,8}[[:space:]]+/) {
                p3[++n3] = s
            } else {
                p4[++n4] = s
            }
        }
        END {
            for (i = 1; i <= n1; i++) print p1[i]
            for (i = 1; i <= n2; i++) print p2[i]
            for (i = 1; i <= n3; i++) print p3[i]
            for (i = 1; i <= n4; i++) print p4[i]
        }
    ')
    [ -n "$layers" ] || return 0

    while IFS= read -r layer; do
        [ -n "$layer" ] || continue
        cnt=$((cnt + 1))
        [ "$cnt" -gt 8 ] && break
        res=$(dumpsys SurfaceFlinger --latency "$layer" 2>/dev/null | awk '
            NR == 1 { next }
            NF >= 3 {
                t = $2 + 0
                if (t > 1000000000 && t < 9000000000000000000) {
                    n++
                    ts[n] = t
                }
            }
            END {
                if (n >= 4) {
                    end_t = ts[n]
                    si = n
                    while (si > 1 && (end_t - ts[si - 1]) <= 1200000000) {
                        si--
                    }
                    fc = n - si
                    span = end_t - ts[si]
                    if (fc >= 2 && span > 50000000) {
                        fps = (fc * 1000000000.0) / span
                        if (fps > 146) fps = 146
                        if (fps >= 1) printf "%d %.0f\n", int(fps + 0.5), end_t
                    }
                }
            }
        ')
        if [ -n "$res" ]; then
            f_val="${res%% *}"
            t_val="${res#* }"
            if awk -v a="$t_val" -v b="$best_ts" 'BEGIN { exit !(a + 0 > b + 0) }'; then
                best_fps="$f_val"
                best_ts="$t_val"
            fi
        fi
    done <<EOF
$layers
EOF

    case "$best_fps" in ''|*[!0-9]*) best_fps=0 ;; esac
    LIVE_FPS="$best_fps"
}

_backup_sys_setting_once() {
    local key="$1" marker="$MARKER_DIR/system.${1}" cur
    [ -f "$marker" ] && return 0
    mkdir -p "$MARKER_DIR"
    cur=$(settings get system "$key" 2>/dev/null | tr -d '\r')
    printf '%s\n' "${cur:-null}" > "$marker"
}

_restore_sys_setting_and_rm() {
    local key="$1" marker="$MARKER_DIR/system.${1}" orig
    [ -f "$marker" ] || return 0
    orig=$(cat "$marker" 2>/dev/null | tr -d '\r')
    if [ -z "$orig" ] || [ "$orig" = "null" ]; then
        settings delete system "$key" >/dev/null 2>&1
    else
        settings put system "$key" "$orig" >/dev/null 2>&1
    fi
    rm -f "$marker"
}

_apply_refresh_override() {
    local target="$1" cur
    case "$target" in
        60|90|120|144) ;;
        *) return 0 ;;
    esac

    if [ ! -f "$MARKER_DIR/rr_override_active" ]; then
        _backup_sys_setting_once "tran_refresh_mode"
        _backup_sys_setting_once "tran_need_recovery_refresh_rate"
        _backup_sys_setting_once "peak_refresh_rate"
        _backup_sys_setting_once "min_refresh_rate"
        printf '1\n' > "$MARKER_DIR/rr_override_active"
    fi

    cur=$(settings get system tran_refresh_mode 2>/dev/null | tr -d ' \r')
    if [ "$cur" != "$target" ]; then
        settings put system tran_refresh_mode "$target" >/dev/null 2>&1
    fi
    EFF_RR="$target"
    RR_OVERRIDE_ON="1"
}

_restore_refresh_override() {
    [ -f "$MARKER_DIR/rr_override_active" ] || {
        EFF_RR="off"
        RR_OVERRIDE_ON="0"
        return 0
    }
    _restore_sys_setting_and_rm "peak_refresh_rate"
    _restore_sys_setting_and_rm "min_refresh_rate"
    _restore_sys_setting_and_rm "tran_need_recovery_refresh_rate"
    _restore_sys_setting_and_rm "tran_refresh_mode"
    rm -f "$MARKER_DIR/rr_override_active"
    EFF_RR="off"
    RR_OVERRIDE_ON="0"
}

# ── Display wake state & safe AOT helpers ──────────────────────
_is_screen_awake() {
    local wk dst
    wk=$(dumpsys power 2>/dev/null | awk -F= '/mWakefulness=/ {print $2; exit}' | tr -d ' \r')
    if [ -n "$wk" ]; then
        [ "$wk" = "Awake" ] && return 0 || return 1
    fi
    dst=$(dumpsys display 2>/dev/null | awk -F= '/mState=/ {print $2; exit}' | tr -d ' \r')
    if [ -n "$dst" ]; then
        [ "$dst" = "ON" ] && return 0 || return 1
    fi
    return 0
}

_check_pkg_needs_aot() {
    dumpsys package "$1" 2>/dev/null | grep -qiE 'status=(verify|quicken|extract|assume-verified)'
}

_get_aot_stamp() {
    local pkg="$1" ts
    [ -s "$AOT_STAMPS" ] || { printf '0\n'; return 0; }
    ts=$(awk -F'=' -v p="$pkg" '$1 == p {print $2; exit}' "$AOT_STAMPS" 2>/dev/null)
    case "$ts" in ''|*[!0-9]*) ts=0 ;; esac
    printf '%s\n' "$ts"
}

_set_aot_stamp() {
    local pkg="$1" ts="$2"
    mkdir -p "$STATE_DIR"
    touch "$AOT_STAMPS"
    awk -F'=' -v p="$pkg" '$1 != p' "$AOT_STAMPS" > "$AOT_STAMPS.tmp" 2>/dev/null || : > "$AOT_STAMPS.tmp"
    printf '%s=%s\n' "$pkg" "$ts" >> "$AOT_STAMPS.tmp"
    mv -f "$AOT_STAMPS.tmp" "$AOT_STAMPS"
    chmod 644 "$AOT_STAMPS" 2>/dev/null
}

_write_aot_status() {
    printf '%s\n' "$1" > "$AOT_STATUS_FILE" 2>/dev/null
}

# ── Probe whether Android cmd game Binder endpoint is allowed ──
_probe_gamemanager_api() {
    if [ "$GM_API_OK" = "0" ] || [ "$GM_API_OK" = "1" ]; then
        return 0
    fi
    local out rc
    out=$(cmd game help 2>&1)
    rc=$?
    if [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -qiE '(failed transaction|unknown command|exception|securityexception)'; then
        GM_API_OK="1"
    else
        GM_API_OK="0"
    fi
}

# ── Real Game Display Name Resolver ────────────────────────────
_lookup_known_game_label() {
    case "$1" in
        # Shooters & Battle Royale
        com.netease.newspike)               printf 'Blood Strike\n' ;;
        com.activision.callofduty.shooter)  printf 'Call of Duty Mobile\n' ;;
        com.activision.callofduty.warzone)  printf 'COD Warzone Mobile\n' ;;
        com.garena.game.codm)               printf 'COD Mobile Garena\n' ;;
        com.garena.game.df)                 printf 'Delta Force\n' ;;
        com.tencent.tmgp.dfjs)              printf 'Delta Force CN\n' ;;
        com.tencent.ig|com.tencent.igce|com.vng.pubgmobile|com.rekoo.pubgm) printf 'PUBG Mobile\n' ;;
        com.pubg.imobile)                   printf 'BGMI\n' ;;
        com.pubg.krmobile)                  printf 'PUBG Mobile KR\n' ;;
        com.pubg.newstate)                  printf 'NEW STATE Mobile\n' ;;
        com.tencent.tmgp.pubgmhd)           printf 'Game for Peace\n' ;;
        com.dts.freefireth)                 printf 'Free Fire\n' ;;
        com.dts.freefiremax)                printf 'Free Fire MAX\n' ;;
        com.farlightgames.igame.gp)         printf 'Farlight 84\n' ;;
        com.miraclegames.farlight84)        printf 'Farlight 84\n' ;;
        com.axlebolt.standoff2)             printf 'Standoff 2\n' ;;
        com.criticalforceentertainment.criticalops) printf 'Critical Ops\n' ;;
        com.epicgames.fortnite)             printf 'Fortnite\n' ;;
        com.proximabeta.mf.uamo)            printf 'Arena Breakout\n' ;;
        com.madfingergames.deadtrigger2)    printf 'Dead Trigger 2\n' ;;
        gg.oneupgames.ggclient)             printf 'Urban Heat\n' ;;
        com.racas.black)                    printf 'BLACK Android\n' ;;

        # MOBA & Strategy
        com.mobile.legends|com.mobilelegends.hwag) printf 'Mobile Legends\n' ;;
        com.riotgames.league.wildrift)      printf 'LoL Wild Rift\n' ;;
        com.levelinfinite.sgameGlobal)      printf 'Honor of Kings\n' ;;
        com.tencent.tmgp.sgame)             printf 'Honor of Kings CN\n' ;;
        com.garena.game.kgid|com.garena.game.kgvn|com.garena.game.kgtw|com.garena.game.kgth) printf 'Arena of Valor\n' ;;
        com.supercell.brawlstars)           printf 'Brawl Stars\n' ;;
        com.supercell.clashroyale)          printf 'Clash Royale\n' ;;
        com.supercell.clashofclans)         printf 'Clash of Clans\n' ;;

        # Heavy 3D / RPG / Racing / Action
        com.miHoYo.GenshinImpact|com.miHoYo.Yuanshen) printf 'Genshin Impact\n' ;;
        com.HoYoverse.hkrpgoversea|com.miHoYo.hkrpg)  printf 'Honkai Star Rail\n' ;;
        com.HoYoverse.Nap)                  printf 'Zenless Zone Zero\n' ;;
        com.kurogame.wutheringwaves.global|com.kurogame.mingchao) printf 'Wuthering Waves\n' ;;
        com.kurogame.haru)                  printf 'Punishing Gray Raven\n' ;;
        com.levelinfinite.hotta.gp)         printf 'Tower of Fantasy\n' ;;
        com.pearlabyss.blackdesertm)        printf 'Black Desert Mobile\n' ;;
        com.blizzard.diablo.immortal)       printf 'Diablo Immortal\n' ;;
        com.proximabeta.nikke)              printf 'GODDESS OF VICTORY NIKKE\n' ;;
        com.kakaogames.gdts)                printf 'Guardian Tales\n' ;;
        com.pantheraplay.soulhuntresspremium) printf 'Soul Huntress RPG\n' ;;
        com.carxtech.sr)                    printf 'CarX Street\n' ;;
        com.carxtech.carxdr2)               printf 'CarX Drift Racing 2\n' ;;
        com.ea.gp.needforspeednolimits)     printf 'NFS No Limits\n' ;;
        com.ea.gp.realracing3)              printf 'Real Racing 3\n' ;;
        com.gameloft.android.ANMP.GloftA9)  printf 'Asphalt Legends Unite\n' ;;
        com.gameloft.android.ANMP.GloftGLCL) printf 'Gameloft Classics\n' ;;
        com.rockstargames.gtasa)            printf 'GTA San Andreas\n' ;;
        com.rockstargames.gtavc)            printf 'GTA Vice City\n' ;;
        com.rockstargames.gta3)             printf 'GTA III\n' ;;
        com.mojang.minecraftpe)             printf 'Minecraft\n' ;;
        com.roblox.client)                  printf 'Roblox\n' ;;
        com.konami.eFootball)               printf 'eFootball\n' ;;
        com.ea.gp.fifamobile)               printf 'EA SPORTS FC Mobile\n' ;;
        com.firsttouchgames.dls3|com.firsttouchgames.dls7) printf 'Dream League Soccer\n' ;;
        com.studiowildcard.wardrumstudios.ark) printf 'ARK Survival\n' ;;
        com.crysis2.medition)               printf 'Crysis 2\n' ;;

        # Emulators, PC Wrappers & Ports
        app.gamenative)                     printf 'GameNative\n' ;;
        com.winlator|com.winlator.vanilla|com.winlator.mali) printf 'Winlator\n' ;;
        com.xiaoji.egggame)                 printf 'Egg NS\n' ;;
        com.armsx2|com.nanodata.armsx)      printf 'ARMSX2\n' ;;
        xyz.aethersx2.android)              printf 'AetherSX2\n' ;;
        com.github.stenzek.duckstation)     printf 'DuckStation\n' ;;
        org.ppsspp.ppsspp)                  printf 'PPSSPP\n' ;;
        org.ppsspp.ppssppgold)              printf 'PPSSPP Gold\n' ;;
        org.dolphinemu.dolphinemu)          printf 'Dolphin Emulator\n' ;;
        org.citra.citra_emu)                printf 'Citra\n' ;;
        com.retroarch|com.retroarch.aarch64) printf 'RetroArch\n' ;;
        io.github.lime3ds.android)          printf 'Lime3DS\n' ;;
        org.yuzu.yuzu_emu)                  printf 'Yuzu\n' ;;
        dev.eden.eden_emulator)             printf 'Eden Emulator\n' ;;
        com.rfandango.haku_x|com.rfandango.haku_x.debug) printf 'hakuX Xbox\n' ;;
        com.brunosousaf.xenoverse.pc)       printf 'DB Xenoverse PC\n' ;;
        com.halo.decomp)                    printf 'Halo Combat Evolved\n' ;;
        com.halo2.edition.debug)            printf 'Halo 2\n' ;;
        com.xport.halo3)                    printf 'Halo 3\n' ;;
        com.layla)                          printf 'Layla\n' ;;
        *) return 1 ;;
    esac
    return 0
}

_fallback_game_label() {
    printf '%s\n' "$1" | awk -F'.' '{
        idx = NF
        while (idx > 1) {
            seg = tolower($idx)
            if (seg ~ /^(android|gp|global|oversea|vanilla|debug|release|shooter|client|mobile|pc|th|max|hwag|eu|us|jp|kr|tw|vn|id|vnggames|game|app|games)$/) {
                idx--
            } else {
                break
            }
        }
        w = $idx
        gsub(/_/, " ", w)
        printf "%s%s\n", toupper(substr(w, 1, 1)), substr(w, 2)
    }'
}

_resolve_game_label() {
    local pkg="$1" lbl="" apk aapt_bin
    [ -n "$pkg" ] || { printf 'Game\n'; return 0; }

    if [ -s "$GAME_LABELS" ]; then
        lbl=$(awk -F'=' -v p="$pkg" '$1 == p {sub(/^[^=]*=/, ""); print; exit}' "$GAME_LABELS" 2>/dev/null)
        if [ -n "$lbl" ]; then
            printf '%s\n' "$lbl"
            return 0
        fi
    fi

    if lbl=$(_lookup_known_game_label "$pkg"); then
        printf '%s\n' "$lbl"
        return 0
    fi

    aapt_bin=$(command -v aapt 2>/dev/null || command -v aapt2 2>/dev/null)
    if [ -n "$aapt_bin" ]; then
        apk=$(pm path "$pkg" 2>/dev/null | head -n 1 | sed 's/^package://')
        if [ -n "$apk" ]; then
            lbl=$("$aapt_bin" dump badging "$apk" 2>/dev/null | awk -F"'" '/^application-label:/{print $2; exit}')
        fi
    fi

    if [ -z "$lbl" ]; then
        lbl=$(dumpsys package "$pkg" 2>/dev/null | awk '
            /nonLocalizedLabel=/ {
                s = $0
                sub(/^.*nonLocalizedLabel=/, "", s)
                sub(/[[:space:]]+(icon=|logo=|banner=|dataDir=).*$/, "", s)
                if (s != "null" && s != "") {
                    print s
                    exit
                }
            }
        ')
    fi

    if [ -n "$lbl" ]; then
        _save_game_label "$pkg" "$lbl"
        printf '%s\n' "$lbl"
        return 0
    fi

    _fallback_game_label "$pkg"
}

_save_game_label() {
    local pkg="$1" lbl="$2"
    mkdir -p "$STATE_DIR"
    touch "$GAME_LABELS"
    awk -F'=' -v p="$pkg" '$1 != p' "$GAME_LABELS" > "$GAME_LABELS.tmp" 2>/dev/null || : > "$GAME_LABELS.tmp"
    if [ -n "$lbl" ]; then
        printf '%s=%s\n' "$pkg" "$lbl" >> "$GAME_LABELS.tmp"
    fi
    mv -f "$GAME_LABELS.tmp" "$GAME_LABELS"
    chmod 644 "$GAME_LABELS" 2>/dev/null
}

# ── Per-sensor ThermalHAL AIDL 3 + XOS Board NTC reader ────────
_read_thermal_hal() {
    local parsed brd
    parsed=$(dumpsys thermalservice 2>/dev/null | awk '
        BEGIN {
            sec = ""
            st_sys = 0
            mali = 0
        }
        /^Thermal Status:/ || /^Current Status:/ {
            st_sys = int($3 + 0)
            next
        }
        /^Cached temperatures:/ {
            sec = "cache"
            next
        }
        /^Current temperatures from HAL:/ {
            sec = "hal"
            next
        }
        /^Current cooling devices from HAL:/ {
            sec = "cool"
            next
        }
        /^Temperature static thresholds/ || /^Temperature headroom/ {
            sec = "other"
            next
        }
        /Temperature\{/ {
            line = $0
            val = -1
            mstat = 0
            name = ""
            if (line ~ /mValue=/) {
                s = line; sub(/^.*mValue=/, "", s); sub(/[,}].*$/, "", s)
                if (s ~ /^[0-9]+(\.[0-9]+)?$/) val = s + 0
            }
            if (line ~ /mName=/) {
                s = line; sub(/^.*mName=/, "", s); sub(/[,}].*$/, "", s)
                name = s
            }
            if (line ~ /mStatus=/) {
                s = line; sub(/^.*mStatus=/, "", s); sub(/[,}].*$/, "", s)
                if (s ~ /^[0-9]+$/) mstat = int(s + 0)
            }
            if (name != "" && val > 1 && val < 130) {
                dc = int(val * 10 + 0.5)
                if (sec == "hal") {
                    hal[name] = dc
                    hal_st[name] = mstat
                } else if (sec == "cache" && !(name in cache)) {
                    cache[name] = dc
                    cache_st[name] = mstat
                }
            }
            next
        }
        /CoolingDevice\{/ && sec == "cool" {
            line = $0
            if (line ~ /mName=.*mali/ || line ~ /mType=3[,}]/) {
                if (line ~ /mValue=/) {
                    s = line; sub(/^.*mValue=/, "", s); sub(/[,}].*$/, "", s)
                    if (s ~ /^[0-9]+$/) mali = int(s + 0)
                }
            }
            next
        }
        END {
            soc     = ("SOC" in hal)     ? hal["SOC"]     : (("SOC" in cache)     ? cache["SOC"]     : 0)
            soc_st  = ("SOC" in hal)     ? hal_st["SOC"]  : (("SOC" in cache)     ? cache_st["SOC"]  : 0)
            cpu     = ("CPU" in hal)     ? hal["CPU"]     : (("CPU" in cache)     ? cache["CPU"]     : 0)
            cpu_st  = ("CPU" in hal)     ? hal_st["CPU"]  : (("CPU" in cache)     ? cache_st["CPU"]  : 0)
            gpu     = ("GPU" in hal)     ? hal["GPU"]     : (("GPU" in cache)     ? cache["GPU"]     : 0)
            gpu_st  = ("GPU" in hal)     ? hal_st["GPU"]  : (("GPU" in cache)     ? cache_st["GPU"]  : 0)
            skin    = ("SKIN" in hal)    ? hal["SKIN"]    : (("SKIN" in cache)    ? cache["SKIN"]    : 0)
            skin_st = ("SKIN" in hal)    ? hal_st["SKIN"] : (("SKIN" in cache)    ? cache_st["SKIN"] : 0)
            bat     = ("BATTERY" in hal) ? hal["BATTERY"] : (("BATTERY" in cache) ? cache["BATTERY"] : 0)
            bat_st  = ("BATTERY" in hal) ? hal_st["BATTERY"] : (("BATTERY" in cache) ? cache_st["BATTERY"] : 0)

            chassis_st = st_sys
            if (skin_st > chassis_st) chassis_st = skin_st
            if (bat_st  > chassis_st) chassis_st = bat_st

            eff_st = chassis_st
            if (soc_st  > eff_st) eff_st = soc_st
            if (gpu_st  > eff_st) eff_st = gpu_st
            if (cpu_st  > eff_st) eff_st = cpu_st

            if (eff_st <= 0) {
                eff_src = "NONE"
            } else if (skin_st == eff_st) {
                eff_src = "SKIN"
            } else if (soc_st == eff_st) {
                eff_src = "SOC"
            } else if (gpu_st == eff_st) {
                eff_src = "GPU"
            } else if (bat_st == eff_st) {
                eff_src = "BAT"
            } else if (cpu_st == eff_st) {
                eff_src = "CPU"
            } else {
                eff_src = "SYS"
            }

            printf "%d %d %d %d %d %d %d %d %d %s %d %d %d %d %d\n", \
                soc, cpu, gpu, skin, bat, mali, eff_st, st_sys, chassis_st, eff_src, soc_st, cpu_st, gpu_st, skin_st, bat_st
        }
    ')

    if [ -n "$parsed" ]; then
        read -r SOC_TEMP_DC CPU_TEMP_DC GPU_TEMP_DC SKIN_TEMP_DC HAL_BAT_DC MALI_THROTTLE HAL_TSTAT HAL_SYS_TSTAT HAL_CHASSIS_STAT HAL_SRC SOC_STAT CPU_STAT GPU_STAT SKIN_STAT BAT_STAT <<EOF
$parsed
EOF
    fi

    brd=$(settings get system tran_board_temperature 2>/dev/null | awk '
        /^[0-9]+(\.[0-9]+)?$/ {
            v = $1 + 0
            if (v > 1 && v < 120) printf "%d", int(v * 10 + 0.5)
        }
    ')
    BOARD_TEMP_DC="${brd:-0}"

    case "$SOC_TEMP_DC" in ''|*[!0-9]*) SOC_TEMP_DC=0 ;; esac
    case "$CPU_TEMP_DC" in ''|*[!0-9]*) CPU_TEMP_DC=0 ;; esac
    case "$GPU_TEMP_DC" in ''|*[!0-9]*) GPU_TEMP_DC=0 ;; esac
    case "$SKIN_TEMP_DC" in ''|*[!0-9]*) SKIN_TEMP_DC=0 ;; esac
    case "$HAL_BAT_DC" in ''|*[!0-9]*) HAL_BAT_DC=0 ;; esac
    case "$BOARD_TEMP_DC" in ''|*[!0-9]*) BOARD_TEMP_DC=0 ;; esac
    case "$MALI_THROTTLE" in ''|*[!0-9]*) MALI_THROTTLE=0 ;; esac
    case "$HAL_TSTAT" in ''|*[!0-9]*) HAL_TSTAT=0 ;; esac
    case "$HAL_SYS_TSTAT" in ''|*[!0-9]*) HAL_SYS_TSTAT=0 ;; esac
    case "$HAL_CHASSIS_STAT" in ''|*[!0-9]*) HAL_CHASSIS_STAT=0 ;; esac
    case "$SOC_STAT" in ''|*[!0-9]*) SOC_STAT=0 ;; esac
    case "$CPU_STAT" in ''|*[!0-9]*) CPU_STAT=0 ;; esac
    case "$GPU_STAT" in ''|*[!0-9]*) GPU_STAT=0 ;; esac
    case "$SKIN_STAT" in ''|*[!0-9]*) SKIN_STAT=0 ;; esac
    case "$BAT_STAT" in ''|*[!0-9]*) BAT_STAT=0 ;; esac
    case "$HAL_SRC" in NONE|SKIN|SOC|GPU|BAT|CPU|SYS) ;; *) HAL_SRC="NONE" ;; esac

    if [ "$HAL_BAT_DC" -gt 0 ]; then
        BAT_TEMP_DC="$HAL_BAT_DC"
    fi
}

# ── Passive XOS 16.3.0 native flags (single binder call) ───────
_read_xos_flags() {
    local parsed
    XOS_BYPASS=0
    XOS_RR_CAP=0
    XOS_GAME_MODE=0
    XOS_ESPORTS=0
    parsed=$(settings list global 2>/dev/null | awk -F= '
        $1 == "os_bypass_status"                         { byp = ($2 + 0 > 0) ? 1 : 0 }
        $1 == "tran_high_temperature_limit_refresh_rate" { cap = ($2 + 0 > 0) ? 1 : 0 }
        $1 == "transsion_game_mode"                      { gm  = ($2 + 0 > 0) ? 1 : 0 }
        $1 == "os_game_e_sports_mode"                    { esp = ($2 + 0 > 0) ? 1 : 0 }
        END { printf "%d %d %d %d\n", byp+0, cap+0, gm+0, esp+0 }
    ')
    if [ -n "$parsed" ]; then
        read -r XOS_BYPASS XOS_RR_CAP XOS_GAME_MODE XOS_ESPORTS <<EOF
$parsed
EOF
    fi
    case "$XOS_BYPASS" in 0|1) ;; *) XOS_BYPASS=0 ;; esac
    case "$XOS_RR_CAP" in 0|1) ;; *) XOS_RR_CAP=0 ;; esac
    case "$XOS_GAME_MODE" in 0|1) ;; *) XOS_GAME_MODE=0 ;; esac
    case "$XOS_ESPORTS" in 0|1) ;; *) XOS_ESPORTS=0 ;; esac
}

# ── Real Battery Power Draw (W / mA / mV) — MT6375 sysfs (32-bit safe) ─
_read_power_draw() {
    local cur_raw volt_raw parsed
    PWR_MA=0
    PWR_MV=0
    PWR_MW=0
    PWR_W_STR="--"

    cur_raw=$(cat /sys/class/power_supply/battery/current_now 2>/dev/null | tr -d ' \r\n')
    case "$cur_raw" in ''|*[!0-9-]*) cur_raw="" ;; esac
    if [ -z "$cur_raw" ]; then
        cur_raw=$(cat /sys/class/power_supply/battery/current_avg 2>/dev/null | tr -d ' \r\n')
    fi
    volt_raw=$(cat /sys/class/power_supply/battery/voltage_now 2>/dev/null | tr -d ' \r\n')

    case "$cur_raw" in ''|*[!0-9-]*) return 0 ;; esac
    case "$volt_raw" in ''|*[!0-9]*) return 0 ;; esac
    [ "$volt_raw" -gt 0 ] 2>/dev/null || return 0

    parsed=$(awk -v c="$cur_raw" -v v="$volt_raw" '
        BEGIN {
            ma = c / 1000.0
            mv = (v > 100000) ? (v / 1000.0) : v
            mw = (ma * mv) / 1000.0
            w  = mw / 1000.0
            if (w > 0.05)       wstr = sprintf("+%.1fW", w)
            else if (w < -0.05) wstr = sprintf("%.1fW", w)
            else                wstr = "0.0W"
            printf "%.0f %.0f %.0f %s\n", ma, mv, mw, wstr
        }
    ')
    if [ -n "$parsed" ]; then
        read -r PWR_MA PWR_MV PWR_MW PWR_W_STR <<EOF
$parsed
EOF
    fi
    case "$PWR_MA" in ''|*[!0-9-]*) PWR_MA=0 ;; esac
    case "$PWR_MV" in ''|*[!0-9]*) PWR_MV=0 ;; esac
    case "$PWR_MW" in ''|*[!0-9-]*) PWR_MW=0 ;; esac
    [ -n "$PWR_W_STR" ] || PWR_W_STR="--"
}

# ── Live CPU Cluster Clocks (MHz) — Little/Big/Prime (read-only) ─
_read_cpu_clocks() {
    local f0 f4 f7
    f0=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null | tr -d ' \r\n')
    f4=$(cat /sys/devices/system/cpu/cpu4/cpufreq/scaling_cur_freq 2>/dev/null | tr -d ' \r\n')
    f7=$(cat /sys/devices/system/cpu/cpu7/cpufreq/scaling_cur_freq 2>/dev/null | tr -d ' \r\n')
    case "$f0" in ''|*[!0-9]*) CPU_L_MHZ=0 ;; *) CPU_L_MHZ=$((f0 / 1000)) ;; esac
    case "$f4" in ''|*[!0-9]*) CPU_B_MHZ=0 ;; *) CPU_B_MHZ=$((f4 / 1000)) ;; esac
    case "$f7" in ''|*[!0-9]*) CPU_P_MHZ=0 ;; *) CPU_P_MHZ=$((f7 / 1000)) ;; esac
}

# ── Battery level, wattage & exact Bypass detection ────────────
_read_battery_info() {
    local dump bt ac usb wl
    _read_xos_flags
    _read_power_draw

    dump=$(dumpsys battery 2>/dev/null)
    bt=$(printf '%s\n' "$dump" | awk '/temperature:/ {print $2; exit}')
    BAT_LEVEL=$(printf '%s\n' "$dump" | awk '/level:/ {print $2; exit}')
    BAT_STATUS=$(printf '%s\n' "$dump" | awk '/status:/ {print $2; exit}')
    ac=$(printf '%s\n' "$dump" | awk '/AC powered:/ {print $3; exit}')
    usb=$(printf '%s\n' "$dump" | awk '/USB powered:/ {print $3; exit}')
    wl=$(printf '%s\n' "$dump" | awk '/Wireless powered:/ {print $3; exit}')

    case "$bt" in
        ''|*[!0-9]*)
            [ "$HAL_BAT_DC" -gt 0 ] && BAT_TEMP_DC="$HAL_BAT_DC"
            ;;
        *)
            BAT_TEMP_DC="$bt"
            ;;
    esac
    case "$BAT_LEVEL" in ''|*[!0-9]*) BAT_LEVEL=50 ;; esac

    if [ "$ac" = "true" ] || [ "$usb" = "true" ] || [ "$wl" = "true" ]; then
        if [ "$XOS_BYPASS" = "1" ] || [ "$BAT_STATUS" = "4" ] || [ "$BAT_STATUS" = "3" ]; then
            PWR_MODE="BYPASS"
        elif [ "$ac" = "true" ]; then
            PWR_MODE="AC"
        elif [ "$wl" = "true" ]; then
            PWR_MODE="WIRELESS"
        else
            PWR_MODE="USB"
        fi
    else
        PWR_MODE="BAT"
    fi
}

_thermal_label() {
    case "$1" in
        0) printf 'NONE' ;;
        1) printf 'LIGHT' ;;
        2) printf 'MODERATE' ;;
        3) printf 'SEVERE' ;;
        *) printf 'CRITICAL' ;;
    esac
}

_thermal_short() {
    case "$1" in
        0) printf 'NONE' ;;
        1) printf 'LGT' ;;
        2) printf 'MOD' ;;
        3) printf 'SEV' ;;
        *) printf 'CRIT' ;;
    esac
}

_hal_tag() {
    local st="$1" src="$2" sh
    sh=$(_thermal_short "$st")
    if [ "$st" -gt 0 ] && [ -n "$src" ] && [ "$src" != "NONE" ]; then
        printf '%s(%s)' "$sh" "$src"
    else
        printf '%s' "$sh"
    fi
}

# ── Calibrated MT6897 ThermalHAL AIDL 3 state machine (v1.6.0) ─
# Resolves per-game THERMAL_SAFE sensitivity/params automatically via CURRENT_GAME.
_compute_target_game_mode() {
    local prev_trig="${THERMAL_TRIGGER:-NONE}"
    _resolve_effective_ts_params "${CURRENT_GAME:-}"
    _read_thermal_hal
    _read_battery_info
    THERMAL_TRIGGER="NONE"

    if [ "${PREV_SOC_DC:-0}" -gt 0 ] && [ "$SOC_TEMP_DC" -gt 0 ]; then
        SOC_RATE_DC=$((SOC_TEMP_DC - PREV_SOC_DC))
    else
        SOC_RATE_DC=0
    fi
    [ "$SOC_TEMP_DC" -gt 0 ] && PREV_SOC_DC="$SOC_TEMP_DC"

    if command -v _record_session_peaks >/dev/null 2>&1; then
        _record_session_peaks
    fi

    if [ "$CONTROL_MODE" = "MANUAL" ]; then
        if [ "$ENABLE_THERMAL_GUARD" = "1" ]; then
            if [ "$BAT_TEMP_DC" -ge 450 ]; then
                THERMAL_TRIGGER="EMERG_BAT"; TARGET_MODE="THERMAL_SAFE"; return
            elif [ "$SKIN_TEMP_DC" -ge 510 ]; then
                THERMAL_TRIGGER="EMERG_SKIN"; TARGET_MODE="THERMAL_SAFE"; return
            elif [ "$SOC_TEMP_DC" -ge 1000 ]; then
                THERMAL_TRIGGER="EMERG_SOC"; TARGET_MODE="THERMAL_SAFE"; return
            elif [ "$HAL_CHASSIS_STAT" -ge 3 ]; then
                THERMAL_TRIGGER="HAL_SEV"; TARGET_MODE="THERMAL_SAFE"; return
            fi
        fi
        [ "$PROFILE_MODE" = "THERMAL_SAFE" ] && THERMAL_TRIGGER="MANUAL"
        TARGET_MODE="$PROFILE_MODE"
        return
    fi

    # 1) Base ESPORTS -> SUSTAINED thresholds (COMP, on BAT)
    local t_sust_bat=395 t_rec_esports_bat=380
    local t_sust_skin=430 t_rec_esports_skin=410
    local t_sust_soc=890 t_rec_esports_soc=830
    local t_sust_gpu=890 t_rec_esports_gpu=830
    local m_sust=2

    # 2) Base THERMAL_SAFE thresholds by effective sensitivity (per-game or global)
    local t_guard_bat t_rec_guard_bat t_guard_skin t_rec_guard_skin
    local t_guard_soc t_rec_guard_soc t_guard_gpu t_rec_guard_gpu m_guard
    case "${EFF_TS_SENS:-ESTANDAR}" in
        CONSERVADOR)
            t_guard_bat=415; t_rec_guard_bat=395
            t_guard_skin=460; t_rec_guard_skin=435
            t_guard_soc=950; t_rec_guard_soc=880
            t_guard_gpu=950; t_rec_guard_gpu=880; m_guard=5
            ;;
        GAMING)
            t_guard_bat=435; t_rec_guard_bat=415
            t_guard_skin=490; t_rec_guard_skin=460
            t_guard_soc=990; t_rec_guard_soc=920
            t_guard_gpu=990; t_rec_guard_gpu=920; m_guard=8
            ;;
        *)
            t_guard_bat=425; t_rec_guard_bat=405
            t_guard_skin=475; t_rec_guard_skin=445
            t_guard_soc=970; t_rec_guard_soc=900
            t_guard_gpu=970; t_rec_guard_gpu=900; m_guard=6
            ;;
    esac

    # Class offsets (HEAVY/EMU run slightly more conservative)
    if [ "$CURRENT_CLASS" = "HEAVY" ] || [ "$CURRENT_CLASS" = "EMU" ]; then
        t_sust_bat=$((t_sust_bat - 5));         t_rec_esports_bat=$((t_rec_esports_bat - 5))
        t_sust_skin=$((t_sust_skin - 10));      t_rec_esports_skin=$((t_rec_esports_skin - 10))
        t_sust_soc=$((t_sust_soc - 20));        t_rec_esports_soc=$((t_rec_esports_soc - 20))
        t_sust_gpu=$((t_sust_gpu - 20));        t_rec_esports_gpu=$((t_rec_esports_gpu - 20))
        t_guard_bat=$((t_guard_bat - 5));       t_rec_guard_bat=$((t_rec_guard_bat - 5))
        t_guard_skin=$((t_guard_skin - 10));    t_rec_guard_skin=$((t_rec_guard_skin - 10))
        t_guard_soc=$((t_guard_soc - 20));      t_rec_guard_soc=$((t_rec_guard_soc - 20))
        t_guard_gpu=$((t_guard_gpu - 20));      t_rec_guard_gpu=$((t_rec_guard_gpu - 20))
    fi

    # External power / Bypass headroom bonus (+1.0C chassis/bat, +2.0C silicon)
    if [ "$PWR_MODE" = "BYPASS" ] || [ "$PWR_MODE" = "AC" ]; then
        t_sust_bat=$((t_sust_bat + 10));        t_rec_esports_bat=$((t_rec_esports_bat + 10))
        t_sust_skin=$((t_sust_skin + 10));      t_rec_esports_skin=$((t_rec_esports_skin + 10))
        t_sust_soc=$((t_sust_soc + 20));        t_rec_esports_soc=$((t_rec_esports_soc + 20))
        t_sust_gpu=$((t_sust_gpu + 20));        t_rec_esports_gpu=$((t_rec_esports_gpu + 20))
        t_guard_bat=$((t_guard_bat + 10));      t_rec_guard_bat=$((t_rec_guard_bat + 10))
        t_guard_skin=$((t_guard_skin + 10));    t_rec_guard_skin=$((t_rec_guard_skin + 10))
        t_guard_soc=$((t_guard_soc + 20));      t_rec_guard_soc=$((t_rec_guard_soc + 20))
        t_guard_gpu=$((t_guard_gpu + 20));      t_rec_guard_gpu=$((t_rec_guard_gpu + 20))
    fi

    if [ "$ENABLE_THERMAL_GUARD" = "1" ]; then
        # Priority 1A: Hard emergency safety triggers (always override LOW_BAT)
        if [ "$BAT_TEMP_DC" -ge 450 ]; then
            THERMAL_TRIGGER="EMERG_BAT"; GUARD_STREAK=2; TARGET_MODE="THERMAL_SAFE"; return
        elif [ "$SKIN_TEMP_DC" -ge 510 ]; then
            THERMAL_TRIGGER="EMERG_SKIN"; GUARD_STREAK=2; TARGET_MODE="THERMAL_SAFE"; return
        elif [ "$SOC_TEMP_DC" -ge 1000 ]; then
            THERMAL_TRIGGER="EMERG_SOC"; GUARD_STREAK=2; TARGET_MODE="THERMAL_SAFE"; return
        elif [ "$HAL_CHASSIS_STAT" -ge 2 ]; then
            THERMAL_TRIGGER="HAL_MOD"; GUARD_STREAK=2; TARGET_MODE="THERMAL_SAFE"; return
        fi
    fi

    # Priority 1B: Critical battery without charger
    if [ "$PWR_MODE" = "BAT" ] && [ "$BAT_LEVEL" -le 15 ]; then
        THERMAL_TRIGGER="LOW_BAT"
        TARGET_MODE="THERMAL_SAFE"
        return
    fi

    if [ "$ENABLE_THERMAL_GUARD" = "1" ]; then
        # Priority 2A: Immediate chassis/battery/Mali safety triggers (no streak wait)
        if [ "$BAT_TEMP_DC" -ge "$t_guard_bat" ]; then
            THERMAL_TRIGGER="BAT"; GUARD_STREAK=2; TARGET_MODE="THERMAL_SAFE"; return
        elif [ "$SKIN_TEMP_DC" -gt 0 ] && [ "$SKIN_TEMP_DC" -ge "$t_guard_skin" ]; then
            THERMAL_TRIGGER="SKIN"; GUARD_STREAK=2; TARGET_MODE="THERMAL_SAFE"; return
        elif [ "$MALI_THROTTLE" -ge "$m_guard" ]; then
            THERMAL_TRIGGER="MALI"; GUARD_STREAK=2; TARGET_MODE="THERMAL_SAFE"; return
        fi

        # Priority 2B: Sustained silicon heat (requires 2 consecutive ticks = 24s)
        local soc_hot=0 trig_si="SOC"
        if [ "$SOC_TEMP_DC" -gt 0 ] && [ "$SOC_TEMP_DC" -ge "$t_guard_soc" ]; then
            soc_hot=1; trig_si="SOC"
        elif [ "$GPU_TEMP_DC" -gt 0 ] && [ "$GPU_TEMP_DC" -ge "$t_guard_gpu" ]; then
            soc_hot=1; trig_si="GPU"
        fi

        if [ "$soc_hot" = "1" ]; then
            GUARD_STREAK=$((GUARD_STREAK + 1))
            if [ "$GUARD_STREAK" -ge 2 ] || [ "$CYBER_ONESHOT" = "1" ] || [ "$ACTIVE_MODE" = "THERMAL_SAFE" ]; then
                THERMAL_TRIGGER="$trig_si"
                TARGET_MODE="THERMAL_SAFE"
                return
            fi
        else
            GUARD_STREAK=0
        fi

        # Hysteresis while already in THERMAL_SAFE
        if [ "$ACTIVE_MODE" = "THERMAL_SAFE" ]; then
            if [ "$BAT_TEMP_DC" -gt "$t_rec_guard_bat" ] || \
               { [ "$SKIN_TEMP_DC" -gt 0 ] && [ "$SKIN_TEMP_DC" -gt "$t_rec_guard_skin" ]; } || \
               { [ "$SOC_TEMP_DC" -gt 0 ] && [ "$SOC_TEMP_DC" -gt "$t_rec_guard_soc" ]; } || \
               { [ "$GPU_TEMP_DC" -gt 0 ] && [ "$GPU_TEMP_DC" -gt "$t_rec_guard_gpu" ]; } || \
               [ "$MALI_THROTTLE" -ge "$m_guard" ] || \
               [ "$HAL_CHASSIS_STAT" -ge 2 ]; then
                if [ -n "$prev_trig" ] && [ "$prev_trig" != "NONE" ]; then
                    THERMAL_TRIGGER="$prev_trig"
                else
                    THERMAL_TRIGGER="COOLING"
                fi
                TARGET_MODE="THERMAL_SAFE"
            else
                SUST_STREAK=2
                TARGET_MODE="SUSTAINED"
            fi
            return
        fi

        # Priority 3: ESPORTS -> SUSTAINED (24s anti-spike persistence on real heat)
        local sust_hit=0 sust_fast=0
        if [ "$BAT_TEMP_DC" -ge $((t_sust_bat + 10)) ] || [ "$HAL_CHASSIS_STAT" -ge 1 ]; then
            sust_hit=1; sust_fast=1
        elif [ "$BAT_TEMP_DC" -ge "$t_sust_bat" ] || \
             { [ "$SKIN_TEMP_DC" -gt 0 ] && [ "$SKIN_TEMP_DC" -ge "$t_sust_skin" ]; } || \
             { [ "$SOC_TEMP_DC" -gt 0 ] && [ "$SOC_TEMP_DC" -ge "$t_sust_soc" ]; } || \
             { [ "$GPU_TEMP_DC" -gt 0 ] && [ "$GPU_TEMP_DC" -ge "$t_sust_gpu" ]; } || \
             [ "$MALI_THROTTLE" -ge "$m_sust" ]; then
            sust_hit=1
        fi

        if [ "$sust_hit" = "1" ]; then
            SUST_STREAK=$((SUST_STREAK + 1))
            if [ "$sust_fast" = "1" ] || [ "$SUST_STREAK" -ge 2 ] || [ "$CYBER_ONESHOT" = "1" ] || [ "$ACTIVE_MODE" = "SUSTAINED" ]; then
                TARGET_MODE="SUSTAINED"
                return
            fi
        else
            SUST_STREAK=0
        fi

        # Hysteresis while in SUSTAINED -> back to ESPORTS
        if [ "$ACTIVE_MODE" = "SUSTAINED" ]; then
            if [ "$BAT_TEMP_DC" -gt "$t_rec_esports_bat" ] || \
               { [ "$SKIN_TEMP_DC" -gt 0 ] && [ "$SKIN_TEMP_DC" -gt "$t_rec_esports_skin" ]; } || \
               { [ "$SOC_TEMP_DC" -gt 0 ] && [ "$SOC_TEMP_DC" -gt "$t_rec_esports_soc" ]; } || \
               { [ "$GPU_TEMP_DC" -gt 0 ] && [ "$GPU_TEMP_DC" -gt "$t_rec_esports_gpu" ]; } || \
               [ "$MALI_THROTTLE" -gt 0 ] || \
               [ "$HAL_CHASSIS_STAT" -gt 0 ]; then
                TARGET_MODE="SUSTAINED"
                return
            fi
        fi
    fi

    TARGET_MODE="ESPORTS"
}

# ── Shared status snapshot writer ──────────────────────────────
_write_status_snapshot() {
    local ctrl="$1" prof="$2" act="$3" st="$4" game="$5" label="$6" cls="$7" cap="$8" gm="$9"
    shift 9
    local hwui="$1" hud="$2" pid_val="$3"
    local t_lbl h_tag trig_lbl gcount xcount aot_st

    _probe_gamemanager_api
    _read_live_rr
    _read_cpu_clocks
    _resolve_effective_ts_params "${game:-}"
    t_lbl=$(_thermal_label "$HAL_TSTAT")
    h_tag=$(_hal_tag "$HAL_TSTAT" "$HAL_SRC")
    trig_lbl=$(_trigger_pretty "${THERMAL_TRIGGER:-NONE}")
    gcount=$(wc -l < "$GAMES_ACTIVE" 2>/dev/null | tr -d ' ')
    xcount=$(wc -l < "$GAMES_XARENA" 2>/dev/null | tr -d ' ')
    aot_st="IDLE"
    [ -s "$AOT_STATUS_FILE" ] && aot_st=$(head -n 1 "$AOT_STATUS_FILE" 2>/dev/null)

    cat <<EOF > "$STATUS_FILE"
version=$MODULE_VER
is_root=${IS_ROOT:-0}
gm_api=${GM_API_OK:-0}
control_mode=$ctrl
profile_mode=$prof
active_mode=$act
state=${st:-idle}
active_game=${game:-none}
active_game_label=${label:-none}
active_class=${cls:-NONE}
active_cap=${cap:-none}
active_gm_mode=${gm:-none}
hwui_pct=${hwui:-55}
adpf_hint=${EFF_USE_HINT:-true}
sf_adpf=${EFF_SF_ADPF:-true}
uncap_60=${EFF_UNCAP:-0}
live_sf_hz=${LIVE_SF_HZ:-0}
live_fps=${LIVE_FPS:-0}
rr_sys_mode=${RR_SYS_MODE:-10000}
eff_rr=${EFF_RR:-off}
rr_override=${RR_OVERRIDE_ON:-0}
ts_mode=${TS_MODE:-AUTO}
ts_sens=${TS_SENS:-ESTANDAR}
ts_rr=${TS_RR:-90}
ts_hwui=${TS_HWUI:-52}
ts_hint=${TS_HINT:-1}
ts_sf_adpf=${TS_SF_ADPF:-1}
ts_keep_uncap=${TS_KEEP_UNCAP:-0}
ts_override_rr=${TS_OVERRIDE_RR:-0}
ts_trim=${TS_TRIM:-0}
eff_ts_src=${EFF_TS_SRC:-GLOBAL}
eff_ts_sens=${EFF_TS_SENS:-ESTANDAR}
eff_ts_rr=${EFF_TS_RR:-90}
eff_ts_hwui=${EFF_TS_HWUI:-52}
last_trigger=${THERMAL_TRIGGER:-NONE}
last_trigger_label=${trig_lbl:-NONE}
enable_idle_aot=${ENABLE_IDLE_AOT:-1}
enable_sf_adpf=${ENABLE_SF_ADPF_HINT:-1}
keep_adpf=${KEEP_ADPF_ENABLED:-1}
global_uncap=${GLOBAL_UNCAP_60HZ:-0}
enable_emu_mem=${ENABLE_EMU_MEM_PREP:-1}
enable_thermal_guard=${ENABLE_THERMAL_GUARD:-1}
enable_live_fps=${ENABLE_LIVE_FPS:-1}
aot_status=${aot_st:-IDLE}
temp_dc=$BAT_TEMP_DC
soc_dc=$SOC_TEMP_DC
cpu_dc=$CPU_TEMP_DC
gpu_dc=$GPU_TEMP_DC
skin_dc=$SKIN_TEMP_DC
board_dc=$BOARD_TEMP_DC
mali_throttle=$MALI_THROTTLE
mali_throttle_max=$CD_MALI_MAX
bat_level=$BAT_LEVEL
pwr_mode=$PWR_MODE
pwr_ma=$PWR_MA
pwr_mv=$PWR_MV
pwr_mw=$PWR_MW
pwr_w=$PWR_W_STR
xos_bypass=$XOS_BYPASS
xos_rr_cap=$XOS_RR_CAP
xos_game_mode=$XOS_GAME_MODE
xos_esports=$XOS_ESPORTS
cpu_l_mhz=$CPU_L_MHZ
cpu_b_mhz=$CPU_B_MHZ
cpu_p_mhz=$CPU_P_MHZ
thermal_status=$HAL_TSTAT
thermal_sys=$HAL_SYS_TSTAT
thermal_chassis=$HAL_CHASSIS_STAT
thermal_src=$HAL_SRC
thermal_tag=$h_tag
thermal_label=$t_lbl
games_active=${gcount:-0}
games_xarena=${xcount:-0}
hud_mode=${hud:-EVENT}
pid=${pid_val:-0}
updated_at=$(date +%H:%M:%S 2>/dev/null)
EOF
}

# ── Atomic safe config key writer (awk, zero sed-delimiter risk) ─
_set_conf_key() {
    local k="$1" v="$2"
    mkdir -p "$STATE_DIR"
    touch "$CONFIG_FILE"
    awk -v k="$k" -v v="$v" '
        BEGIN { done = 0 }
        index($0, k "=") == 1 { print k "=" v; done = 1; next }
        { print }
        END { if (!done) print k "=" v }
    ' "$CONFIG_FILE" > "$CONFIG_FILE.tmp" && mv -f "$CONFIG_FILE.tmp" "$CONFIG_FILE"
    chmod 644 "$CONFIG_FILE" 2>/dev/null
}

# ── Per-game Classification & 7-field Rules ────────────────────
_auto_classify_game() {
    local lc
    lc=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    case "$lc" in
        *winlator*|*gamenative*|*egggame*|*armsx*|*aethersx*|*nethersx*|\
        *ppsspp*|*duckstation*|*dolphin*|*citra*|*yuzu*|*eden*|*retroarch*|\
        *lime3ds*|*halo*|*xenoverse.pc*|*exagear*|*mobox*|*horizon*|*layla*)
            printf 'EMU\n'
            ;;
        *genshin*|*yuanshen*|*hkrpg*|*wuthering*|*mingchao*|*hotta*|\
        *carx*|*blackdesert*|*diablo*|*ark*|*zenless*|*nap*|*realracing*|*crysis*)
            printf 'HEAVY\n'
            ;;
        *)
            printf 'COMP\n'
            ;;
    esac
}

_get_game_rule() {
    local pkg="$1" line
    RULE_CLASS="AUTO"
    RULE_FPS="off"
    RULE_DOWN="off"
    RULE_RR="off"
    RULE_UNCAP="0"
    RULE_AOT="1"

    if [ -n "$pkg" ] && [ -s "$GAME_RULES" ]; then
        line=$(awk -F'|' -v p="$pkg" '$1 == p {print; exit}' "$GAME_RULES" 2>/dev/null)
        if [ -n "$line" ]; then
            local _p c f d rr u a
            IFS='|' read -r _p c f d rr u a <<EOF
$line
EOF

            case "$c" in AUTO|COMP|HEAVY|EMU) RULE_CLASS="$c" ;; esac
            case "$f" in off|30|45|60|90|120) RULE_FPS="$f" ;; esac
            case "$d" in off|0.90|0.85|0.75|0.70) RULE_DOWN="$d" ;; esac
            case "$rr" in off|60|90|120|144) RULE_RR="$rr" ;; esac
            case "$u" in 0|1) RULE_UNCAP="$u" ;; esac
            case "$a" in 0|1) RULE_AOT="$a" ;; esac
        fi
    fi
}

_effective_game_class() {
    _get_game_rule "$1"
    if [ "$RULE_CLASS" = "AUTO" ]; then
        _auto_classify_game "$1"
    else
        printf '%s\n' "$RULE_CLASS"
    fi
}

_save_game_rule() {
    local pkg="$1" cls="$2" fps="$3" down="$4" rr="${5:-off}" uncap="${6:-0}" aot="${7:-1}"
    mkdir -p "$STATE_DIR"
    touch "$GAME_RULES"
    awk -F'|' -v p="$pkg" '$1 != p' "$GAME_RULES" > "$GAME_RULES.tmp" 2>/dev/null || : > "$GAME_RULES.tmp"
    if [ "$cls" != "AUTO" ] || [ "$fps" != "off" ] || [ "$down" != "off" ] || [ "$rr" != "off" ] || [ "$uncap" != "0" ] || [ "$aot" != "1" ]; then
        printf '%s|%s|%s|%s|%s|%s|%s\n' "$pkg" "$cls" "$fps" "$down" "$rr" "$uncap" "$aot" >> "$GAME_RULES.tmp"
    fi
    mv -f "$GAME_RULES.tmp" "$GAME_RULES"
    chmod 644 "$GAME_RULES" 2>/dev/null
}

_auto_thermal_caps_for_class() {
    case "$1" in
        HEAVY)
            EFF_FPS="60"
            EFF_DOWN="0.75"
            ;;
        EMU)
            EFF_FPS="60"
            EFF_DOWN="off"
            ;;
        *)
            EFF_FPS="60"
            EFF_DOWN="0.85"
            ;;
    esac
}

_down_pct_label() {
    case "$1" in
        0.90) printf '90%%' ;;
        0.85) printf '85%%' ;;
        0.75) printf '75%%' ;;
        0.70) printf '70%%' ;;
        *)    printf '' ;;
    esac
}

_format_cap_tag() {
    local style="$1" fps="$2" down="$3" src="$4"
    if [ "$GM_API_OK" != "1" ] || { [ "$fps" = "off" ] && [ "$down" = "off" ]; }; then
        [ "$style" = "compact" ] && printf 'OFF' || printf 'none'
        return 0
    fi

    local dpct ftxt dtxt combo sfx
    dpct=$(_down_pct_label "$down")
    ftxt=""
    dtxt="$dpct"

    if [ "$style" = "compact" ]; then
        [ "$fps" != "off" ] && ftxt="${fps}f"
        [ -n "$ftxt" ] && [ -n "$dtxt" ] && combo="${ftxt}/${dtxt}" || combo="${ftxt}${dtxt}"
        case "$src" in
            AUTO) sfx="(A)" ;;
            USER) sfx="(R)" ;;
            *)    sfx="" ;;
        esac
    else
        [ "$fps" != "off" ] && ftxt="${fps}fps"
        [ -n "$ftxt" ] && [ -n "$dtxt" ] && combo="${ftxt} / ${dtxt}" || combo="${ftxt}${dtxt}"
        case "$src" in
            AUTO) sfx=" [AUTO]" ;;
            USER) sfx=" [RULE]" ;;
            *)    sfx="" ;;
        esac
    fi
    printf '%s%s' "$combo" "$sfx"
}

_sync_game_intervention() {
    local pkg="$1" fps="$2" down="$3" is_temp="$4"
    GAME_CAP_MODES=""
    [ -n "$pkg" ] || return 0
    _probe_gamemanager_api
    [ "$GM_API_OK" = "1" ] || return 0

    if [ "$fps" = "off" ] && [ "$down" = "off" ]; then
        if _list_has_pkg "$TOUCHED_INTERV" "$pkg" || _list_has_pkg "$TOUCHED_TEMP_INTERV" "$pkg"; then
            cmd game reset "$pkg" >/dev/null 2>&1
            _list_del_pkg "$TOUCHED_INTERV" "$pkg"
            _list_del_pkg "$TOUCHED_TEMP_INTERV" "$pkg"
        fi
        return 0
    fi

    local f_arg="$fps" d_arg="$down" m out
    [ "$f_arg" = "off" ] && f_arg="disable"
    [ "$d_arg" = "off" ] && d_arg="disable"

    for m in performance battery standard; do
        out=$(cmd game set --mode "$m" --fps "$f_arg" --downscale "$d_arg" "$pkg" 2>&1)
        if [ $? -eq 0 ] && ! printf '%s\n' "$out" | grep -qiE '(error|invalid|unsupported|exception|failed|unknown|cannot)'; then
            GAME_CAP_MODES="${GAME_CAP_MODES}${m} "
        fi
    done

    [ -n "$GAME_CAP_MODES" ] || return 1

    if [ "$is_temp" = "1" ]; then
        _list_del_pkg "$TOUCHED_INTERV" "$pkg"
        _list_add_pkg "$TOUCHED_TEMP_INTERV" "$pkg"
    else
        _list_del_pkg "$TOUCHED_TEMP_INTERV" "$pkg"
        _list_add_pkg "$TOUCHED_INTERV" "$pkg"
    fi
}

# Shared ADPF + Refresh Rate + Optional GameManager orchestrator (with per-game T-SAFE)
_apply_unified_game_state() {
    local target_mode="$1" pkg="$2" pkg_class="$3" use_gmapi="$4" keep_adpf="$5" sf_adpf="${6:-1}" global_uncap="${7:-0}"
    _resolve_effective_ts_params "$pkg"

    EFF_FPS="off"
    EFF_DOWN="off"
    EFF_SOURCE="NONE"
    EFF_GM_MODE="none"
    GAME_CAP_MODES=""

    local target_hint="false" target_sf="false" target_uncap="false" target_rr="off"

    if [ -z "$pkg" ] || [ "$pkg" = "none" ]; then
        CURRENT_HWUI=$(_hwui_for_mode "$target_mode")
        [ "$keep_adpf" = "1" ] && target_hint="true"
        [ "$sf_adpf" = "1" ] && target_sf="true"
        EFF_USE_HINT="$target_hint"
        EFF_SF_ADPF="$target_sf"
        EFF_UNCAP="0"

        _set_debug_prop_tracked debug.hwui.target_cpu_time_percent "$CURRENT_HWUI"
        _set_debug_prop_tracked debug.hwui.use_hint_manager "$target_hint"
        _set_debug_prop_tracked debug.sf.enable_adpf_cpu_hint "$target_sf"
        _set_debug_prop_tracked debug.graphics.game_default_frame_rate.disabled "false"
        _restore_refresh_override
        return 0
    fi

    _get_game_rule "$pkg"
    if [ -z "$pkg_class" ] || [ "$pkg_class" = "NONE" ]; then
        if [ "$RULE_CLASS" = "AUTO" ]; then
            pkg_class=$(_auto_classify_game "$pkg")
        else
            pkg_class="$RULE_CLASS"
        fi
    fi

    if [ "$target_mode" = "THERMAL_SAFE" ]; then
        CURRENT_HWUI="$EFF_TS_HWUI"
        [ "$EFF_TS_HINT" = "1" ] && target_hint="true"
        [ "$EFF_TS_SF_ADPF" = "1" ] && target_sf="true"
        if { [ "$RULE_UNCAP" = "1" ] || [ "$global_uncap" = "1" ]; } && [ "$EFF_TS_KEEP_UNCAP" = "1" ]; then
            target_uncap="true"
            EFF_UNCAP="1"
        else
            target_uncap="false"
            EFF_UNCAP="0"
        fi

        if [ "$RULE_RR" != "off" ] && [ "$EFF_TS_OVERRIDE_RR" != "1" ]; then
            target_rr="$RULE_RR"
        else
            target_rr="$EFF_TS_RR"
        fi
    else
        CURRENT_HWUI=$(_hwui_for_mode "$target_mode")
        [ "$keep_adpf" = "1" ] && target_hint="true"
        [ "$sf_adpf" = "1" ] && target_sf="true"
        if [ "$RULE_UNCAP" = "1" ] || [ "$global_uncap" = "1" ]; then
            target_uncap="true"
            EFF_UNCAP="1"
        else
            target_uncap="false"
            EFF_UNCAP="0"
        fi
        target_rr="$RULE_RR"
    fi

    EFF_USE_HINT="$target_hint"
    EFF_SF_ADPF="$target_sf"

    _set_debug_prop_tracked debug.hwui.target_cpu_time_percent "$CURRENT_HWUI"
    _set_debug_prop_tracked debug.hwui.use_hint_manager "$target_hint"
    _set_debug_prop_tracked debug.sf.enable_adpf_cpu_hint "$target_sf"
    _set_debug_prop_tracked debug.graphics.game_default_frame_rate.disabled "$target_uncap"

    if [ "$target_rr" != "off" ]; then
        _apply_refresh_override "$target_rr"
    else
        _restore_refresh_override
    fi

    _probe_gamemanager_api
    [ "$use_gmapi" = "1" ] && [ "$GM_API_OK" = "1" ] || return 0

    if [ "$RULE_FPS" != "off" ] || [ "$RULE_DOWN" != "off" ]; then
        if _sync_game_intervention "$pkg" "$RULE_FPS" "$RULE_DOWN" 0; then
            EFF_FPS="$RULE_FPS"
            EFF_DOWN="$RULE_DOWN"
            EFF_SOURCE="USER"
        fi
    elif [ "$target_mode" = "THERMAL_SAFE" ]; then
        _auto_thermal_caps_for_class "$pkg_class"
        if _sync_game_intervention "$pkg" "$EFF_FPS" "$EFF_DOWN" 1; then
            EFF_SOURCE="AUTO"
        else
            EFF_FPS="off"
            EFF_DOWN="off"
        fi
    elif _list_has_pkg "$TOUCHED_TEMP_INTERV" "$pkg"; then
        _sync_game_intervention "$pkg" "off" "off" 1
    fi

    if [ "$EFF_FPS" != "off" ] || [ "$EFF_DOWN" != "off" ]; then
        case "$target_mode" in
            ESPORTS|SUSTAINED) EFF_GM_MODE="performance" ;;
            THERMAL_SAFE)
                case " $GAME_CAP_MODES " in
                    *" battery "*)  EFF_GM_MODE="battery" ;;
                    *" standard "*) EFF_GM_MODE="standard" ;;
                    *)              EFF_GM_MODE="performance" ;;
                esac
                ;;
            *)
                case " $GAME_CAP_MODES " in
                    *" standard "*)    EFF_GM_MODE="standard" ;;
                    *" performance "*) EFF_GM_MODE="performance" ;;
                    *" battery "*)     EFF_GM_MODE="battery" ;;
                    *)                 EFF_GM_MODE="performance" ;;
                esac
                ;;
        esac
    else
        case "$target_mode" in
            ESPORTS|SUSTAINED) EFF_GM_MODE="performance" ;;
            *)                 EFF_GM_MODE="standard" ;;
        esac
    fi

    if cmd game mode "$EFF_GM_MODE" "$pkg" >/dev/null 2>&1; then
        _list_add_pkg "$TOUCHED_GAMES" "$pkg"
    else
        EFF_GM_MODE="blocked"
    fi
}

# ── Non-destructive cooperative RAM trim (protects media/comms/excluded) ─
_prep_emulator_memory() {
    local active_pkg="$1"
    local avail_kb
    avail_kb=$(awk '/MemAvailable/ {print $2; exit}' /proc/meminfo 2>/dev/null)
    case "$avail_kb" in ''|*[!0-9]*) return 0 ;; esac
    [ "$avail_kb" -lt 4500000 ] || return 0

    local ime_pkg trimmed=0 p
    ime_pkg=$(settings get secure default_input_method 2>/dev/null | cut -d/ -f1)

    for p in $(pm list packages -3 2>/dev/null | sed 's/^package://'); do
        [ -n "$p" ] || continue
        [ "$p" = "$active_pkg" ] && continue
        [ "$p" = "$ime_pkg" ] && continue
        case "$p" in
            *axeron*|*axmanager*|*termux*|*shizuku*|com.agy|com.agy.*|\
            *whatsapp*|*discord*|*telegram*|*spotify*|*youtube*|*music*|\
            *incall*|*dialer*|*recorder*|*launcher*|*clock*|*alarm*)
                continue
                ;;
        esac
        if _list_has_pkg "$GAMES_ACTIVE" "$p" || _list_has_pkg "$GAMES_EXCLUDE" "$p"; then
            continue
        fi
        if pidof -s "$p" >/dev/null 2>&1; then
            am send-trim-memory "$p" RUNNING_LOW >/dev/null 2>&1
            trimmed=$((trimmed + 1))
            [ "$trimmed" -ge 10 ] && break
        fi
    done
}

# ── Multi-source Game Discovery (XArena game_space_* + A16 + Manual) ─
_discover_games_all() {
    mkdir -p "$STATE_DIR"
    local tmp_raw="$STATE_DIR/.games_raw.tmp"
    local tmp_user="$STATE_DIR/.user_pkgs.tmp"
    local tmp_xarena="$STATE_DIR/.xarena_raw.tmp"
    : > "$tmp_raw"
    : > "$tmp_user"
    : > "$tmp_xarena"

    pm list packages -3 2>/dev/null | sed 's/^package://' | sort -u > "$tmp_user"

    if [ -s "$tmp_user" ]; then
        {
            settings list global 2>/dev/null | awk -F= '
                /^game_space_/ && $2 ~ /^1([[:space:]]|$)/ {
                    k = $1
                    sub(/^game_space_/, "", k)
                    if (k ~ /^[a-zA-Z0-9_]+\.[a-zA-Z0-9_.]+$/) print k
                }
            '
            {
                settings list global 2>/dev/null
                settings list system 2>/dev/null
                settings list secure 2>/dev/null
            } | grep -iE '(xarena|game_mode|tran_game|game_list|game_boost|game_app|gameturbo|game_pkg|esport)' \
              | tr ',;:|[]{}()"'\''=' '\n' \
              | sed 's/^game_space_//' \
              | grep -E '^[a-zA-Z0-9_]+\.[a-zA-Z0-9_.]+$'
        } | sort -u | grep -Fxf "$tmp_user" > "$tmp_xarena" 2>/dev/null
    fi
    cp -f "$tmp_xarena" "$GAMES_XARENA" 2>/dev/null
    cat "$tmp_xarena" >> "$tmp_raw" 2>/dev/null

    dumpsys package packages 2>/dev/null | awk '
        /^[[:space:]]*Package \[/ {
            p = $0
            sub(/^.*Package \[/, "", p)
            sub(/\].*$/, "", p)
            next
        }
        /category=0([^0-9]|$)|IS_GAME/ {
            if (p != "") {
                print p
                p = ""
            }
        }
    ' >> "$tmp_raw"

    if [ -s "$GAMES_EXTRA" ] && [ -s "$tmp_user" ]; then
        grep -v '^[[:space:]]*#' "$GAMES_EXTRA" | grep -v '^[[:space:]]*$' \
            | grep -Fxf "$tmp_user" >> "$tmp_raw" 2>/dev/null
    fi

    if [ -s "$GAMES_CUSTOM" ]; then
        grep -v '^[[:space:]]*#' "$GAMES_CUSTOM" | grep -v '^[[:space:]]*$' >> "$tmp_raw" 2>/dev/null
    fi
    if [ -s "$USER_SD_GAMES" ]; then
        tr -d '\r' < "$USER_SD_GAMES" | grep -v '^[[:space:]]*#' | grep -v '^[[:space:]]*$' >> "$tmp_raw" 2>/dev/null
    fi

    sort -u "$tmp_raw" | grep -E '^[a-zA-Z0-9_]+\.[a-zA-Z0-9_.]+$' > "$GAMES_AUTO" 2>/dev/null

    if [ -s "$GAMES_EXCLUDE" ]; then
        grep -v '^[[:space:]]*#' "$GAMES_EXCLUDE" | grep -v '^[[:space:]]*$' > "$STATE_DIR/.excl.tmp" 2>/dev/null
        if [ -s "$STATE_DIR/.excl.tmp" ]; then
            grep -Fvxf "$STATE_DIR/.excl.tmp" "$GAMES_AUTO" > "$GAMES_ACTIVE" 2>/dev/null
        else
            cp -f "$GAMES_AUTO" "$GAMES_ACTIVE"
        fi
        rm -f "$STATE_DIR/.excl.tmp"
    else
        cp -f "$GAMES_AUTO" "$GAMES_ACTIVE"
    fi

    rm -f "$tmp_raw" "$tmp_user" "$tmp_xarena"
    chmod 644 "$GAMES_AUTO" "$GAMES_XARENA" "$GAMES_ACTIVE" 2>/dev/null
}
