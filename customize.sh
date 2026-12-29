#!/system/bin/sh
# GT 30 PRO CYBER PRIME — customize.sh (v2.3.0)
# Author: CYBERxEVO
# Target: Infinix GT 30 Pro (X6873 / MT6897) — Android 16 / XOS 16.3.0
# Strict Policy: ZERO app/service disabling, ZERO UX feature removal.

MODDIR="${MODPATH:-${0%/*}}"
STATE_DIR="/data/local/tmp/cyber_prime"
MARKER_DIR="$STATE_DIR/markers"
CONFIG_FILE="$STATE_DIR/config.conf"
STRINGSLOG="$STATE_DIR/stringslog"
GAMES_CUSTOM="$STATE_DIR/games_custom.txt"
GAMES_EXCLUDE="$STATE_DIR/games_exclude.txt"
USER_SD_GAMES="/storage/emulated/0/Download/CYBER_PRIME_games.txt"

if [ "$AXERON" = "true" ] || ! command -v ui_print >/dev/null 2>&1; then
    print_msg() { printf '%s\n' "$1"; }
else
    print_msg() { ui_print "$1"; }
fi

mkdir -p "$STATE_DIR" "$MARKER_DIR"
chmod 755 "$STATE_DIR" "$MARKER_DIR" 2>/dev/null
printf '%s\n' "$MODDIR" > "$STATE_DIR/moddir.txt"

if [ -f "$MODDIR/cyber_lib.sh" ]; then
    cp -f "$MODDIR/cyber_lib.sh" "$STATE_DIR/cyber_lib.sh"
    chmod 755 "$STATE_DIR/cyber_lib.sh"
    . "$MODDIR/cyber_lib.sh"
fi

if [ -f "$MODDIR/bin/cyber_prime_d" ]; then
    cp -f "$MODDIR/bin/cyber_prime_d" "$STATE_DIR/cyber_prime_d"
    chmod 755 "$STATE_DIR/cyber_prime_d"
fi

if [ -f "$MODDIR/cyber_ctl.sh" ]; then
    cp -f "$MODDIR/cyber_ctl.sh" "$STATE_DIR/cyber_ctl.sh"
    chmod 755 "$STATE_DIR/cyber_ctl.sh"
fi

if [ -s "$MODDIR/games_extra.txt" ]; then
    cp -f "$MODDIR/games_extra.txt" "$STATE_DIR/games_extra.txt"
    chmod 644 "$STATE_DIR/games_extra.txt"
fi

_prop_get() {
    if command -v resetprop >/dev/null 2>&1; then
        resetprop "$1" 2>/dev/null
    else
        getprop "$1" 2>/dev/null
    fi
}

_prop_exists() {
    local prop="$1"
    if command -v resetprop >/dev/null 2>&1; then
        resetprop "$prop" >/dev/null 2>&1 && return 0 || return 1
    fi
    local ctx
    ctx=$(getprop -Z "$prop" 2>/dev/null)
    [ -n "$ctx" ] && return 0
    [ -n "$(getprop "$prop" 2>/dev/null)" ] && return 0
    return 1
}

_set_setting_backed_up() {
    local ns="$1" key="$2" newval="$3" marker="$MARKER_DIR/${ns}.${key}"
    local cur
    cur=$(settings get "$ns" "$key" 2>/dev/null)
    [ -f "$marker" ] || printf '%s\n' "${cur:-null}" > "$marker"
    settings put "$ns" "$key" "$newval" >/dev/null 2>&1
}

print_msg ""
if command -v _print_cyber_banner >/dev/null 2>&1; then
    _print_cyber_banner
fi

BRAND=$(_prop_get ro.product.brand)
MODEL=$(_prop_get ro.product.model)
DEVICE=$(_prop_get ro.product.device)
PLATFORM=$(_prop_get ro.board.platform)
ANDROID_VER=$(_prop_get ro.build.version.release)
SDK_VER=$(_prop_get ro.build.version.sdk)
XOS_VER=$(_prop_get ro.os.version)
[ -z "$XOS_VER" ] && XOS_VER=$(_prop_get ro.tranos.version)
RAM_MB=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo 2>/dev/null)
PRIME_MHZ=$(cat /sys/devices/system/cpu/cpu7/cpufreq/cpuinfo_max_freq 2>/dev/null | awk '{print int($1/1000)}')
GOV_PRIME=$(cat /sys/devices/system/cpu/cpu7/cpufreq/scaling_governor 2>/dev/null)

