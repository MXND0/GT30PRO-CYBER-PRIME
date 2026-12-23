#!/system/bin/sh
# GT 30 PRO CYBER PRIME — service.sh (v1.6.0)
# Author: CYBERxEVO
# Target: Infinix GT 30 Pro (X6873 / MT6897 / Mali-G615 MC6) — Android 16 / XOS 16.3.0
# Features: Real Battery Power (W/mA), Live CPU Clocks, XOS Bypass & RR-Cap Telemetry,
#           Per-Game Independent THERMAL_SAFE Overrides, GPU+SoC Hysteresis,
#           BLAST-Prioritized Live SurfaceFlinger FPS, Enriched Session Logs & Safe ART.

MODDIR="${0%/*}"
STATE_DIR="/data/local/tmp/cyber_prime"
mkdir -p "$STATE_DIR" "$STATE_DIR/markers"
printf '%s\n' "$MODDIR" > "$STATE_DIR/moddir.txt" 2>/dev/null

if [ -f "$MODDIR/cyber_lib.sh" ]; then
    cp -f "$MODDIR/cyber_lib.sh" "$STATE_DIR/cyber_lib.sh" 2>/dev/null
    chmod 755 "$STATE_DIR/cyber_lib.sh" 2>/dev/null
    . "$MODDIR/cyber_lib.sh"
elif [ -f "$STATE_DIR/cyber_lib.sh" ]; then
    . "$STATE_DIR/cyber_lib.sh"
fi

if [ -f "$MODDIR/cyber_ctl.sh" ]; then
    cp -f "$MODDIR/cyber_ctl.sh" "$STATE_DIR/cyber_ctl.sh" 2>/dev/null
    chmod 755 "$STATE_DIR/cyber_ctl.sh" 2>/dev/null
fi

[ -s "$MODDIR/games_extra.txt" ] && cp -f "$MODDIR/games_extra.txt" "$GAMES_EXTRA" 2>/dev/null

NOTIF_TAG_SYS="gt30pro_cyber_prime_v1"
NOTIF_TAG_LIVE="gt30pro_cyber_prime_live"
TERMUX_NOTIF_ID="3030"
BRAND_TITLE="GT 30 PRO CYBER PRIME"

# Runtime state (updated directly in parent shell — zero subshells)
ACTIVE_MODE="BALANCED"
TARGET_MODE="BALANCED"
CURRENT_GAME=""
CURRENT_GAME_LABEL="none"
CURRENT_CLASS="COMP"
LAST_STATE="idle"
CURRENT_HWUI=55
PREV_SOC_DC=0
SOC_RATE_DC=0
SESSION_START_TS=0
SESSION_START_TEMP_DC=350
SESSION_MAX_TEMP_DC=350
SESSION_MAX_SOC_DC=0
SESSION_MAX_GPU_DC=0
SESSION_MAX_SKIN_DC=0
SESSION_MAX_MALI_THR=0
SESSION_MAX_HAL_STAT=0
SESSION_MAX_HAL_SRC="NONE"
SESSION_GUARD_HITS=0
SESSION_LAST_TRIGGER="NONE"
SESSION_TRIGGERS=""
FPS_SAMPLES_FILE="$STATE_DIR/.fps_samples.tmp"
TIME_ESPORTS_S=0
TIME_SUST_S=0
TIME_TSAFE_S=0
SESSION_FPS_SUM=0
SESSION_FPS_CNT=0
SESSION_MIN_FPS=0
SESSION_HZ_START=0
SESSION_HZ_MIN=0
SESSION_PWR_SUM_MW=0
SESSION_PWR_CNT=0
SESSION_XOS_RRCAP=0
SCREEN_OFF_SECS=0
LAST_AOT_SCAN_TS=0

# ── Single-instance guard + clean signal restore ───────────────
if [ -f "$PID_FILE" ]; then
    OLD_PID=$(cat "$PID_FILE" 2>/dev/null)
    if [ -n "$OLD_PID" ] && [ "$OLD_PID" != "$$" ] && [ -d "/proc/$OLD_PID" ]; then
        kill "$OLD_PID" >/dev/null 2>&1
        sleep 1
    fi
fi
printf '%s\n' "$$" > "$PID_FILE"
trap '_restore_refresh_override; exit 0' TERM INT HUP

# ── Notification helpers ───────────────────────────────────────
_toast() {
    [ "$ENABLE_NOTIFICATIONS" = "1" ] || return 0
    cmd activity start -a AxManager.TOAST -e text "$BRAND_TITLE: $1" >/dev/null 2>&1
}

_notify_shell() {
    local tag="$1" title="$2" body="$3"
    if command -v su >/dev/null 2>&1; then
        su -lp 2000 -c "cmd notification post -S bigtext -t '$title' '$tag' \"$body\"" >/dev/null 2>&1
    else
        cmd notification post -S bigtext -t "$title" "$tag" "$body" >/dev/null 2>&1
    fi
}

_cancel_notif_tag() {
    local tag="$1"
    if command -v su >/dev/null 2>&1; then
        su -lp 2000 -c "cmd notification cancel $tag" >/dev/null 2>&1
    else
        cmd notification cancel "$tag" >/dev/null 2>&1
    fi
}

