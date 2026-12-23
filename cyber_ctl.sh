#!/system/bin/sh
# GT 30 PRO CYBER PRIME — cyber_ctl.sh (v1.6.0)
# Author: CYBERxEVO
# Atomic CLI controller: Real Battery Power (W/mA), CPU Cluster Clocks, XOS Flags,
# Per-Game Independent THERMAL_SAFE, BLAST FPS, Reload vs Real Restart & XArena.

STATE_DIR="/data/local/tmp/cyber_prime"
if [ -f "$STATE_DIR/cyber_lib.sh" ]; then
    . "$STATE_DIR/cyber_lib.sh"
elif [ -f "${0%/*}/cyber_lib.sh" ]; then
    . "${0%/*}/cyber_lib.sh"
fi

mkdir -p "$STATE_DIR"

_read_status_kv() {
    awk -F= -v k="$1" '$1 == k {sub(/^[^=]*=/, ""); print; exit}' "$STATUS_FILE" 2>/dev/null
}

_update_status_now() {
    local ctrl="$1" prof="$2" act="$3" hwui="$4" hud="$5" cap_in="$6" gm_in="$7" cls_in="$8"
    _read_thermal_hal
    _read_battery_info
    local cur_state cur_game cur_label cur_class cur_cap cur_gm cur_pid cur_fps cur_trig
    cur_state=$(_read_status_kv state)
    cur_game=$(_read_status_kv active_game)
    cur_label=$(_read_status_kv active_game_label)
    cur_class="${cls_in:-$(_read_status_kv active_class)}"
    cur_cap="${cap_in:-$(_read_status_kv active_cap)}"
    cur_gm="${gm_in:-$(_read_status_kv active_gm_mode)}"
    cur_fps=$(_read_status_kv live_fps)
    cur_trig=$(_read_status_kv last_trigger)
    cur_pid=$(cat "$PID_FILE" 2>/dev/null)

    if [ "${cur_state:-idle}" = "game" ] && [ -n "$cur_game" ] && [ "$cur_game" != "none" ]; then
        LIVE_FPS="${cur_fps:-0}"
    else
        LIVE_FPS="0"
    fi
    if [ -z "$THERMAL_TRIGGER" ] || [ "$THERMAL_TRIGGER" = "NONE" ]; then
        [ "$act" = "THERMAL_SAFE" ] && [ -n "$cur_trig" ] && THERMAL_TRIGGER="$cur_trig"
    fi

    _write_status_snapshot \
        "$ctrl" "$prof" "$act" "${cur_state:-idle}" \
        "${cur_game:-none}" "${cur_label:-none}" "${cur_class:-NONE}" \
        "${cur_cap:-none}" "${cur_gm:-none}" "$hwui" "$hud" "${cur_pid:-0}"
}

_launch_service() {
    local svc="$1" ax_bb="/data/user_de/0/com.android.shell/axeron/bin/busybox"
    local old_pid="" old_exe=""
    if [ -f "$PID_FILE" ]; then
        old_pid=$(cat "$PID_FILE" 2>/dev/null)
        [ -n "$old_pid" ] && old_exe=$(readlink "/proc/$old_pid/exe" 2>/dev/null)
    fi
    if [ -n "$old_exe" ] && [ -x "$old_exe" ]; then
        case "$old_exe" in
            *busybox) nohup "$old_exe" sh "$svc" >/dev/null 2>&1 & return 0 ;;
        esac
    fi
    if [ -x "$ax_bb" ]; then
        nohup "$ax_bb" sh "$svc" >/dev/null 2>&1 &
    else
        nohup sh "$svc" >/dev/null 2>&1 &
    fi
}