print_msg "  Brand    : ${BRAND:-unknown}"
print_msg "  Model    : ${MODEL:-unknown} (${DEVICE:-unknown})"
print_msg "  Platform : ${PLATFORM:-unknown} (Prime ${PRIME_MHZ:-0}MHz / ${GOV_PRIME:-unknown})"
print_msg "  Memory   : ${RAM_MB:-0} MB"
print_msg "  OS       : Android ${ANDROID_VER:-?} (API ${SDK_VER:-?}) / ${XOS_VER:-XOS}"
print_msg "  Mode     : $([ "${IS_ROOT:-0}" = "1" ] && echo "ROOT (uid=0)" || echo "NON-ROOT AxManager/Shell")"
print_msg "----------------------------------------------------"

IDENT_LC=$(printf '%s %s %s %s' "$BRAND" "$MODEL" "$DEVICE" "$PLATFORM" | tr '[:upper:]' '[:lower:]')
case "$IDENT_LC" in
    *x6873*|*"gt 30 pro"*|*mt6897*)
        print_msg "  [OK] Target matched: Infinix GT 30 Pro (MT6897)"
        ;;
    *infinix*|*tecno*|*transsion*|*mt68*|*mt69*)
        print_msg "  [!] Transsion/MediaTek compatible mode active"
        ;;
    *)
        print_msg "  [!] Generic Android 16 safe mode active"
        ;;
esac

if command -v _read_thermal_hal >/dev/null 2>&1; then
    _read_thermal_hal
    print_msg "  [OK] ThermalHAL: SoC=$((SOC_TEMP_DC/10)).$((SOC_TEMP_DC%10))C GPU=$((GPU_TEMP_DC/10)).$((GPU_TEMP_DC%10))C Skin=$((SKIN_TEMP_DC/10)).$((SKIN_TEMP_DC%10))C Board=$((BOARD_TEMP_DC/10)).$((BOARD_TEMP_DC%10))C HAL=$(_hal_tag "$HAL_TSTAT" "$HAL_SRC")"
fi

if command -v _probe_gamemanager_api >/dev/null 2>&1; then
    _probe_gamemanager_api
    if [ "$GM_API_OK" = "1" ]; then
        print_msg "  [OK] Android GameManager CLI: Supported"
    else
        print_msg "  [i] GameManager CLI blocked by ROM (expected on XOS 16.3.0)"
    fi
fi

rm -f "$STATE_DIR/thermal_map.conf"