_cancel_live_hud() {
    _cancel_notif_tag "$NOTIF_TAG_LIVE"
    if command -v termux-notification-remove >/dev/null 2>&1; then
        termux-notification-remove "$TERMUX_NOTIF_ID" >/dev/null 2>&1
    fi
}

# ── Wait for boot completion (skip delay on live restart) ──────
if [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ]; then
    until [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ]; do
        sleep 2
    done
    sleep 6
fi

_load_config() {
    _load_config_shared
}

# ── Compact duration formatter for session logs ────────────────
_fmt_dur_compact() {
    local s="${1:-0}"
    case "$s" in ''|*[!0-9]*) s=0 ;; esac
    if [ "$s" -eq 0 ]; then
        printf '0m'
    elif [ "$s" -lt 60 ]; then
        printf '%ss' "$s"
    else
        printf '%sm' "$(( (s + 30) / 60 ))"
    fi
}

# ── Live status snapshot ───────────────────────────────────────
_write_status() {
    if [ "$1" != "skip_read" ]; then
        _read_thermal_hal
        _read_battery_info
    fi
    local cap_lbl
    cap_lbl=$(_format_cap_tag full "$EFF_FPS" "$EFF_DOWN" "$EFF_SOURCE")
    _write_status_snapshot \
        "$CONTROL_MODE" "$PROFILE_MODE" "$ACTIVE_MODE" "$LAST_STATE" \
        "${CURRENT_GAME:-none}" "${CURRENT_GAME_LABEL:-none}" "${CURRENT_CLASS:-NONE}" \
        "${cap_lbl:-none}" "${EFF_GM_MODE:-none}" "$CURRENT_HWUI" "$HUD_MODE" "$$"
}

# ── Apply cached debug-trace suppression props ─────────────────
_apply_cached_props() {
    [ -f "$STRINGSLOG" ] || return 0
    while read -r key val; do
        [ -n "$key" ] && [ -n "$val" ] || continue
        setprop "$key" "$val" >/dev/null 2>&1
    done < "$STRINGSLOG"
}

# ── Boot hygiene (zero debloat, preserves ADPF & recovers RR) ──
_boot_hygiene() {
    _restore_refresh_override

    {
        [ "$KEEP_ADPF_ENABLED" = "1" ] && _set_debug_prop_tracked debug.hwui.use_hint_manager true
        [ "$ENABLE_SF_ADPF_HINT" = "1" ] && _set_debug_prop_tracked debug.sf.enable_adpf_cpu_hint true
        _set_debug_prop_tracked debug.hwui.use_buffer_age true
        setprop debug.atrace.tags.enableflags 0
        setprop debug.renderengine.skia_tracing_enabled false
        setprop debug.renderengine.skia_use_perfetto_track_events false
        setprop debug.renderengine.skia_atrace_enabled false
        setprop debug.graphics.gpu.profiler.perfetto false
        setprop debug.egl.trace 0
        setprop debug.egl.traceGpuCompletion false
        setprop debug.vulkan.enable_callback false

        atrace --async_stop
        cmd looper_stats disable
        logcat -G 64k
    } >/dev/null 2>&1

    _probe_gamemanager_api
    if [ "$GM_API_OK" = "1" ] && [ -s "$TOUCHED_TEMP_INTERV" ]; then
        while IFS= read -r p; do
            [ -n "$p" ] || continue
            _get_game_rule "$p"
            if [ "$RULE_FPS" = "off" ] && [ "$RULE_DOWN" = "off" ]; then
                cmd game reset "$p" >/dev/null 2>&1
                cmd game mode standard "$p" >/dev/null 2>&1
            fi
        done < "$TOUCHED_TEMP_INTERV"
        : > "$TOUCHED_TEMP_INTERV"
    fi
}