CMD="$1"
case "$CMD" in
    set)
        CTRL="$2"
        PROF="$3"
        case "$CTRL" in AUTO|MANUAL) ;; *) CTRL="AUTO" ;; esac
        case "$PROF" in BALANCED|ESPORTS|THERMAL_SAFE) ;; *) PROF="BALANCED" ;; esac

        _set_conf_key CONTROL_MODE "$CTRL"
        _set_conf_key PROFILE_MODE "$PROF"
        _load_config_shared

        HUD="$HUD_MODE"
        KEEP_ADPF="$KEEP_ADPF_ENABLED"
        SF_ADPF="$ENABLE_SF_ADPF_HINT"
        GM_API="$ENABLE_GAME_MODE_API"
        UNCAP="$GLOBAL_UNCAP_60HZ"

        cur_state=$(_read_status_kv state)
        cur_game=$(_read_status_kv active_game)
        cur_class=$(_read_status_kv active_class)
        cur_act=$(_read_status_kv active_mode)

        if [ "$cur_state" = "game" ] && [ -n "$cur_game" ] && [ "$cur_game" != "none" ]; then
            _read_thermal_hal
            _read_battery_info
            CURRENT_GAME="$cur_game"
            CURRENT_CLASS="${cur_class:-COMP}"
            ACTIVE_MODE="${cur_act:-BALANCED}"
            PREV_SOC_DC="${SOC_TEMP_DC:-0}"
            CYBER_ONESHOT=1
            _compute_target_game_mode
            CYBER_ONESHOT=0
            ACT="$TARGET_MODE"
            _apply_unified_game_state "$ACT" "$cur_game" "$cur_class" "$GM_API" "$KEEP_ADPF" "$SF_ADPF" "$UNCAP"
            CAP_LBL=$(_format_cap_tag full "$EFF_FPS" "$EFF_DOWN" "$EFF_SOURCE")
            _update_status_now "$CTRL" "$PROF" "$ACT" "$CURRENT_HWUI" "$HUD" "$CAP_LBL" "$EFF_GM_MODE" "$cur_class"
        else
            if [ "$CTRL" = "MANUAL" ]; then
                ACT="$PROF"
                [ "$ACT" = "THERMAL_SAFE" ] && THERMAL_TRIGGER="MANUAL"
            else
                ACT="BALANCED"
            fi
            _apply_unified_game_state "$ACT" "" "NONE" "0" "$KEEP_ADPF" "$SF_ADPF" "0"
            _update_status_now "$CTRL" "$PROF" "$ACT" "$CURRENT_HWUI" "$HUD" "none" "none" "NONE"
        fi

        touch "$RELOAD_FLAG"
        printf 'OK:CTRL=%s PROF=%s ACT=%s UI_CPU=%s%% RR=%s\n' "$CTRL" "$PROF" "$ACT" "$CURRENT_HWUI" "${EFF_RR:-off}"
        ;;

    set_ts)
        _load_config_shared
        IN_MODE="$2"
        IN_RR="$3"
        IN_HWUI="$4"
        IN_HINT="$5"
        IN_SF="$6"
        IN_UNCAP="$7"
        IN_OVRR="$8"
        IN_TRIM="$9"
        IN_SENS=""
        if [ "$#" -ge 10 ]; then
            shift 9
            IN_SENS="$1"
        else
            IN_SENS="${TS_SENS:-ESTANDAR}"
        fi

        case "$IN_MODE" in AUTO|CUSTOM) ;; *) IN_MODE="AUTO" ;; esac
        case "$IN_SENS" in CONSERVADOR|ESTANDAR|GAMING) ;; *) IN_SENS="ESTANDAR" ;; esac

        if [ "$IN_MODE" = "AUTO" ]; then
            IN_RR="90"
            IN_HWUI="52"
            IN_HINT="1"
            IN_SF="1"
            IN_UNCAP="0"
            IN_OVRR="0"
            IN_TRIM="0"
        else
            case "$IN_RR" in off|60|90|120) ;; *) IN_RR="90" ;; esac
            case "$IN_HWUI" in ''|*[!0-9]*) IN_HWUI="52" ;; esac
            [ "$IN_HWUI" -lt 45 ] && IN_HWUI="45"
            [ "$IN_HWUI" -gt 65 ] && IN_HWUI="65"
            case "$IN_HINT" in 0|1) ;; *) IN_HINT="1" ;; esac
            case "$IN_SF" in 0|1) ;; *) IN_SF="1" ;; esac
            case "$IN_UNCAP" in 0|1) ;; *) IN_UNCAP="0" ;; esac
            case "$IN_OVRR" in 0|1) ;; *) IN_OVRR="0" ;; esac
            case "$IN_TRIM" in 0|1) ;; *) IN_TRIM="0" ;; esac
        fi

        _set_conf_key TS_MODE "$IN_MODE"
        _set_conf_key TS_SENS "$IN_SENS"
        _set_conf_key TS_RR "$IN_RR"
        _set_conf_key TS_HWUI "$IN_HWUI"
        _set_conf_key TS_HINT "$IN_HINT"
        _set_conf_key TS_SF_ADPF "$IN_SF"
        _set_conf_key TS_KEEP_UNCAP "$IN_UNCAP"
        _set_conf_key TS_OVERRIDE_RR "$IN_OVRR"
        _set_conf_key TS_TRIM "$IN_TRIM"
        _load_config_shared

        cur_state=$(_read_status_kv state)
        cur_game=$(_read_status_kv active_game)
        cur_class=$(_read_status_kv active_class)
        cur_act=$(_read_status_kv active_mode)
        cur_hwui=$(_read_status_kv hwui_pct)

        if [ "$cur_state" = "game" ] && [ "$cur_act" = "THERMAL_SAFE" ] && [ -n "$cur_game" ] && [ "$cur_game" != "none" ]; then
            _apply_unified_game_state "THERMAL_SAFE" "$cur_game" "$cur_class" "$ENABLE_GAME_MODE_API" "$KEEP_ADPF_ENABLED" "$ENABLE_SF_ADPF_HINT" "$GLOBAL_UNCAP_60HZ"
            CAP_LBL=$(_format_cap_tag full "$EFF_FPS" "$EFF_DOWN" "$EFF_SOURCE")
            _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "THERMAL_SAFE" "$CURRENT_HWUI" "$HUD_MODE" "$CAP_LBL" "$EFF_GM_MODE" "$cur_class"
        elif [ "$CONTROL_MODE" = "MANUAL" ] && [ "$PROFILE_MODE" = "THERMAL_SAFE" ]; then
            _apply_unified_game_state "THERMAL_SAFE" "" "NONE" "0" "$KEEP_ADPF_ENABLED" "$ENABLE_SF_ADPF_HINT" "0"
            _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "THERMAL_SAFE" "$CURRENT_HWUI" "$HUD_MODE" "none" "none" "NONE"
        else
            _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "${cur_act:-BALANCED}" "${cur_hwui:-55}" "$HUD_MODE"
        fi

        touch "$RELOAD_FLAG"
        printf 'OK:TS_MODE=%s SENS=%s RR=%s HWUI=%s%% HINT=%s SF_ADPF=%s UNCAP=%s OVRR=%s TRIM=%s\n' \
            "$IN_MODE" "$IN_SENS" "$IN_RR" "$IN_HWUI" "$IN_HINT" "$IN_SF" "$IN_UNCAP" "$IN_OVRR" "$IN_TRIM"
        ;;

    set_game_ts)
        PKG="$2"
        IN_SENS="$3"
        IN_RR="$4"
        IN_HWUI="$5"
        IN_HINT="$6"
        IN_SF="$7"
        IN_UNCAP="$8"
        IN_OVRR="$9"
        IN_TRIM="0"
        if [ "$#" -ge 10 ]; then
            shift 9
            IN_TRIM="$1"
        fi

        case "$PKG" in
            *[!a-zA-Z0-9_.]*|"") printf 'ERR:INVALID_PKG\n'; exit 1 ;;
        esac
        case "$IN_SENS" in CONSERVADOR|ESTANDAR|GAMING) ;; *) IN_SENS="ESTANDAR" ;; esac
        case "$IN_RR" in off|60|90|120) ;; *) IN_RR="90" ;; esac
        case "$IN_HWUI" in ''|*[!0-9]*) IN_HWUI="52" ;; esac
        [ "$IN_HWUI" -lt 45 ] && IN_HWUI="45"
        [ "$IN_HWUI" -gt 65 ] && IN_HWUI="65"
        case "$IN_HINT" in 0|1) ;; *) IN_HINT="1" ;; esac
        case "$IN_SF" in 0|1) ;; *) IN_SF="1" ;; esac
        case "$IN_UNCAP" in 0|1) ;; *) IN_UNCAP="0" ;; esac
        case "$IN_OVRR" in 0|1) ;; *) IN_OVRR="0" ;; esac
        case "$IN_TRIM" in 0|1) ;; *) IN_TRIM="0" ;; esac

        _load_config_shared
        _save_game_ts_rule "$PKG" "$IN_SENS" "$IN_RR" "$IN_HWUI" "$IN_HINT" "$IN_SF" "$IN_UNCAP" "$IN_OVRR" "$IN_TRIM"

        cur_state=$(_read_status_kv state)
        cur_game=$(_read_status_kv active_game)
        cur_class=$(_read_status_kv active_class)
        cur_act=$(_read_status_kv active_mode)
        cur_hwui=$(_read_status_kv hwui_pct)

        if [ "$cur_state" = "game" ] && [ "$cur_game" = "$PKG" ] && [ "$cur_act" = "THERMAL_SAFE" ]; then
            _apply_unified_game_state "THERMAL_SAFE" "$cur_game" "$cur_class" "$ENABLE_GAME_MODE_API" "$KEEP_ADPF_ENABLED" "$ENABLE_SF_ADPF_HINT" "$GLOBAL_UNCAP_60HZ"
            CAP_LBL=$(_format_cap_tag full "$EFF_FPS" "$EFF_DOWN" "$EFF_SOURCE")
            _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "THERMAL_SAFE" "$CURRENT_HWUI" "$HUD_MODE" "$CAP_LBL" "$EFF_GM_MODE" "$cur_class"
        elif [ "$cur_state" = "game" ] && [ "$cur_game" = "$PKG" ]; then
            _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "${cur_act:-ESPORTS}" "${cur_hwui:-60}" "$HUD_MODE"
        fi

        touch "$RELOAD_FLAG"
        printf 'OK:GAME_TS=%s|sens=%s|rr=%s|hwui=%s%%|ovrr=%s|trim=%s\n' \
            "$PKG" "$IN_SENS" "$IN_RR" "$IN_HWUI" "$IN_OVRR" "$IN_TRIM"
        ;;

    del_game_ts)
        PKG="$2"
        case "$PKG" in
            *[!a-zA-Z0-9_.]*|"") printf 'ERR:INVALID_PKG\n'; exit 1 ;;
        esac
        _load_config_shared
        _del_game_ts_rule "$PKG"

        cur_state=$(_read_status_kv state)
        cur_game=$(_read_status_kv active_game)
        cur_class=$(_read_status_kv active_class)
        cur_act=$(_read_status_kv active_mode)
        cur_hwui=$(_read_status_kv hwui_pct)

        if [ "$cur_state" = "game" ] && [ "$cur_game" = "$PKG" ] && [ "$cur_act" = "THERMAL_SAFE" ]; then
            _apply_unified_game_state "THERMAL_SAFE" "$cur_game" "$cur_class" "$ENABLE_GAME_MODE_API" "$KEEP_ADPF_ENABLED" "$ENABLE_SF_ADPF_HINT" "$GLOBAL_UNCAP_60HZ"
            CAP_LBL=$(_format_cap_tag full "$EFF_FPS" "$EFF_DOWN" "$EFF_SOURCE")
            _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "THERMAL_SAFE" "$CURRENT_HWUI" "$HUD_MODE" "$CAP_LBL" "$EFF_GM_MODE" "$cur_class"
        elif [ "$cur_state" = "game" ] && [ "$cur_game" = "$PKG" ]; then
            _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "${cur_act:-ESPORTS}" "${cur_hwui:-60}" "$HUD_MODE"
        fi

        touch "$RELOAD_FLAG"
        printf 'OK:GAME_TS_DELETED=%s(GLOBAL)\n' "$PKG"
        ;;

    set_sens)
        IN_SENS="$2"
        case "$IN_SENS" in CONSERVADOR|ESTANDAR|GAMING) ;; *) printf 'ERR:INVALID_SENS\n'; exit 1 ;; esac
        _set_conf_key TS_SENS "$IN_SENS"
        _load_config_shared
        cur_act=$(_read_status_kv active_mode)
        cur_hwui=$(_read_status_kv hwui_pct)
        _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "${cur_act:-BALANCED}" "${cur_hwui:-55}" "$HUD_MODE"
        touch "$RELOAD_FLAG"
        printf 'OK:TS_SENS=%s\n' "$IN_SENS"
        ;;

    set_opt)
        OPT_K="$2"
        OPT_V="$3"
        case "$OPT_K" in
            ENABLE_IDLE_AOT|ENABLE_SF_ADPF_HINT|KEEP_ADPF_ENABLED|GLOBAL_UNCAP_60HZ|\
            ENABLE_EMU_MEM_PREP|ENABLE_THERMAL_GUARD|ENABLE_NOTIFICATIONS|NOTIFY_ON_EXIT|\
            ENABLE_GAME_MODE_API|ENABLE_LIVE_FPS)
                ;;
            *)
                printf 'ERR:INVALID_OPT\n'
                exit 1
                ;;
        esac
        case "$OPT_V" in 0|1) ;; *) printf 'ERR:INVALID_VAL\n'; exit 1 ;; esac

        _set_conf_key "$OPT_K" "$OPT_V"
        _load_config_shared

        cur_state=$(_read_status_kv state)
        cur_game=$(_read_status_kv active_game)
        cur_class=$(_read_status_kv active_class)
        cur_act=$(_read_status_kv active_mode)
        if [ "$cur_state" = "game" ] && [ -n "$cur_game" ] && [ "$cur_game" != "none" ]; then
            _apply_unified_game_state "${cur_act:-ESPORTS}" "$cur_game" "$cur_class" "$ENABLE_GAME_MODE_API" "$KEEP_ADPF_ENABLED" "$ENABLE_SF_ADPF_HINT" "$GLOBAL_UNCAP_60HZ"
            CAP_LBL=$(_format_cap_tag full "$EFF_FPS" "$EFF_DOWN" "$EFF_SOURCE")
            _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "${cur_act:-ESPORTS}" "$CURRENT_HWUI" "$HUD_MODE" "$CAP_LBL" "$EFF_GM_MODE" "$cur_class"
        else
            ACT=$([ "$CONTROL_MODE" = "MANUAL" ] && printf '%s' "$PROFILE_MODE" || printf 'BALANCED')
            _apply_unified_game_state "$ACT" "" "NONE" "0" "$KEEP_ADPF_ENABLED" "$ENABLE_SF_ADPF_HINT" "0"
            _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "$ACT" "$CURRENT_HWUI" "$HUD_MODE" "none" "none" "NONE"
        fi

        touch "$RELOAD_FLAG"
        printf 'OK:%s=%s\n' "$OPT_K" "$OPT_V"
        ;;

    hud)
        HUD="$2"
        case "$HUD" in EVENT|HUD_60S|TOAST_60S|OFF) ;; *) HUD="EVENT" ;; esac
        _set_conf_key HUD_MODE "$HUD"
        _load_config_shared
        cur_act=$(_read_status_kv active_mode)
        cur_hwui=$(_read_status_kv hwui_pct)
        _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "${cur_act:-BALANCED}" "${cur_hwui:-55}" "$HUD"
        touch "$RELOAD_FLAG"
        printf 'OK:HUD_MODE=%s\n' "$HUD"
        ;;

    status)
        _load_config_shared
        _probe_gamemanager_api
        _read_thermal_hal
        _read_battery_info
        _read_live_rr
        _read_cpu_clocks
        cur_state=$(_read_status_kv state)
        cur_game=$(_read_status_kv active_game)
        LIVE_FPS="0"
        if [ "$cur_state" = "game" ] && [ -n "$cur_game" ] && [ "$cur_game" != "none" ]; then
            _resolve_effective_ts_params "$cur_game"
            [ "$ENABLE_LIVE_FPS" = "1" ] && _read_live_fps "$cur_game"
        else
            _resolve_effective_ts_params ""
        fi
        TLBL=$(_thermal_label "$HAL_TSTAT")
        HTAG=$(_hal_tag "$HAL_TSTAT" "$HAL_SRC")
        ALIVE=0
        if [ -f "$PID_FILE" ]; then
            P=$(cat "$PID_FILE" 2>/dev/null)
            [ -n "$P" ] && [ -d "/proc/$P" ] && ALIVE=1
        fi
        TERMUX_API=0
        command -v termux-notification >/dev/null 2>&1 && TERMUX_API=1
        printf 'alive=%s\n' "$ALIVE"
        printf 'termux_api=%s\n' "$TERMUX_API"
        printf 'live_is_root=%s\n' "$IS_ROOT"
        printf 'live_gm_api=%s\n' "${GM_API_OK:-0}"
        printf 'live_sf_hz=%s\n' "${LIVE_SF_HZ:-0}"
        printf 'live_fps_now=%s\n' "${LIVE_FPS:-0}"
        printf 'live_ts_src=%s\n' "${EFF_TS_SRC:-GLOBAL}"
        printf 'live_ts_sens=%s\n' "${EFF_TS_SENS:-ESTANDAR}"
        printf 'live_rr_sys=%s\n' "${RR_SYS_MODE:-10000}"
        printf 'live_rr_ovr=%s\n' "${RR_OVERRIDE_ON:-0}"
        printf 'live_temp_dc=%s\n' "$BAT_TEMP_DC"
        printf 'live_soc_dc=%s\n' "$SOC_TEMP_DC"
        printf 'live_cpu_dc=%s\n' "$CPU_TEMP_DC"
        printf 'live_gpu_dc=%s\n' "$GPU_TEMP_DC"
        printf 'live_skin_dc=%s\n' "$SKIN_TEMP_DC"
        printf 'live_board_dc=%s\n' "$BOARD_TEMP_DC"
        printf 'live_mali_thr=%s\n' "$MALI_THROTTLE"
        printf 'live_mali_max=%s\n' "$CD_MALI_MAX"
        printf 'live_bat=%s\n' "$BAT_LEVEL"
        printf 'live_pwr=%s\n' "$PWR_MODE"
        printf 'live_pwr_ma=%s\n' "$PWR_MA"
        printf 'live_pwr_mv=%s\n' "$PWR_MV"
        printf 'live_pwr_mw=%s\n' "$PWR_MW"
        printf 'live_pwr_w=%s\n' "$PWR_W_STR"
        printf 'live_xos_bypass=%s\n' "$XOS_BYPASS"
        printf 'live_xos_rr_cap=%s\n' "$XOS_RR_CAP"
        printf 'live_xos_game_mode=%s\n' "$XOS_GAME_MODE"
        printf 'live_xos_esports=%s\n' "$XOS_ESPORTS"
        printf 'live_cpu_l_mhz=%s\n' "$CPU_L_MHZ"
        printf 'live_cpu_b_mhz=%s\n' "$CPU_B_MHZ"
        printf 'live_cpu_p_mhz=%s\n' "$CPU_P_MHZ"
        printf 'live_tstat=%s\n' "$HAL_TSTAT"
        printf 'live_tsys=%s\n' "$HAL_SYS_TSTAT"
        printf 'live_tchassis=%s\n' "$HAL_CHASSIS_STAT"
        printf 'live_hal_src=%s\n' "$HAL_SRC"
        printf 'live_htag=%s\n' "$HTAG"
        printf 'live_tlbl=%s\n' "$TLBL"
        [ -f "$STATUS_FILE" ] && cat "$STATUS_FILE"
        [ -f "$CONFIG_FILE" ] && grep -E '^(CONTROL_MODE|PROFILE_MODE|HUD_MODE|TS_MODE|TS_SENS|TS_RR|TS_HWUI|TS_HINT|TS_SF_ADPF|TS_KEEP_UNCAP|TS_OVERRIDE_RR|TS_TRIM|ENABLE_IDLE_AOT|ENABLE_SF_ADPF_HINT|KEEP_ADPF_ENABLED|GLOBAL_UNCAP_60HZ|ENABLE_EMU_MEM_PREP|ENABLE_THERMAL_GUARD|ENABLE_LIVE_FPS)=' "$CONFIG_FILE"
        ;;

    apps)
        printf '===USER===\n'
        pm list packages -3 2>/dev/null | sed 's/^package://' | sort
        printf '===ACTIVE===\n'
        [ -f "$GAMES_ACTIVE" ] && cat "$GAMES_ACTIVE"
        printf '===XARENA===\n'
        [ -f "$GAMES_XARENA" ] && cat "$GAMES_XARENA"
        printf '===RULES===\n'
        [ -f "$GAME_RULES" ] && cat "$GAME_RULES"
        printf '===TSRULES===\n'
        [ -f "$GAME_TS_RULES" ] && cat "$GAME_TS_RULES"
        printf '===LABELS===\n'
        if [ -s "$GAMES_ACTIVE" ]; then
            while IFS= read -r gp; do
                [ -n "$gp" ] || continue
                printf '%s=%s\n' "$gp" "$(_resolve_game_label "$gp")"
            done < "$GAMES_ACTIVE"
        fi
        ;;

    set_label)
        PKG="$2"
        LBL=""
        if [ "$#" -ge 3 ]; then
            shift 2
            LBL="$*"
        fi
        case "$PKG" in
            *[!a-zA-Z0-9_.]*|"") printf 'ERR:INVALID_PKG\n'; exit 1 ;;
        esac
        LBL=$(printf '%s' "$LBL" | tr -d '\r\n=' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        _save_game_label "$PKG" "$LBL"
        touch "$RELOAD_FLAG"
        printf 'OK:LABEL=%s=%s\n' "$PKG" "${LBL:-AUTO}"
        ;;

    set_rule)
        PKG="$2"
        CLS="$3"
        FPS="$4"
        DOWN="$5"
        RR="${6:-off}"
        UNCAP="${7:-0}"
        AOT="${8:-1}"
        case "$PKG" in
            *[!a-zA-Z0-9_.]*|"") printf 'ERR:INVALID_PKG\n'; exit 1 ;;
        esac
        case "$CLS" in AUTO|COMP|HEAVY|EMU) ;; *) CLS="AUTO" ;; esac
        case "$FPS" in off|30|45|60|90|120) ;; *) FPS="off" ;; esac
        case "$DOWN" in off|0.90|0.85|0.75|0.70) ;; *) DOWN="off" ;; esac
        case "$RR" in off|60|90|120|144) ;; *) RR="off" ;; esac
        case "$UNCAP" in 0|1) ;; *) UNCAP="0" ;; esac
        case "$AOT" in 0|1) ;; *) AOT="1" ;; esac

        _load_config_shared
        _save_game_rule "$PKG" "$CLS" "$FPS" "$DOWN" "$RR" "$UNCAP" "$AOT"
        _probe_gamemanager_api
        cur_game=$(_read_status_kv active_game)
        cur_act=$(_read_status_kv active_mode)
        cur_state=$(_read_status_kv state)

        if [ "$cur_state" = "game" ] && [ "$cur_game" = "$PKG" ]; then
            eff_cls="$CLS"
            [ "$eff_cls" = "AUTO" ] && eff_cls=$(_auto_classify_game "$PKG")
            _apply_unified_game_state "${cur_act:-ESPORTS}" "$PKG" "$eff_cls" "$ENABLE_GAME_MODE_API" "$KEEP_ADPF_ENABLED" "$ENABLE_SF_ADPF_HINT" "$GLOBAL_UNCAP_60HZ"
            CAP_LBL=$(_format_cap_tag full "$EFF_FPS" "$EFF_DOWN" "$EFF_SOURCE")
            _update_status_now "$CONTROL_MODE" "$PROFILE_MODE" "${cur_act:-ESPORTS}" "$CURRENT_HWUI" "$HUD_MODE" "$CAP_LBL" "$EFF_GM_MODE" "$eff_cls"
        elif [ "$GM_API_OK" = "1" ]; then
            _sync_game_intervention "$PKG" "$FPS" "$DOWN" 0
        fi

        touch "$RELOAD_FLAG"
        printf 'OK:RULE=%s|cls=%s|rr=%s|uncap=%s|aot=%s\n' "$PKG" "$CLS" "$RR" "$UNCAP" "$AOT"
        ;;

    add)
        PKG="$2"
        case "$PKG" in
            *[!a-zA-Z0-9_.]*|"") printf 'ERR:INVALID_PKG\n'; exit 1 ;;
        esac
        touch "$GAMES_CUSTOM" "$GAMES_EXCLUDE"
        _list_del_pkg "$GAMES_EXCLUDE" "$PKG"
        _list_add_pkg "$GAMES_CUSTOM" "$PKG"
        _discover_games_all
        touch "$RESCAN_FLAG"
        GCNT=$(wc -l < "$GAMES_ACTIVE" 2>/dev/null | tr -d ' ')
        printf 'OK:ADDED=%s TOTAL=%s\n' "$PKG" "${GCNT:-0}"
        ;;

    del)
        PKG="$2"
        case "$PKG" in
            *[!a-zA-Z0-9_.]*|"") printf 'ERR:INVALID_PKG\n'; exit 1 ;;
        esac
        touch "$GAMES_CUSTOM" "$GAMES_EXCLUDE"
        _list_del_pkg "$GAMES_CUSTOM" "$PKG"
        _list_add_pkg "$GAMES_EXCLUDE" "$PKG"
        _discover_games_all
        touch "$RESCAN_FLAG"
        GCNT=$(wc -l < "$GAMES_ACTIVE" 2>/dev/null | tr -d ' ')
        printf 'OK:REMOVED=%s TOTAL=%s\n' "$PKG" "${GCNT:-0}"
        ;;

    rescan)
        _discover_games_all
        touch "$RESCAN_FLAG"
        GCNT=$(wc -l < "$GAMES_ACTIVE" 2>/dev/null | tr -d ' ')
        XCNT=$(wc -l < "$GAMES_XARENA" 2>/dev/null | tr -d ' ')
        printf 'OK:GAMES=%s XARENA=%s\n' "${GCNT:-0}" "${XCNT:-0}"
        ;;

    silence_ui)
        if am start -a android.settings.CHANNEL_NOTIFICATION_SETTINGS \
            --es android.provider.extra.APP_PACKAGE com.android.shell \
            --es android.provider.extra.CHANNEL_ID shell_cmd >/dev/null 2>&1; then
            printf 'OK:OPENED_SHELL_CHANNEL_SETTINGS\n'
        elif am start -a android.settings.APP_NOTIFICATION_SETTINGS \
            --es android.provider.extra.APP_PACKAGE com.android.shell >/dev/null 2>&1; then
            printf 'OK:OPENED_SHELL_APP_NOTIF_SETTINGS\n'
        else
            printf 'WARN:SETTINGS_BLOCKED_USE_EVENT_OR_TOAST_MODE\n'
        fi
        ;;

    art_boost)
        CNT=0
        SKIP=0
        NOW=$(date +%s 2>/dev/null)
        if [ -s "$GAMES_ACTIVE" ]; then
            while IFS= read -r p; do
                [ -n "$p" ] || continue
                _get_game_rule "$p"
                if [ "$RULE_AOT" = "0" ]; then
                    SKIP=$((SKIP + 1))
                    continue
                fi
                if _check_pkg_needs_aot "$p"; then
                    if cmd package compile -m speed-profile "$p" >/dev/null 2>&1; then
                        CNT=$((CNT + 1))
                        [ -n "$NOW" ] && _set_aot_stamp "$p" "$NOW"
                    fi
                else
                    SKIP=$((SKIP + 1))
                fi
            done < "$GAMES_ACTIVE"
        fi
        _write_aot_status "MANUAL:COMPILED=$CNT,CLEAN=$SKIP"
        printf 'OK:COMPILED=%s ALREADY_CLEAN_OR_EXCL=%s\n' "$CNT" "$SKIP"
        ;;

    reload)
        ALIVE=0
        if [ -f "$PID_FILE" ]; then
            P=$(cat "$PID_FILE" 2>/dev/null)
            [ -n "$P" ] && [ -d "/proc/$P" ] && ALIVE=1
        fi
        if [ "$ALIVE" = "1" ]; then
            touch "$RELOAD_FLAG"
            printf 'OK:DAEMON_RELOAD_SIGNALED\n'
        else
            MD=$(cat "$MODDIR_FILE" 2>/dev/null)
            SVC=""
            [ -n "$MD" ] && [ -f "$MD/service.sh" ] && SVC="$MD/service.sh"
            [ -z "$SVC" ] && [ -f "${0%/*}/service.sh" ] && SVC="${0%/*}/service.sh"
            if [ -n "$SVC" ]; then
                _launch_service "$SVC"
                printf 'OK:DAEMON_STARTED\n'
            else
                printf 'WARN:MODDIR_NOT_FOUND_REBOOT_NEEDED\n'
            fi
        fi
        ;;

    restart)
        MD=$(cat "$MODDIR_FILE" 2>/dev/null)
        SVC=""
        [ -n "$MD" ] && [ -f "$MD/service.sh" ] && SVC="$MD/service.sh"
        [ -z "$SVC" ] && [ -f "${0%/*}/service.sh" ] && SVC="${0%/*}/service.sh"
        if [ -n "$SVC" ]; then
            _launch_service "$SVC"
            printf 'OK:DAEMON_RESTARTED\n'
        else
            ALIVE=0
            if [ -f "$PID_FILE" ]; then
                P=$(cat "$PID_FILE" 2>/dev/null)
                [ -n "$P" ] && [ -d "/proc/$P" ] && ALIVE=1
            fi
            if [ "$ALIVE" = "1" ]; then
                touch "$RELOAD_FLAG"
                printf 'WARN:SVC_NOT_FOUND_SIGNALED_RELOAD\n'
            else
                printf 'WARN:MODDIR_NOT_FOUND_REBOOT_NEEDED\n'
            fi
        fi
        ;;

    log)
        if [ -s "$SESSION_LOG" ]; then
            tail -n 20 "$SESSION_LOG"
        else
            printf 'No gaming sessions recorded yet.\n'
        fi
        ;;

    *)
        printf 'Usage: cyber_ctl.sh {set|set_ts|set_game_ts|del_game_ts|set_sens|set_opt|hud|status|apps|set_label|set_rule|add|del|rescan|silence_ui|art_boost|reload|restart|log}\n'
        exit 1
        ;;
esac