if [ ! -f "$CONFIG_FILE" ]; then
cat <<'EOF' > "$CONFIG_FILE"
# GT 30 PRO CYBER PRIME v2.2.0 — Configuration
# Author: CYBERxEVO
CONTROL_MODE=AUTO
PROFILE_MODE=BALANCED
HUD_MODE=EVENT
HUD_INTERVAL=60
NOTIF_SRC=SHELL
XOS_CPU_BOOST=OFF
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
ENABLE_BG_CONSTANTS=0
IDLE_CHECK_INTERVAL=10
GAME_CHECK_INTERVAL=3
FG_VERIFY_INTERVAL=15
TS_MODE=AUTO
TS_SENS=ESTANDAR
TS_RR=90
TS_HWUI=52
TS_HINT=1
TS_SF_ADPF=1
TS_KEEP_UNCAP=0
TS_OVERRIDE_RR=0
TS_TRIM=0
EOF
else
    grep -q '^CONTROL_MODE=' "$CONFIG_FILE" || printf '\nCONTROL_MODE=AUTO\n' >> "$CONFIG_FILE"
    grep -q '^HUD_MODE=' "$CONFIG_FILE" || printf 'HUD_MODE=EVENT\n' >> "$CONFIG_FILE"
    grep -q '^HUD_INTERVAL=' "$CONFIG_FILE" || printf 'HUD_INTERVAL=60\n' >> "$CONFIG_FILE"
    grep -q '^NOTIF_SRC=' "$CONFIG_FILE" || printf 'NOTIF_SRC=SHELL\n' >> "$CONFIG_FILE"
    grep -q '^XOS_CPU_BOOST=' "$CONFIG_FILE" || printf 'XOS_CPU_BOOST=OFF\n' >> "$CONFIG_FILE"
    grep -q '^NOTIFY_ON_EXIT=' "$CONFIG_FILE" || printf 'NOTIFY_ON_EXIT=1\n' >> "$CONFIG_FILE"
    grep -q '^ENABLE_EMU_MEM_PREP=' "$CONFIG_FILE" || printf 'ENABLE_EMU_MEM_PREP=1\n' >> "$CONFIG_FILE"
    grep -q '^ENABLE_SF_ADPF_HINT=' "$CONFIG_FILE" || printf 'ENABLE_SF_ADPF_HINT=1\n' >> "$CONFIG_FILE"
    grep -q '^GLOBAL_UNCAP_60HZ=' "$CONFIG_FILE" || printf 'GLOBAL_UNCAP_60HZ=0\n' >> "$CONFIG_FILE"
    grep -q '^ENABLE_IDLE_AOT=' "$CONFIG_FILE" || printf 'ENABLE_IDLE_AOT=1\n' >> "$CONFIG_FILE"
    grep -q '^ENABLE_LIVE_FPS=' "$CONFIG_FILE" || printf 'ENABLE_LIVE_FPS=1\n' >> "$CONFIG_FILE"
    grep -q '^ENABLE_BG_CONSTANTS=' "$CONFIG_FILE" || printf 'ENABLE_BG_CONSTANTS=0\n' >> "$CONFIG_FILE"
    grep -q '^TS_MODE=' "$CONFIG_FILE" || printf 'TS_MODE=AUTO\n' >> "$CONFIG_FILE"
    grep -q '^TS_SENS=' "$CONFIG_FILE" || printf 'TS_SENS=ESTANDAR\n' >> "$CONFIG_FILE"
    grep -q '^TS_RR=' "$CONFIG_FILE" || printf 'TS_RR=90\n' >> "$CONFIG_FILE"
    grep -q '^TS_HWUI=' "$CONFIG_FILE" || printf 'TS_HWUI=52\n' >> "$CONFIG_FILE"
    grep -q '^TS_HINT=' "$CONFIG_FILE" || printf 'TS_HINT=1\n' >> "$CONFIG_FILE"
    grep -q '^TS_SF_ADPF=' "$CONFIG_FILE" || printf 'TS_SF_ADPF=1\n' >> "$CONFIG_FILE"
    grep -q '^TS_KEEP_UNCAP=' "$CONFIG_FILE" || printf 'TS_KEEP_UNCAP=0\n' >> "$CONFIG_FILE"
    grep -q '^TS_OVERRIDE_RR=' "$CONFIG_FILE" || printf 'TS_OVERRIDE_RR=0\n' >> "$CONFIG_FILE"
    grep -q '^TS_TRIM=' "$CONFIG_FILE" || printf 'TS_TRIM=0\n' >> "$CONFIG_FILE"
fi
chmod 644 "$CONFIG_FILE"

[ -f "$STATE_DIR/game_rules.conf" ] || {
    printf '# Per-game rules (v2.2.0): pkg|class|fps|down|rr|uncap|aot|dnd\n' > "$STATE_DIR/game_rules.conf"
    chmod 644 "$STATE_DIR/game_rules.conf"
}

[ -f "$STATE_DIR/game_ts_rules.conf" ] || {
    printf '# Per-game THERMAL_SAFE overrides (v2.2.0): pkg|sens|rr|hwui|hint|sf_adpf|keep_uncap|override_rr|trim\n' > "$STATE_DIR/game_ts_rules.conf"
    chmod 644 "$STATE_DIR/game_ts_rules.conf"
}

[ -f "$STATE_DIR/game_labels.conf" ] || {
    printf '# Custom game display labels: pkg=Friendly Name\n' > "$STATE_DIR/game_labels.conf"
    chmod 644 "$STATE_DIR/game_labels.conf"
}

if [ ! -f "$GAMES_CUSTOM" ]; then
cat <<'EOF' > "$GAMES_CUSTOM"
# Manual custom games (one package name per line).
EOF
chmod 644 "$GAMES_CUSTOM"
fi

if [ ! -f "$GAMES_EXCLUDE" ]; then
cat <<'EOF' > "$GAMES_EXCLUDE"
# Excluded apps (one package name per line).
EOF
chmod 644 "$GAMES_EXCLUDE"
fi

if [ ! -f "$USER_SD_GAMES" ] && [ -d "/storage/emulated/0/Download" ]; then
cat <<'EOF' > "$USER_SD_GAMES" 2>/dev/null
# GT 30 PRO CYBER PRIME v2.2.0 — Lista Manual de Juegos (CYBERxEVO)
# Agrega un nombre de paquete por linea (ejemplo: com.miHoYo.GenshinImpact)
# Se sincroniza automaticamente al pulsar Action, Rescan en WebUI o reiniciar.
EOF
fi