# ── Android 16 robust foreground package detection ─────────────
_fg_pkg() {
    local pkg=""

    pkg=$(dumpsys activity activities 2>/dev/null | awk '
        /topResumedActivity=|mResumedActivity:/ {
            s = $0
            sub(/^.*u[0-9]+[[:space:]]+/, "", s)
            sub(/\/.*$/, "", s)
            if (s ~ /^[a-zA-Z0-9_]+\.[a-zA-Z0-9_.]+$/) {
                print s
                exit
            }
        }
    ')

    if [ -z "$pkg" ]; then
        pkg=$(dumpsys window displays 2>/dev/null | awk '
            /mCurrentFocus=Window\{/ {
                s = $0
                sub(/^.*u[0-9]+[[:space:]]+/, "", s)
                sub(/\/.*$/, "", s)
                sub(/\}.*$/, "", s)
                if (s ~ /^[a-zA-Z0-9_]+\.[a-zA-Z0-9_.]+$/) {
                    print s
                    exit
                }
            }
        ')
    fi

    if [ -z "$pkg" ]; then
        pkg=$(cmd activity stack info 1 1 2>/dev/null | awk '
            /topActivity=ComponentInfo\{/ {
                s = $0
                sub(/^.*topActivity=ComponentInfo\{/, "", s)
                sub(/\/.*$/, "", s)
                print s
                exit
            }
        ')
    fi

    printf '%s\n' "$pkg"
}

# ── Root-only task priority (zero placebo loops on uid != 0) ───
_boost_game_pids() {
    [ "$IS_ROOT" = "1" ] || return 0
    [ "$ENABLE_TASK_PRIORITY" = "1" ] || return 0
    local pkg="$1" p
    [ -n "$pkg" ] || return 0
    for p in $(pidof "$pkg" 2>/dev/null); do
        [ -n "$p" ] || continue
        settaskprofile "$p" CPUSET_SP_TOP_APP >/dev/null 2>&1
        settaskprofile "$p" SCHED_SP_TOP_APP >/dev/null 2>&1
    done
}

# ── Apply UI-CPU + ADPF + Refresh + Optional GameManager State ─
_apply_idle_mode() {
    if [ "$CONTROL_MODE" = "AUTO" ]; then
        ACTIVE_MODE="BALANCED"
    else
        ACTIVE_MODE="$PROFILE_MODE"
    fi
    _apply_unified_game_state "$ACTIVE_MODE" "" "NONE" "0" "$KEEP_ADPF_ENABLED" "$ENABLE_SF_ADPF_HINT" "0"
}

_apply_game_mode_state() {
    local mode="$1" pkg="$2"
    ACTIVE_MODE="$mode"
    _apply_unified_game_state "$mode" "$pkg" "$CURRENT_CLASS" "$ENABLE_GAME_MODE_API" "$KEEP_ADPF_ENABLED" "$ENABLE_SF_ADPF_HINT" "$GLOBAL_UNCAP_60HZ"
}

# ── Track peak ThermalHAL severity across session ──────────────
_record_session_peaks() {
    [ "$BAT_TEMP_DC" -gt "$SESSION_MAX_TEMP_DC" ] && SESSION_MAX_TEMP_DC="$BAT_TEMP_DC"
    [ "$SOC_TEMP_DC" -gt "$SESSION_MAX_SOC_DC" ] && SESSION_MAX_SOC_DC="$SOC_TEMP_DC"
    [ "$GPU_TEMP_DC" -gt "$SESSION_MAX_GPU_DC" ] && SESSION_MAX_GPU_DC="$GPU_TEMP_DC"
    [ "$SKIN_TEMP_DC" -gt "$SESSION_MAX_SKIN_DC" ] && SESSION_MAX_SKIN_DC="$SKIN_TEMP_DC"
    [ "$MALI_THROTTLE" -gt "$SESSION_MAX_MALI_THR" ] && SESSION_MAX_MALI_THR="$MALI_THROTTLE"

    if [ "$HAL_TSTAT" -gt "$SESSION_MAX_HAL_STAT" ]; then
        SESSION_MAX_HAL_STAT="$HAL_TSTAT"
        SESSION_MAX_HAL_SRC="$HAL_SRC"
    elif [ "$HAL_TSTAT" -eq "$SESSION_MAX_HAL_STAT" ] && [ "$HAL_TSTAT" -gt 0 ] && [ "$HAL_SRC" = "SKIN" ]; then
        SESSION_MAX_HAL_SRC="SKIN"
    fi

    [ "${XOS_RR_CAP:-0}" = "1" ] && SESSION_XOS_RRCAP=1
}

_record_session_power() {
    if [ "${PWR_W_STR:---}" != "--" ]; then
        SESSION_PWR_SUM_MW=$((SESSION_PWR_SUM_MW + PWR_MW))
        SESSION_PWR_CNT=$((SESSION_PWR_CNT + 1))
    fi
}

# ── Track live SurfaceFlinger Hz & real rendered FPS ───────────
_record_session_hz() {
    local cur_hz=0
    if [ "$EFF_RR" != "off" ]; then
        cur_hz="$EFF_RR"
    else
        _read_live_rr
        cur_hz="${LIVE_SF_HZ:-0}"
    fi
    case "$cur_hz" in ''|*[!0-9]*) cur_hz=0 ;; esac
    if [ "$cur_hz" -gt 0 ]; then
        [ "$SESSION_HZ_START" -eq 0 ] && SESSION_HZ_START="$cur_hz"
        if [ "$SESSION_HZ_MIN" -eq 0 ] || [ "$cur_hz" -lt "$SESSION_HZ_MIN" ]; then
            SESSION_HZ_MIN="$cur_hz"
        fi
    fi
}

_add_session_trigger() {
    local code="$1" pretty count
    [ -n "$code" ] && [ "$code" != "NONE" ] && [ "$code" != "COOLING" ] || return 0
    SESSION_LAST_TRIGGER="$code"
    pretty=$(_trigger_pretty "$code")
    [ -n "$pretty" ] && [ "$pretty" != "NONE" ] || return 0
    case ">$SESSION_TRIGGERS>" in
        *">$pretty>"*) return 0 ;;
    esac
    if [ -z "$SESSION_TRIGGERS" ]; then
        SESSION_TRIGGERS="$pretty"
    else
        count=$(printf '%s' "$SESSION_TRIGGERS" | awk -F'>' '{print NF}')
        [ "${count:-0}" -ge 6 ] && return 0
        SESSION_TRIGGERS="${SESSION_TRIGGERS}>${pretty}"
    fi
}

_record_session_fps() {
    [ "$ENABLE_LIVE_FPS" = "1" ] || { LIVE_FPS="0"; return 0; }
    [ -n "$CURRENT_GAME" ] || return 0
    _read_live_fps "$CURRENT_GAME"
    case "$LIVE_FPS" in ''|*[!0-9]*) LIVE_FPS=0 ;; esac
    if [ "$LIVE_FPS" -ge 5 ]; then
        SESSION_FPS_SUM=$((SESSION_FPS_SUM + LIVE_FPS))
        SESSION_FPS_CNT=$((SESSION_FPS_CNT + 1))
        printf '%s\n' "$LIVE_FPS" >> "$FPS_SAMPLES_FILE" 2>/dev/null
        if [ "$SESSION_MIN_FPS" -eq 0 ] || [ "$LIVE_FPS" -lt "$SESSION_MIN_FPS" ]; then
            SESSION_MIN_FPS="$LIVE_FPS"
        fi
    fi
}

# ── Post / refresh in-game HUD (clear trigger labels, zero ambiguity) ─
_post_live_game_hud() {
    local reason="$1"
    [ "$ENABLE_NOTIFICATIONS" = "1" ] || return 0
    [ "$HUD_MODE" = "OFF" ] && return 0
    [ -n "$CURRENT_GAME" ] || return 0

    if [ "$2" != "skip_read" ]; then
        _read_thermal_hal
        _read_battery_info
        _record_session_peaks
        _record_session_fps
    fi
    _read_live_rr

    local bat_fmt soc_fmt gpu_fmt skin_fmt hal_fmt rr_part fps_part trig_part trig_pretty ts_tag uncap_part cap_part pwr_w_part xos_cap_part now_ts elapsed_m game_title body
    bat_fmt="$((BAT_TEMP_DC / 10)).$((BAT_TEMP_DC % 10))C"
    soc_fmt="$((SOC_TEMP_DC / 10)).$((SOC_TEMP_DC % 10))C"
    gpu_fmt="$((GPU_TEMP_DC / 10)).$((GPU_TEMP_DC % 10))C"
    skin_fmt="$((SKIN_TEMP_DC / 10)).$((SKIN_TEMP_DC % 10))C"
    hal_fmt=$(_hal_tag "$HAL_TSTAT" "$HAL_SRC")

    trig_part=""
    if [ "$ACTIVE_MODE" = "THERMAL_SAFE" ]; then
        trig_pretty=$(_trigger_pretty "$THERMAL_TRIGGER")
        if [ -n "$trig_pretty" ] && [ "$trig_pretty" != "NONE" ]; then
            trig_part=" [Por:${trig_pretty}]"
        fi
    fi

    xos_cap_part=""
    [ "${XOS_RR_CAP:-0}" = "1" ] && xos_cap_part=" [XOS-RR-CAP]"

    pwr_w_part=""
    [ "${PWR_W_STR:---}" != "--" ] && pwr_w_part=" ${PWR_W_STR}"

    ts_tag=""
    [ "$EFF_TS_SRC" = "GAME" ] && ts_tag=" | TS:Juego"

    fps_part=""
    if [ "${LIVE_FPS:-0}" -gt 0 ] 2>/dev/null; then
        fps_part=" | ${LIVE_FPS}fps"
    fi

    rr_part=""
    if [ "$EFF_RR" != "off" ]; then
        rr_part=" | Hz:${EFF_RR}(Set)"
    elif [ "${LIVE_SF_HZ:-0}" -gt 0 ] 2>/dev/null; then
        rr_part=" | Hz:${LIVE_SF_HZ}"
    fi

    uncap_part=""
    [ "$EFF_UNCAP" = "1" ] && uncap_part=" | Uncap"

    cap_part=""
    if [ "$GM_API_OK" = "1" ]; then
        cap_part=" | Cap:$(_format_cap_tag compact "$EFF_FPS" "$EFF_DOWN" "$EFF_SOURCE")"
    fi

    now_ts=$(date +%s 2>/dev/null)
    case "$now_ts" in ''|*[!0-9]*) now_ts=$SESSION_START_TS ;; esac
    elapsed_m=$(( (now_ts - SESSION_START_TS) / 60 ))
    [ "$elapsed_m" -lt 0 ] && elapsed_m=0

    game_title="${CURRENT_GAME_LABEL:-${CURRENT_GAME##*.}}"
    body=$(printf '%s%s%s [%s/%s] | SoC:%s GPU:%s\nSkin:%s Bat:%s | HAL:%s Mali:%s\nUI-CPU:%s%%%s%s%s%s%s | %sm | %s %s%%%s' \
        "$ACTIVE_MODE" "$trig_part" "$xos_cap_part" "$CONTROL_MODE" "$CURRENT_CLASS" "$soc_fmt" "$gpu_fmt" \
        "$skin_fmt" "$bat_fmt" "$hal_fmt" "$MALI_THROTTLE" \
        "$CURRENT_HWUI" "$fps_part" "$rr_part" "$ts_tag" "$uncap_part" "$cap_part" "$elapsed_m" "$PWR_MODE" "$BAT_LEVEL" "$pwr_w_part")

    if command -v termux-notification >/dev/null 2>&1; then
        termux-notification \
            --id "$TERMUX_NOTIF_ID" \
            --ongoing \
            --alert-once \
            --priority low \
            --title "CYBER PRIME v1.6.0 - $game_title" \
            --content "$body" >/dev/null 2>&1
        return 0
    fi

    case "$HUD_MODE" in
        EVENT)
            [ "$reason" = "event" ] && _notify_shell "$NOTIF_TAG_LIVE" "CYBER PRIME v1.6.0 - $game_title" "$body"
            ;;
        HUD_60S)
            _notify_shell "$NOTIF_TAG_LIVE" "CYBER PRIME v1.6.0 - $game_title" "$body"
            ;;
        TOAST_60S)
            if [ "$reason" = "event" ]; then
                _notify_shell "$NOTIF_TAG_LIVE" "CYBER PRIME v1.6.0 - $game_title" "$body"
            else
                _toast "$game_title | $ACTIVE_MODE$trig_part${xos_cap_part}${fps_part} | SoC:$soc_fmt | UI:${CURRENT_HWUI}%${rr_part}${pwr_w_part} | ${elapsed_m}m"
            fi
            ;;
    esac
}

