# GT 30 PRO CYBER PRIME — Agent Engineering Rules (`AGENTS.md`)

> Automatically read by Antigravity (PC & Android) or any coding agent working on this repository.

## 1. Target Device & Verified Environment
- **Device:** Infinix GT 30 Pro (`X6873`), MediaTek `MT6897` (Dimensity 8350), Mali-G615 MC6, 144 Hz AMOLED.
- **OS:** Android 16 / XOS 16.3.0.
- **Primary Runtime:** **Non-Root AxManager / Shizuku (`uid=2000`)**, with optional Root (`uid=0`) enhancements guarded behind `[ "$IS_ROOT" = "1" ]`.

## 2. Hard Non-Negotiable Policies
1. **Zero-Debloat:** NEVER disable, freeze, uninstall, or interfere with XOS apps or hardware features (`XArena`, `GT Triggers`, `Bypass Charging`, `Glass UI`, telephony, audio, messaging).
2. **Zero-Placebo:** NEVER add commands or properties that fail silently or are ignored on XOS 16.3.0 non-root:
   - **BLOCKED on non-root XOS 16.3.0 (do NOT re-introduce):**
     - `cmd game` / `device_config put game_overlay` (`Failed transaction 2147483646` / `SecurityException`) — must remain dynamically probed (`_probe_gamemanager_api`) and hidden in WebUI when `GM_API_OK != 1`.
     - `SFCOMP` (`debug.sf.*_phase_offset_ns`) — ignored live on MT6897 (`MTKDuration`/`WorkDuration`).
     - `settaskprofile` and negative `renice` on game PIDs when `IS_ROOT != 1` (`/dev/cpuctl` and `/dev/cpuset` are `system:system 0664`, `Operation not permitted`).
     - `debug.hwui.target_gpu_time_percent` — does not exist in upstream AOSP `Properties.cpp`.
     - `GMS_DOZE`, hot `debug.hwui.renderer` switching, or writing to kernel `/sys/` nodes without root.
3. **Full Reversible Rollback:** Every persistent `settings` key or `debug.*` prop modified MUST be backed up once into `/data/local/tmp/cyber_prime/markers/` (`system.<key>`, `global.<key>`, `prop.<prop>`, plus `rr_override_active`) and restored on game exit, boot recovery, signal trap, and `uninstall.sh`. Always preserve `tran_refresh_mode=10000` (Auto).
4. **POSIX / Android `mksh` Safety:**
   - Scripts run under `/system/bin/sh` (`mksh`, 32-bit signed arithmetic on some builds).
   - Never compare nanosecond timestamps (`15+` digits) with shell `[ -gt ]`; use `awk` float/double comparison (`_read_live_fps`).
   - Never use `$10` directly; use `shift 9; VAR="$1"`.
   - In `_aot_idle_step`, check `/proc/$cpid/status` for `State: Z` instead of `kill -0` to avoid `mksh` zombie hang traps.
   - Always validate all `.sh` files with `sh -n` before shipping.
5. **Release Packaging:** The installable AxManager `.zip` MUST contain ONLY the 9 module files (`module.prop`, `customize.sh`, `service.sh`, `action.sh`, `uninstall.sh`, `cyber_lib.sh`, `cyber_ctl.sh`, `games_extra.txt`, `webroot/index.html`). Use `scripts/build_zip.sh`.

## 3. Verified Working Knobs on XOS 16.3.0 (`uid=2000`)
- `dumpsys thermalservice` (`ThermalHAL AIDL 3`: `SOC`, `CPU`, `GPU`, `SKIN`, `BATTERY`, `mali` cooling device).
- `settings get system tran_board_temperature`.
- `settings get/put system tran_refresh_mode` (`10000`=Auto, `60`/`90`/`120`/`144`).
- `dumpsys SurfaceFlinger` (`activeMode` `vsyncRate`) + `--list` (`RequestedLayerState{...}`) + `--latency "<layer>"` (real live FPS in pure shell).
- `debug.hwui.target_cpu_time_percent` (AOSP real default = `70%`), `debug.hwui.use_hint_manager`, `debug.sf.enable_adpf_cpu_hint`, `debug.graphics.game_default_frame_rate.disabled`.
- `dumpsys power` (`mWakefulness=Awake`) + `cmd package compile -m speed-profile` (screen-off `AotWorker`).
- `am send-trim-memory <pkg> RUNNING_LOW` (cooperative cache trim for `EMU` / optional `T-SAFE`).