_dyn_check() {
    local target_glob="$1" pattern="$2" default_val="$3"
    command -v strings >/dev/null 2>&1 || return 0
    for target in $target_glob; do
        [ -f "$target" ] || continue
        strings "$target" 2>/dev/null
    done | grep -E "$pattern" | sort -u | while IFS= read -r prop; do
        case "$prop" in
            *[!a-zA-Z0-9_.-]*|"") continue ;;
            *backpressure*|*latch_unsignaled*|*predict_hwc*|*hwc_vds*|*adpf*|*frame_rate*|*vsync*|*vrr*|*refresh*)
                continue
                ;;
            *.dump_debug_mem_enabled|*.dump_debug_enabled|*.dump_debug_mem_at_QSubmit|\
            *.dump_blas_info_enabled|*.dump_analysis_enabled|*.dump_vk_api_enabled)
                printf '%s false\n' "$prop"
                ;;
            *.dump_debug_mem_size_KB)
                printf '%s 0\n' "$prop"
                ;;
            *)
                [ -n "$default_val" ] && printf '%s %s\n' "$prop" "$default_val"
                ;;
        esac
    done
}

_scan_debug_props() {
    print_msg "  [*] Scanning MT6897 / Mali-G615 debug trace props..."
    {
        _dyn_check "/vendor/lib64/libVkLayer_mtk*.so" "^debug\.mediatek\.vklayer" ""
        _dyn_check "/vendor/lib64/libOpenCL.so" "^debug\.ocl\.trace" "false"
        _dyn_check "/vendor/lib64/egl/libGLES_mali.so" "^debug\.egl\.rgb888_enable$" "false"
        _dyn_check "/system_ext/lib64/libthroughputmode.so" "^debug\.mtk_tflite\.vlog" "false"
        _dyn_check "/system/framework/framework.jar" "^debug\.(surfaceview\.log|surfacecontrol\.log|glsurfaceview\.log|choreographer\.janklog|choreographer\.frameslog)$" "false"
        _dyn_check "/system/framework/services.jar" "^debug\.(multiwindow\.log|wms\.msync\.log|statusbar\.log)$" "false"
    } | sort -u > "$STRINGSLOG" 2>/dev/null
    chmod 644 "$STRINGSLOG" 2>/dev/null
    local count
    count=$(wc -l < "$STRINGSLOG" 2>/dev/null | tr -d ' ')
    print_msg "  [OK] Cached ${count:-0} safe debug trace properties"
}

_install_safe_hygiene() {
    print_msg "  [*] Applying non-destructive logging & ADPF hygiene..."
    _set_setting_backed_up global enable_diskstats_logging 0
    _set_setting_backed_up global activity_starts_logging_enabled 0
    _set_setting_backed_up global foreground_service_starts_logging_enabled 0

    _backup_prop_once debug.hwui.use_buffer_age
    _backup_prop_once debug.hwui.use_hint_manager
    _backup_prop_once debug.hwui.target_cpu_time_percent
    _backup_prop_once debug.sf.enable_adpf_cpu_hint
    _backup_prop_once debug.graphics.game_default_frame_rate.disabled

    _prop_exists debug.hwui.use_buffer_age && setprop debug.hwui.use_buffer_age true >/dev/null 2>&1
    _prop_exists debug.hwui.use_hint_manager && setprop debug.hwui.use_hint_manager true >/dev/null 2>&1
    setprop debug.sf.enable_adpf_cpu_hint true >/dev/null 2>&1

    print_msg "  [OK] Zero apps or system services disabled"
    print_msg "  [OK] XArena, GT Triggers, Glass UI & Bypass untouched"
}

_install_safe_hygiene
_scan_debug_props

print_msg "  [*] Syncing installed games & XArena game_space list..."
_discover_games_all
GCOUNT=$(wc -l < "$STATE_DIR/games_active.txt" 2>/dev/null | tr -d ' ')
XCOUNT=$(wc -l < "$STATE_DIR/games_xarena.txt" 2>/dev/null | tr -d ' ')
print_msg "  [OK] Active games: ${GCOUNT:-0} (XArena: ${XCOUNT:-0})"

chmod 755 "$MODDIR/service.sh" "$MODDIR/uninstall.sh" "$MODDIR/action.sh" "$MODDIR/cyber_lib.sh" "$MODDIR/cyber_ctl.sh" "$MODDIR/bin/cyber_prime_d" 2>/dev/null

print_msg ""
print_msg "===================================================="
print_msg " GT 30 PRO CYBER PRIME v2.3.0 installed!         "
print_msg " Rust + ITaskStackListener + DND/BG + Base64     "
print_msg "===================================================="
print_msg ""