# ── Safe Screen-Off ART Worker (max 1 verify-pkg / cycle, abort on wake) ─
_aot_idle_step() {
    [ "$ENABLE_IDLE_AOT" = "1" ] || return 0
    [ -s "$GAMES_ACTIVE" ] || return 0

    local now_ts
    now_ts=$(date +%s 2>/dev/null)
    case "$now_ts" in ''|*[!0-9]*) now_ts=0 ;; esac
    [ "$now_ts" -gt 0 ] || return 0

    if [ "$LAST_AOT_SCAN_TS" -gt 0 ] && [ $((now_ts - LAST_AOT_SCAN_TS)) -lt 300 ]; then
        return 0
    fi
    LAST_AOT_SCAN_TS="$now_ts"

    _read_battery_info
    _read_thermal_hal

    if [ "$PWR_MODE" = "BAT" ] && [ "$BAT_LEVEL" -lt 30 ]; then
        _write_aot_status "SKIP:LOW_BAT(${BAT_LEVEL}%)"
        return 0
    fi
    if [ "$BAT_TEMP_DC" -ge 385 ] || { [ "$SOC_TEMP_DC" -gt 0 ] && [ "$SOC_TEMP_DC" -ge 600 ]; } || [ "$HAL_TSTAT" -gt 0 ]; then
        _write_aot_status "SKIP:WARM"
        return 0
    fi

    local p last_ts cpid
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        _is_screen_awake && return 0

        _get_game_rule "$p"
        [ "$RULE_AOT" = "0" ] && continue

        last_ts=$(_get_aot_stamp "$p")
        [ $((now_ts - last_ts)) -lt 86400 ] && continue

        if _check_pkg_needs_aot "$p"; then
            _is_screen_awake && return 0
            _set_aot_stamp "$p" "$now_ts"
            _write_aot_status "COMPILING:$p"
            cmd package compile -m speed-profile "$p" >/dev/null 2>&1 &
            cpid=$!
            while [ -d "/proc/$cpid" ]; do
                local pst
                pst=$(awk '/^State:/ {print $2; exit}' "/proc/$cpid/status" 2>/dev/null)
                [ -z "$pst" ] || [ "$pst" = "Z" ] && break
                if _is_screen_awake; then
                    kill "$cpid" >/dev/null 2>&1
                    wait "$cpid" 2>/dev/null
                    _write_aot_status "ABORTED_WAKE:$p"
                    return 0
                fi
                sleep 2
            done
            wait "$cpid" 2>/dev/null
            _write_aot_status "OK:$p"
            return 0
        fi
    done < "$GAMES_ACTIVE"

    _write_aot_status "CLEAN:ALL_PROFILE"
}

# ── Enter / Watch / Leave game session ─────────────────────────
_enter_game() {
    local pkg="$1"
    CURRENT_GAME="$pkg"
    CURRENT_GAME_LABEL=$(_resolve_game_label "$pkg")
    LAST_STATE="game"
    CURRENT_CLASS=$(_effective_game_class "$pkg")

    SESSION_START_TS=$(date +%s 2>/dev/null)
    case "$SESSION_START_TS" in ''|*[!0-9]*) SESSION_START_TS=0 ;; esac

    SUST_STREAK=0
    GUARD_STREAK=0
    THERMAL_TRIGGER="NONE"
    SESSION_TRIGGERS=""
    rm -f "$FPS_SAMPLES_FILE" 2>/dev/null
    SESSION_LAST_TRIGGER="NONE"
    SESSION_TRIGGERS=""
    : > "$FPS_SAMPLES_FILE" 2>/dev/null
    LIVE_FPS="0"
    TIME_ESPORTS_S=0
    TIME_SUST_S=0
    TIME_TSAFE_S=0
    SESSION_FPS_SUM=0
    SESSION_FPS_CNT=0
    SESSION_MIN_FPS=0
    SESSION_HZ_START=0
    SESSION_HZ_MIN=0
    SESSION_PWR_SUM_MW=0
    SESSION_PWR_CNT=0
    SESSION_XOS_RRCAP=0
    LAST_LOOP_TS="$SESSION_START_TS"

    _read_thermal_hal
    _read_battery_info
    PREV_SOC_DC="$SOC_TEMP_DC"
    SOC_RATE_DC=0
    SESSION_START_TEMP_DC="$BAT_TEMP_DC"
    SESSION_MAX_TEMP_DC="$BAT_TEMP_DC"
    SESSION_MAX_SOC_DC="$SOC_TEMP_DC"
    SESSION_MAX_GPU_DC="$GPU_TEMP_DC"
    SESSION_MAX_SKIN_DC="$SKIN_TEMP_DC"
    SESSION_MAX_MALI_THR="$MALI_THROTTLE"
    SESSION_MAX_HAL_STAT="$HAL_TSTAT"
    SESSION_MAX_HAL_SRC="$HAL_SRC"
    SESSION_GUARD_HITS=0

    if [ "$CURRENT_CLASS" = "EMU" ] && [ "$ENABLE_EMU_MEM_PREP" = "1" ]; then
        ( _prep_emulator_memory "$pkg" ) &
    fi

    ACTIVE_MODE="BALANCED"
    _compute_target_game_mode
    _record_session_power
    if [ "$TARGET_MODE" = "THERMAL_SAFE" ]; then
        SESSION_GUARD_HITS=1
        _add_session_trigger "$THERMAL_TRIGGER"
        if [ "$EFF_TS_TRIM" = "1" ] && [ "$CURRENT_CLASS" != "EMU" ]; then
            ( _prep_emulator_memory "$pkg" ) &
        fi
    fi
    _apply_game_mode_state "$TARGET_MODE" "$pkg"
    _boost_game_pids "$pkg"
    _record_session_hz

    _write_status "skip_read"
    _post_live_game_hud "event" "skip_read"
}

_log_session_summary() {
    local pkg="$1" now_ts dur_s dur_m s_bat m_bat m_soc m_gpu m_skin m_hal stamp label
    local e_dur s_dur ts_dur hz_str fps_str avg_fps trig_p pwr_log avg_w cap_log
    now_ts=$(date +%s 2>/dev/null)
    case "$now_ts" in ''|*[!0-9]*) now_ts=$SESSION_START_TS ;; esac
    dur_s=$((now_ts - SESSION_START_TS))
    [ "$dur_s" -lt 0 ] && dur_s=0
    dur_m=$(( (dur_s + 30) / 60 ))

    label="${CURRENT_GAME_LABEL:-${pkg##*.}}"
    s_bat="$((SESSION_START_TEMP_DC / 10)).$((SESSION_START_TEMP_DC % 10))C"
    m_bat="$((SESSION_MAX_TEMP_DC / 10)).$((SESSION_MAX_TEMP_DC % 10))C"
    m_soc="$((SESSION_MAX_SOC_DC / 10)).$((SESSION_MAX_SOC_DC % 10))C"
    m_gpu="$((SESSION_MAX_GPU_DC / 10)).$((SESSION_MAX_GPU_DC % 10))C"
    m_skin="$((SESSION_MAX_SKIN_DC / 10)).$((SESSION_MAX_SKIN_DC % 10))C"
    m_hal=$(_hal_tag "$SESSION_MAX_HAL_STAT" "$SESSION_MAX_HAL_SRC")
    trig_p="${SESSION_TRIGGERS:-$(_trigger_pretty "${SESSION_LAST_TRIGGER:-NONE}")}"
    stamp=$(date '+%Y-%m-%d %H:%M' 2>/dev/null)

    e_dur=$(_fmt_dur_compact "$TIME_ESPORTS_S")
    s_dur=$(_fmt_dur_compact "$TIME_SUST_S")
    ts_dur=$(_fmt_dur_compact "$TIME_TSAFE_S")

    hz_str="--"
    if [ "$SESSION_HZ_START" -gt 0 ]; then
        if [ "$SESSION_HZ_MIN" -gt 0 ] && [ "$SESSION_HZ_MIN" -ne "$SESSION_HZ_START" ]; then
            hz_str="${SESSION_HZ_START}->${SESSION_HZ_MIN}"
        else
            hz_str="${SESSION_HZ_START}"
        fi
    fi

    fps_str="--"
    if [ "$SESSION_FPS_CNT" -gt 0 ]; then
        avg_fps=$(( (SESSION_FPS_SUM + SESSION_FPS_CNT / 2) / SESSION_FPS_CNT ))
        p5_fps=""
        if [ -s "$FPS_SAMPLES_FILE" ]; then
            p5_fps=$(sort -n "$FPS_SAMPLES_FILE" 2>/dev/null | awk '
                { v = $1 + 0; if (v >= 15) { n++; a[n] = v } }
                END {
                    if (n >= 5) {
                        idx = int(n * 0.05)
                        if (idx < 1) idx = 1
                        print a[idx]
                    }
                }
            ')
        fi
        if [ -n "$p5_fps" ]; then
            fps_str="${avg_fps}/p5:${p5_fps}/min:${SESSION_MIN_FPS}"
        else
            fps_str="${avg_fps}/${SESSION_MIN_FPS}"
        fi
    fi

    pwr_log="$PWR_MODE"
    if [ "$SESSION_PWR_CNT" -gt 0 ]; then
        avg_w=$(awk -v s="$SESSION_PWR_SUM_MW" -v c="$SESSION_PWR_CNT" '
            BEGIN {
                w = (s / c) / 1000.0
                if (w > 0.05)       printf "+%.1fW", w
                else if (w < -0.05) printf "%.1fW", w
                else                printf "0.0W"
            }
        ')
        [ -n "$avg_w" ] && pwr_log="${PWR_MODE}(${avg_w})"
    fi

    cap_log=""
    [ "${SESSION_XOS_RRCAP:-0}" = "1" ] && cap_log=" | xos_cap=1"

    printf '%s | %s [%s] | %sm | E:%s S:%s TS:%s | bat=%s->%s soc=%s gpu=%s skin=%s hal=%s mali=%s | ts=%s(%s) | trig=%s | hz=%s | fps=%s | guard=%s | pwr=%s%s\n' \
        "${stamp:-now}" "$label" "$CURRENT_CLASS" "$dur_m" \
        "$e_dur" "$s_dur" "$ts_dur" \
        "$s_bat" "$m_bat" "$m_soc" "$m_gpu" "$m_skin" "$m_hal" "$SESSION_MAX_MALI_THR" \
        "${EFF_TS_SRC:-GLOBAL}" "${EFF_TS_SENS:-ESTANDAR}" "${trig_p:-NONE}" "$hz_str" "$fps_str" "$SESSION_GUARD_HITS" "$pwr_log" "$cap_log" \
        >> "$SESSION_LOG" 2>/dev/null

    if [ -f "$SESSION_LOG" ]; then
        tail -n 30 "$SESSION_LOG" > "$SESSION_LOG.tmp" 2>/dev/null && mv -f "$SESSION_LOG.tmp" "$SESSION_LOG"
    fi
}

_leave_game() {
    local pkg="$CURRENT_GAME"
    _log_session_summary "$pkg"

    LAST_STATE="idle"
    CURRENT_GAME=""
    CURRENT_GAME_LABEL="none"
    CURRENT_CLASS="NONE"
    LIVE_FPS="0"
    SUST_STREAK=0
    GUARD_STREAK=0
    THERMAL_TRIGGER="NONE"
    SESSION_TRIGGERS=""
    rm -f "$FPS_SAMPLES_FILE" 2>/dev/null

    _cancel_live_hud

    if [ "$ENABLE_GAME_MODE_API" = "1" ] && [ "$GM_API_OK" = "1" ] && [ -n "$pkg" ]; then
        if _list_has_pkg "$TOUCHED_TEMP_INTERV" "$pkg"; then
            _sync_game_intervention "$pkg" "off" "off" 1
        fi
        cmd game mode standard "$pkg" >/dev/null 2>&1
    fi

    _apply_idle_mode
    _write_status

    if [ "$NOTIFY_ON_EXIT" = "1" ]; then
        local max_bat="$((SESSION_MAX_TEMP_DC / 10)).$((SESSION_MAX_TEMP_DC % 10))C"
        local max_soc="$((SESSION_MAX_SOC_DC / 10)).$((SESSION_MAX_SOC_DC % 10))C"
        local fps_msg=""
        if [ "$SESSION_FPS_CNT" -gt 0 ]; then
            fps_msg=" | FPS:$(( (SESSION_FPS_SUM + SESSION_FPS_CNT / 2) / SESSION_FPS_CNT ))avg"
        fi
        _toast "Idle ($ACTIVE_MODE) | Max Bat:$max_bat SoC:$max_soc${fps_msg}"
    fi
}

_watch_game_session() {
    local game="$1"
    local fg_tick=0
    local thermal_tick=0
    local notif_tick=0
    local loop_now dt

    LAST_LOOP_TS=$(date +%s 2>/dev/null)
    case "$LAST_LOOP_TS" in ''|*[!0-9]*) LAST_LOOP_TS=0 ;; esac

    while true; do
        if [ -f "$RELOAD_FLAG" ]; then
            rm -f "$RELOAD_FLAG"
            _load_config
            CURRENT_GAME_LABEL=$(_resolve_game_label "$game")
            CURRENT_CLASS=$(_effective_game_class "$game")
            CYBER_ONESHOT=1
            _compute_target_game_mode
            CYBER_ONESHOT=0
            if [ "$TARGET_MODE" = "THERMAL_SAFE" ]; then
                if [ "$ACTIVE_MODE" != "THERMAL_SAFE" ]; then
                    SESSION_GUARD_HITS=$((SESSION_GUARD_HITS + 1))
                    if [ "$EFF_TS_TRIM" = "1" ]; then
                        ( _prep_emulator_memory "$game" ) &
                    fi
                fi
                _add_session_trigger "$THERMAL_TRIGGER"
            fi
            _apply_game_mode_state "$TARGET_MODE" "$game"
            _boost_game_pids "$game"
            _record_session_hz
            _write_status "skip_read"
            if [ "$HUD_MODE" = "OFF" ]; then
                _cancel_live_hud
            else
                _post_live_game_hud "event" "skip_read"
            fi
            notif_tick=0
        fi

        if [ -f "$RESCAN_FLAG" ]; then
            rm -f "$RESCAN_FLAG"
            _write_status
        fi

        pidof -s "$game" >/dev/null 2>&1 || break

        loop_now=$(date +%s 2>/dev/null)
        case "$loop_now" in ''|*[!0-9]*) loop_now=0 ;; esac
        if [ "$LAST_LOOP_TS" -gt 0 ] && [ "$loop_now" -ge "$LAST_LOOP_TS" ]; then
            dt=$((loop_now - LAST_LOOP_TS))
            [ "$dt" -gt 60 ] && dt="$GAME_CHECK_INTERVAL"
        else
            dt="$GAME_CHECK_INTERVAL"
        fi
        [ "$dt" -le 0 ] && dt="$GAME_CHECK_INTERVAL"
        LAST_LOOP_TS="$loop_now"

        case "$ACTIVE_MODE" in
            ESPORTS)      TIME_ESPORTS_S=$((TIME_ESPORTS_S + dt)) ;;
            SUSTAINED)    TIME_SUST_S=$((TIME_SUST_S + dt)) ;;
            THERMAL_SAFE) TIME_TSAFE_S=$((TIME_TSAFE_S + dt)) ;;
        esac

        fg_tick=$((fg_tick + dt))
        thermal_tick=$((thermal_tick + dt))
        notif_tick=$((notif_tick + dt))

        if [ "$fg_tick" -ge "$FG_VERIFY_INTERVAL" ]; then
            fg_tick=0
            local cur_fg
            cur_fg=$(_fg_pkg)
            if [ -n "$cur_fg" ] && [ "$cur_fg" != "$game" ]; then
                break
            fi
            _boost_game_pids "$game"
        fi

        if [ "$thermal_tick" -ge 12 ]; then
            thermal_tick=0
            _compute_target_game_mode
            _record_session_power
            _record_session_fps
            _record_session_hz
            if [ "$TARGET_MODE" != "$ACTIVE_MODE" ]; then
                if [ "$TARGET_MODE" = "THERMAL_SAFE" ]; then
                    SESSION_GUARD_HITS=$((SESSION_GUARD_HITS + 1))
                    _add_session_trigger "$THERMAL_TRIGGER"
                    if [ "$EFF_TS_TRIM" = "1" ]; then
                        ( _prep_emulator_memory "$game" ) &
                    fi
                fi
                _apply_game_mode_state "$TARGET_MODE" "$game"
                _record_session_hz
                _write_status "skip_read"
                _post_live_game_hud "event" "skip_read"
                notif_tick=0
            else
                if [ "$ACTIVE_MODE" = "THERMAL_SAFE" ]; then
                    _add_session_trigger "$THERMAL_TRIGGER"
                fi
                _write_status "skip_read"
            fi
        fi

        if [ "$notif_tick" -ge 60 ]; then
            notif_tick=0
            _post_live_game_hud "tick"
        fi

        sleep "$GAME_CHECK_INTERVAL"
    done
}

# ── Boot sequence ──────────────────────────────────────────────
rm -f "$STATE_DIR/thermal_map.conf"
_load_config
_apply_cached_props
_boot_hygiene
_discover_games_all
_apply_idle_mode
_write_aot_status "READY"
_write_status

_toast "v1.6.0 Ready ($CONTROL_MODE | T-SAFE:$TS_SENS | HUD:$HUD_MODE)"

# ── Main idle monitoring loop ──────────────────────────────────
IDLE_ACCUM=0
while true; do
    if [ -f "$RELOAD_FLAG" ]; then
        rm -f "$RELOAD_FLAG"
        _load_config
        _apply_idle_mode
        _write_status
    fi

    if [ -f "$RESCAN_FLAG" ]; then
        rm -f "$RESCAN_FLAG"
        _write_status
    fi

    if [ "$IDLE_ACCUM" -ge "$IDLE_CHECK_INTERVAL" ]; then
        IDLE_ACCUM=0
        if _is_screen_awake; then
            SCREEN_OFF_SECS=0
            if [ -s "$GAMES_ACTIVE" ]; then
                FG=$(_fg_pkg)
                if [ -n "$FG" ] && grep -Fxq "$FG" "$GAMES_ACTIVE" 2>/dev/null; then
                    _enter_game "$FG"
                    _watch_game_session "$FG"
                    _leave_game
                    continue
                fi
            fi
        else
            SCREEN_OFF_SECS=$((SCREEN_OFF_SECS + IDLE_CHECK_INTERVAL))
            if [ "$SCREEN_OFF_SECS" -ge 120 ]; then
                _aot_idle_step
            fi
        fi
    fi

    sleep 2
    IDLE_ACCUM=$((IDLE_ACCUM + 2))
done
