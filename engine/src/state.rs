//! Marker-backed system rollback, ADPF props, tran_refresh_mode, XOS CPU Boost,
//! emulator RAM trim, and safe screen-off ART compilation.

use crate::config::{Config, GameRule};
use crate::games::{count_active_games, count_xarena_games, user_packages};
use crate::json::JsonObj;
use crate::telemetry::{is_screen_awake, Telemetry};
use crate::thermal::trigger_pretty;
use crate::util::*;
use std::fs;
use std::path::Path;
use std::process::{Command, Stdio};
use std::thread;
use std::time::Duration;

pub struct SystemState {
    pub gm_api_ok: Option<bool>,
    pub rr_override_on: bool,
    pub eff_rr: String,
    pub eff_uncap: bool,
    pub eff_use_hint: bool,
    pub eff_sf_adpf: bool,
    pub eff_cpu_boost: bool,
    pub eff_dnd: bool,
    pub eff_bg_consts: bool,
    pub fg_watch_on: bool,
    pub display_modes: Vec<(i32, i32, String, i32)>, // (w, h, exact_fps_str, rounded_hz)
    pub current_hwui: i32,
}

impl SystemState {
    pub fn new() -> Self {
        Self {
            gm_api_ok: None,
            rr_override_on: Path::new(&format!("{}/rr_override_active", MARKER_DIR)).exists(),
            eff_rr: "off".into(),
            eff_uncap: false,
            eff_use_hint: true,
            eff_sf_adpf: true,
            eff_cpu_boost: false,
            eff_dnd: Path::new(&format!("{}/dnd_active", MARKER_DIR)).exists(),
            eff_bg_consts: Path::new(&format!("{}/bg_consts_active", MARKER_DIR)).exists(),
            fg_watch_on: Path::new(FG_WATCH_PID_FILE).exists(),
            display_modes: Vec::new(),
            current_hwui: 55,
        }
    }

    pub fn probe_gm_api(&mut self) -> bool {
        if let Some(v) = self.gm_api_ok {
            return v;
        }
        let (rc, out) = run_cmd_both("cmd", &["game", "help"]);
        let lc = out.to_ascii_lowercase();
        let blocked = rc != 0
            || lc.contains("failed transaction")
            || lc.contains("unknown command")
            || lc.contains("securityexception");
        let ok = !blocked;
        self.gm_api_ok = Some(ok);
        ok
    }

    pub fn backup_prop_once(prop: &str) {
        let marker = format!("{}/prop.{}", MARKER_DIR, prop);
        if Path::new(&marker).exists() {
            return;
        }
        ensure_dirs();
        let cur = getprop(prop);
        let val = if cur.is_empty() { "__EMPTY__\n".into() } else { format!("{}\n", cur) };
        write_atomic(&marker, &val);
    }

    pub fn set_debug_prop_tracked(prop: &str, val: &str) {
        Self::backup_prop_once(prop);
        if getprop(prop) != val {
            let _ = setprop(prop, val);
        }
    }

    pub fn backup_sys_setting_once(key: &str) {
        let marker = format!("{}/system.{}", MARKER_DIR, key);
        if Path::new(&marker).exists() {
            return;
        }
        ensure_dirs();
        let cur = settings_get("system", key);
        let val = if cur.is_empty() { "null\n".into() } else { format!("{}\n", cur) };
        write_atomic(&marker, &val);
    }

    pub fn restore_sys_setting_and_rm(key: &str) {
        let marker = format!("{}/system.{}", MARKER_DIR, key);
        if !Path::new(&marker).exists() {
            return;
        }
        let orig = read_trimmed(&marker);
        if orig.is_empty() || orig == "null" {
            let _ = settings_del("system", key);
        } else {
            let _ = settings_put("system", key, &orig);
        }
        let _ = fs::remove_file(&marker);
    }

    pub fn backup_global_setting_once(key: &str) {
        let marker = format!("{}/global.{}", MARKER_DIR, key);
        if Path::new(&marker).exists() {
            return;
        }
        ensure_dirs();
        let cur = settings_get("global", key);
        let val = if cur.is_empty() || cur == "null" { "null\n".into() } else { format!("{}\n", cur) };
        write_atomic(&marker, &val);
    }

    pub fn restore_global_setting_and_rm(key: &str) {
        let marker = format!("{}/global.{}", MARKER_DIR, key);
        if !Path::new(&marker).exists() {
            return;
        }
        let orig = read_trimmed(&marker);
        if orig.is_empty() || orig == "null" {
            let _ = settings_del("global", key);
        } else {
            let _ = settings_put("global", key, &orig);
        }
        let _ = fs::remove_file(&marker);
    }

    pub fn ensure_display_modes(&mut self) {
        if !self.display_modes.is_empty() {
            return;
        }
        let dump = run_cmd("dumpsys", &["display"]);
        for line in dump.lines() {
            if let Some(start) = line.find("supportedModes [") {
                let slice = &line[start + 16..];
                let end = slice.find(']').unwrap_or(slice.len());
                let modes_blob = &slice[..end];
                for chunk in modes_blob.split('{') {
                    if !chunk.contains("width=") || !chunk.contains("fps=") {
                        continue;
                    }
                    let extract = |k: &str| -> Option<String> {
                        let p = chunk.find(k)?;
                        let r = &chunk[p + k.len()..];
                        let e = r.find([',', '}']).unwrap_or(r.len());
                        Some(r[..e].trim().to_string())
                    };
                    if let (Some(ws), Some(hs), Some(fs)) = (extract("width="), extract("height="), extract("fps=")) {
                        if let (Ok(w), Ok(h), Ok(f)) = (ws.parse::<i32>(), hs.parse::<i32>(), fs.parse::<f64>()) {
                            let rounded = (f + 0.5) as i32;
                            if !self.display_modes.iter().any(|m| m.3 == rounded) {
                                self.display_modes.push((w, h, fs, rounded));
                            }
                        }
                    }
                }
                if !self.display_modes.is_empty() {
                    break;
                }
            }
        }
    }

    pub fn apply_display_pref(&mut self, target: &str) {
        let Ok(target_hz) = target.parse::<i32>() else { return };
        self.ensure_display_modes();
        let Some((w, h, exact_fps, _)) = self.display_modes.iter().find(|m| (m.3 - target_hz).abs() <= 1).cloned() else {
            return;
        };
        let marker = format!("{}/display_pref_active", MARKER_DIR);
        if !Path::new(&marker).exists() {
            write_atomic(&marker, "1\n");
        }
        let ws = w.to_string();
        let hs = h.to_string();
        let _ = run_cmd_ok("cmd", &["display", "set-user-preferred-display-mode", &ws, &hs, &exact_fps, "0"]);
    }

    pub fn restore_display_pref(&mut self) {
        let marker = format!("{}/display_pref_active", MARKER_DIR);
        if !Path::new(&marker).exists() {
            return;
        }
        let _ = run_cmd_ok("cmd", &["display", "clear-user-preferred-display-mode", "0"]);
        let _ = fs::remove_file(&marker);
    }

    pub fn apply_dnd(&mut self, enable: bool) {
        let marker = format!("{}/dnd_active", MARKER_DIR);
        if enable {
            if !Path::new(&marker).exists() {
                let cur_zen = settings_get("global", "zen_mode");
                // Respect user's own DND if already active before entering the game
                if !cur_zen.is_empty() && cur_zen != "null" && cur_zen != "0" {
                    return;
                }
                write_atomic(&marker, "1\n");
            }
            if settings_get("global", "zen_mode") == "0" || settings_get("global", "zen_mode") == "null" {
                let _ = run_cmd_ok("cmd", &["notification", "set_dnd", "priority"]);
            }
            self.eff_dnd = true;
        } else if Path::new(&marker).exists() {
            let _ = run_cmd_ok("cmd", &["notification", "set_dnd", "off"]);
            let _ = fs::remove_file(&marker);
            self.eff_dnd = false;
        } else {
            self.eff_dnd = false;
        }
    }

    pub fn apply_bg_constants(&mut self, enable: bool) {
        let marker = format!("{}/bg_consts_active", MARKER_DIR);
        if enable {
            if !Path::new(&marker).exists() {
                Self::backup_global_setting_once("activity_manager_constants");
                Self::backup_global_setting_once("job_scheduler_constants");
                Self::backup_global_setting_once("app_standby_constants");
                write_atomic(&marker, "1\n");
            }
            let _ = settings_put("global", "activity_manager_constants", "max_cached_processes=16,service_restart_duration=1800000");
            let _ = settings_put("global", "job_scheduler_constants", "max_job_count_active=2,min_ready_non_active_jobs_count=5");
            let _ = settings_put("global", "app_standby_constants", "strong_usage_duration=30000");
            self.eff_bg_consts = true;
        } else if Path::new(&marker).exists() {
            Self::restore_global_setting_and_rm("activity_manager_constants");
            Self::restore_global_setting_and_rm("job_scheduler_constants");
            Self::restore_global_setting_and_rm("app_standby_constants");
            let _ = fs::remove_file(&marker);
            self.eff_bg_consts = false;
        } else {
            self.eff_bg_consts = false;
        }
    }

    pub fn apply_refresh_override(&mut self, target: &str) {
        if !matches!(target, "60" | "90" | "120" | "144") {
            return;
        }
        let active_marker = format!("{}/rr_override_active", MARKER_DIR);
        if !Path::new(&active_marker).exists() {
            Self::backup_sys_setting_once("tran_refresh_mode");
            Self::backup_sys_setting_once("tran_need_recovery_refresh_rate");
            Self::backup_sys_setting_once("peak_refresh_rate");
            Self::backup_sys_setting_once("min_refresh_rate");
            write_atomic(&active_marker, "1\n");
        }
        if settings_get("system", "tran_refresh_mode") != target {
            let _ = settings_put("system", "tran_refresh_mode", target);
        }
        self.apply_display_pref(target);
        self.eff_rr = target.to_string();
        self.rr_override_on = true;
    }

    pub fn restore_refresh_override(&mut self) {
        self.restore_display_pref();
        let active_marker = format!("{}/rr_override_active", MARKER_DIR);
        if !Path::new(&active_marker).exists() {
            self.eff_rr = "off".into();
            self.rr_override_on = false;
            return;
        }
        Self::restore_sys_setting_and_rm("peak_refresh_rate");
        Self::restore_sys_setting_and_rm("min_refresh_rate");
        Self::restore_sys_setting_and_rm("tran_need_recovery_refresh_rate");
        Self::restore_sys_setting_and_rm("tran_refresh_mode");
        let _ = fs::remove_file(&active_marker);
        self.eff_rr = "off".into();
        self.rr_override_on = false;
    }

    pub fn apply_xos_cpu_boost(&mut self, enable: bool) {
        let marker = format!("{}/cpuboost_active", MARKER_DIR);
        if enable {
            if !Path::new(&marker).exists() {
                Self::backup_sys_setting_once("tran_cpupower_mode");
                write_atomic(&marker, "1\n");
            }
            if settings_get("system", "tran_cpupower_mode") != "1" {
                let _ = settings_put("system", "tran_cpupower_mode", "1");
            }
            self.eff_cpu_boost = true;
        } else {
            if Path::new(&marker).exists() {
                Self::restore_sys_setting_and_rm("tran_cpupower_mode");
                let _ = fs::remove_file(&marker);
            }
            self.eff_cpu_boost = false;
        }
    }

    pub fn restore_xos_cpu_boost(&mut self) {
        self.apply_xos_cpu_boost(false);
    }

    pub fn apply_cached_props() {
        if let Ok(raw) = fs::read_to_string(STRINGSLOG) {
            for line in raw.lines() {
                let mut parts = line.split_whitespace();
                if let (Some(k), Some(v)) = (parts.next(), parts.next()) {
                    let _ = setprop(k, v);
                }
            }
        }
    }

    pub fn boot_hygiene(&mut self, cfg: &Config) {
        self.restore_refresh_override();
        self.restore_xos_cpu_boost();
        self.apply_dnd(false);
        self.apply_bg_constants(false);

        if cfg.keep_adpf_enabled {
            Self::set_debug_prop_tracked("debug.hwui.use_hint_manager", "true");
        }
        if cfg.enable_sf_adpf_hint {
            Self::set_debug_prop_tracked("debug.sf.enable_adpf_cpu_hint", "true");
        }
        Self::set_debug_prop_tracked("debug.hwui.use_buffer_age", "true");

        for (p, v) in [
            ("debug.atrace.tags.enableflags", "0"),
            ("debug.renderengine.skia_tracing_enabled", "false"),
            ("debug.renderengine.skia_use_perfetto_track_events", "false"),
            ("debug.renderengine.skia_atrace_enabled", "false"),
            ("debug.graphics.gpu.profiler.perfetto", "false"),
            ("debug.egl.trace", "0"),
            ("debug.egl.traceGpuCompletion", "false"),
            ("debug.vulkan.enable_callback", "false"),
        ] {
            let _ = setprop(p, v);
        }
        let _ = run_cmd_ok("atrace", &["--async_stop"]);
        let _ = run_cmd_ok("cmd", &["looper_stats", "disable"]);
        let _ = run_cmd_ok("logcat", &["-G", "64k"]);
        let _ = self.probe_gm_api();
    }

    pub fn apply_unified_state(&mut self, cfg: &Config, target_mode: &str, pkg: &str, low_bat: bool) {
        let ts = cfg.resolve_ts(pkg);
        if pkg.is_empty() || pkg == "none" {
            self.current_hwui = ts.hwui_for_mode(target_mode);
            self.eff_use_hint = cfg.keep_adpf_enabled;
            self.eff_sf_adpf = cfg.enable_sf_adpf_hint;
            self.eff_uncap = false;
            Self::set_debug_prop_tracked("debug.hwui.target_cpu_time_percent", &self.current_hwui.to_string());
            Self::set_debug_prop_tracked("debug.hwui.use_hint_manager", if self.eff_use_hint { "true" } else { "false" });
            Self::set_debug_prop_tracked("debug.sf.enable_adpf_cpu_hint", if self.eff_sf_adpf { "true" } else { "false" });
            Self::set_debug_prop_tracked("debug.graphics.game_default_frame_rate.disabled", "false");
            self.restore_refresh_override();
            self.restore_xos_cpu_boost();
            self.apply_dnd(false);
            self.apply_bg_constants(false);
            return;
        }

        let rule = GameRule::load_for(pkg);
        let (hwui, hint, sf, uncap, target_rr, want_boost) = if target_mode == "THERMAL_SAFE" {
            let u = (rule.uncap || cfg.global_uncap_60hz) && ts.keep_uncap;
            let rr = if rule.rr != "off" && !ts.override_rr {
                rule.rr.as_str()
            } else {
                ts.rr.as_str()
            };
            (ts.hwui, ts.hint, ts.sf_adpf, u, rr, false)
        } else {
            let u = rule.uncap || cfg.global_uncap_60hz;
            let b = if low_bat {
                false
            } else {
                match cfg.xos_cpu_boost.as_str() {
                    "GAME" => true,
                    "ESPORTS" => target_mode == "ESPORTS",
                    _ => false,
                }
            };
            (ts.hwui_for_mode(target_mode), cfg.keep_adpf_enabled, cfg.enable_sf_adpf_hint, u, rule.rr.as_str(), b)
        };

        self.current_hwui = hwui;
        self.eff_use_hint = hint;
        self.eff_sf_adpf = sf;
        self.eff_uncap = uncap;

        Self::set_debug_prop_tracked("debug.hwui.target_cpu_time_percent", &hwui.to_string());
        Self::set_debug_prop_tracked("debug.hwui.use_hint_manager", if hint { "true" } else { "false" });
        Self::set_debug_prop_tracked("debug.sf.enable_adpf_cpu_hint", if sf { "true" } else { "false" });
        Self::set_debug_prop_tracked("debug.graphics.game_default_frame_rate.disabled", if uncap { "true" } else { "false" });

        if target_rr != "off" {
            self.apply_refresh_override(target_rr);
        } else {
            self.restore_refresh_override();
        }
        self.apply_xos_cpu_boost(want_boost);
        self.apply_dnd(rule.dnd);
        self.apply_bg_constants(cfg.enable_bg_constants);

        if is_root() && cfg.enable_task_priority {
            for pid in run_cmd("pidof", &[pkg]).split_whitespace() {
                let _ = run_cmd_ok("settaskprofile", &[pid, "CPUSET_SP_TOP_APP"]);
                let _ = run_cmd_ok("settaskprofile", &[pid, "SCHED_SP_TOP_APP"]);
            }
        }
    }

    pub fn full_rollback(&mut self) {
        self.restore_refresh_override();
        self.restore_xos_cpu_boost();
        self.apply_dnd(false);
        self.apply_bg_constants(false);

        let restore_setting = |ns: &str, key: &str| {
            let marker = format!("{}/{}.{}", MARKER_DIR, ns, key);
            if Path::new(&marker).exists() {
                let orig = read_trimmed(&marker);
                if orig.is_empty() || orig == "null" {
                    let _ = settings_del(ns, key);
                } else {
                    let _ = settings_put(ns, key, &orig);
                }
            }
        };
        restore_setting("global", "enable_diskstats_logging");
        restore_setting("global", "activity_starts_logging_enabled");
        restore_setting("global", "foreground_service_starts_logging_enabled");

        if let Ok(entries) = fs::read_dir(MARKER_DIR) {
            for e in entries.flatten() {
                let name = e.file_name().to_string_lossy().to_string();
                if let Some(prop) = name.strip_prefix("prop.") {
                    let orig = read_trimmed(&e.path().to_string_lossy());
                    if orig == "__EMPTY__" || orig.is_empty() {
                        let _ = setprop(prop, "");
                    } else {
                        let _ = setprop(prop, &orig);
                    }
                }
            }
        }
        let _ = run_cmd_ok("cmd", &["looper_stats", "enable"]);
        let _ = run_cmd_ok("logcat", &["-G", "256k"]);
    }

    pub fn prep_emulator_memory(active_pkg: &str) {
        let meminfo = fs::read_to_string("/proc/meminfo").unwrap_or_default();
        let avail_kb = meminfo
            .lines()
            .find(|l| l.starts_with("MemAvailable:"))
            .and_then(|l| l.split_whitespace().nth(1))
            .and_then(|v| v.parse::<i64>().ok())
            .unwrap_or(9_999_999);
        if avail_kb >= 4_500_000 {
            return;
        }
        let ime_pkg = settings_get("secure", "default_input_method")
            .split('/')
            .next()
            .unwrap_or("")
            .to_string();

        let skip = [
            "axeron", "axmanager", "termux", "shizuku", "cyberprime", "com.agy",
            "whatsapp", "discord", "telegram", "spotify", "youtube", "music",
            "incall", "dialer", "recorder", "launcher", "clock", "alarm",
        ];
        let mut trimmed = 0;
        for p in user_packages() {
            if p == active_pkg || p == ime_pkg {
                continue;
            }
            if skip.iter().any(|kw| p.contains(kw)) {
                continue;
            }
            if list_has_pkg(GAMES_ACTIVE, &p) || list_has_pkg(GAMES_EXCLUDE, &p) {
                continue;
            }
            if pidof_exists(&p) {
                let _ = run_cmd_ok("am", &["send-trim-memory", &p, "RUNNING_LOW"]);
                trimmed += 1;
                if trimmed >= 10 {
                    break;
                }
            }
        }
    }

    pub fn write_snapshots(
        &mut self,
        cfg: &Config,
        t: &Telemetry,
        active_mode: &str,
        state: &str,
        game: &str,
        label: &str,
        cls: &str,
        last_trig: &str,
        pid: u32,
    ) {
        let gm = self.probe_gm_api();
        let ts = cfg.resolve_ts(game);
        let t_lbl = t.thermal_label();
        let h_tag = t.hal_tag();
        let trig_lbl = trigger_pretty(last_trig);
        let gcount = count_active_games();
        let xcount = count_xarena_games();
        let aot_st = {
            let s = read_trimmed(AOT_STATUS_FILE);
            if s.is_empty() { "IDLE".into() } else { s }
        };
        let now_str = fmt_hms();
        let root_i = if is_root() { 1 } else { 0 };
        let b = |v: bool| if v { "1" } else { "0" };

        let status_txt = format!(
            "version={}\nengine=rust\nis_root={}\ngm_api={}\ncontrol_mode={}\nprofile_mode={}\nactive_mode={}\nstate={}\nactive_game={}\nactive_game_label={}\nactive_class={}\nactive_cap=none\nactive_gm_mode=none\nhwui_pct={}\nadpf_hint={}\nsf_adpf={}\nuncap_60={}\nxos_cpu_boost={}\neff_cpu_boost={}\neff_dnd={}\neff_bg_consts={}\nfg_watch={}\nnotif_src={}\nhud_interval={}\napp_alive=0\nlive_sf_hz={}\nlive_fps={}\njank_pct={:.1}\nframe_p95_ms={:.1}\nrr_sys_mode={}\neff_rr={}\nrr_override={}\nts_mode={}\nts_sens={}\nts_rr={}\nts_hwui={}\nts_hint={}\nts_sf_adpf={}\nts_keep_uncap={}\nts_override_rr={}\nts_trim={}\neff_ts_src={}\neff_ts_sens={}\neff_ts_rr={}\neff_ts_hwui={}\nlast_trigger={}\nlast_trigger_label={}\nenable_idle_aot={}\nenable_sf_adpf={}\nkeep_adpf={}\nglobal_uncap={}\nenable_emu_mem={}\nenable_thermal_guard={}\nenable_live_fps={}\nenable_bg_constants={}\naot_status={}\ntemp_dc={}\nsoc_dc={}\ncpu_dc={}\ngpu_dc={}\nskin_dc={}\nboard_dc={}\nmali_throttle={}\nmali_throttle_max={}\nbat_level={}\npwr_mode={}\npwr_ma={}\npwr_mv={}\npwr_mw={}\npwr_w={}\nxos_bypass={}\nxos_rr_cap={}\nxos_game_mode={}\nxos_esports={}\nlow_power={}\ntran_cpupower={}\ncpu_l_mhz={}\ncpu_b_mhz={}\ncpu_p_mhz={}\nthermal_status={}\nthermal_sys={}\nthermal_chassis={}\nthermal_src={}\nthermal_tag={}\nthermal_label={}\ngames_active={}\ngames_xarena={}\nhud_mode={}\npid={}\nupdated_at={}\n",
            MODULE_VER, root_i, b(gm), cfg.control_mode, cfg.profile_mode, active_mode, state,
            if game.is_empty() { "none" } else { game },
            if label.is_empty() { "none" } else { label },
            if cls.is_empty() { "NONE" } else { cls },
            self.current_hwui, self.eff_use_hint, self.eff_sf_adpf, b(self.eff_uncap),
            cfg.xos_cpu_boost, b(self.eff_cpu_boost), b(self.eff_dnd), b(self.eff_bg_consts), b(self.fg_watch_on), cfg.notif_src, cfg.hud_interval,
            t.live_sf_hz, t.live_fps, t.jank_pct, t.frame_p95_ms,
            t.rr_sys_mode, self.eff_rr, b(self.rr_override_on),
            cfg.ts_mode, cfg.ts_sens, cfg.ts_rr, cfg.ts_hwui,
            b(cfg.ts_hint), b(cfg.ts_sf_adpf), b(cfg.ts_keep_uncap), b(cfg.ts_override_rr), b(cfg.ts_trim),
            ts.src, ts.sens, ts.rr, ts.hwui, last_trig, trig_lbl,
            b(cfg.enable_idle_aot), b(cfg.enable_sf_adpf_hint), b(cfg.keep_adpf_enabled),
            b(cfg.global_uncap_60hz), b(cfg.enable_emu_mem_prep), b(cfg.enable_thermal_guard),
            b(cfg.enable_live_fps), b(cfg.enable_bg_constants), aot_st,
            t.bat_temp_dc, t.soc_dc, t.cpu_dc, t.gpu_dc, t.skin_dc, t.board_dc,
            t.mali_throttle, t.mali_max, t.bat_level, t.pwr_mode, t.pwr_ma, t.pwr_mv, t.pwr_mw, t.pwr_w_str,
            b(t.xos_bypass), b(t.xos_rr_cap), b(t.xos_game_mode), b(t.xos_esports), b(t.sys_low_power), t.tran_cpupower,
            t.cpu_l_mhz, t.cpu_b_mhz, t.cpu_p_mhz,
            t.hal_tstat, t.hal_sys_tstat, t.hal_chassis_stat, t.hal_src, h_tag, t_lbl,
            gcount, xcount, cfg.hud_mode, pid, now_str
        );
        write_atomic(STATUS_FILE, &status_txt);
        chmod_world_readable(STATUS_FILE);

        let mut j = JsonObj::new();
        j.str("version", MODULE_VER);
        j.str("engine", "rust");
        j.bool("alive", pid_alive(pid));
        j.bool("is_root", root_i == 1);
        j.bool("gm_api", gm);
        j.str("control_mode", &cfg.control_mode);
        j.str("profile_mode", &cfg.profile_mode);
        j.str("active_mode", active_mode);
        j.str("state", state);
        j.str("active_game", if game.is_empty() { "none" } else { game });
        j.str("active_game_label", if label.is_empty() { "none" } else { label });
        j.str("active_class", if cls.is_empty() { "NONE" } else { cls });
        j.int("hwui_pct", self.current_hwui as i64);
        j.bool("adpf_hint", self.eff_use_hint);
        j.bool("sf_adpf", self.eff_sf_adpf);
        j.bool("uncap_60", self.eff_uncap);
        j.str("xos_cpu_boost", &cfg.xos_cpu_boost);
        j.bool("eff_cpu_boost", self.eff_cpu_boost);
        j.bool("eff_dnd", self.eff_dnd);
        j.bool("eff_bg_consts", self.eff_bg_consts);
        j.bool("fg_watch", self.fg_watch_on);
        j.bool("enable_bg_constants", cfg.enable_bg_constants);
        j.bool("low_power", t.sys_low_power);
        j.int("tran_cpupower", t.tran_cpupower as i64);
        j.str("notif_src", &cfg.notif_src);
        j.str("hud_mode", &cfg.hud_mode);
        j.int("hud_interval", cfg.hud_interval);
        j.bool("app_alive", false);
        j.int("live_sf_hz", t.live_sf_hz as i64);
        j.int("live_fps", t.live_fps as i64);
        j.num_f("jank_pct", t.jank_pct);
        j.num_f("frame_p95_ms", t.frame_p95_ms);
        j.str("rr_sys_mode", &t.rr_sys_mode);
        j.str("eff_rr", &self.eff_rr);
        j.bool("rr_override", self.rr_override_on);
        j.str("ts_mode", &cfg.ts_mode);
        j.str("ts_sens", &cfg.ts_sens);
        j.str("eff_ts_src", &ts.src);
        j.str("eff_ts_sens", &ts.sens);
        j.str("eff_ts_rr", &ts.rr);
        j.int("eff_ts_hwui", ts.hwui as i64);
        j.str("last_trigger", last_trig);
        j.str("last_trigger_label", trig_lbl);
        j.str("aot_status", &aot_st);
        j.int("temp_dc", t.bat_temp_dc as i64);
        j.int("soc_dc", t.soc_dc as i64);
        j.int("cpu_dc", t.cpu_dc as i64);
        j.int("gpu_dc", t.gpu_dc as i64);
        j.int("skin_dc", t.skin_dc as i64);
        j.int("board_dc", t.board_dc as i64);
        j.int("mali_throttle", t.mali_throttle as i64);
        j.int("mali_throttle_max", t.mali_max as i64);
        j.int("bat_level", t.bat_level as i64);
        j.str("pwr_mode", &t.pwr_mode);
        j.int("pwr_ma", t.pwr_ma);
        j.int("pwr_mv", t.pwr_mv);
        j.int("pwr_mw", t.pwr_mw);
        j.str("pwr_w", &t.pwr_w_str);
        j.bool("xos_bypass", t.xos_bypass);
        j.bool("xos_rr_cap", t.xos_rr_cap);
        j.bool("xos_game_mode", t.xos_game_mode);
        j.bool("xos_esports", t.xos_esports);
        j.int("cpu_l_mhz", t.cpu_l_mhz);
        j.int("cpu_b_mhz", t.cpu_b_mhz);
        j.int("cpu_p_mhz", t.cpu_p_mhz);
        j.int("thermal_status", t.hal_tstat as i64);
        j.int("thermal_chassis", t.hal_chassis_stat as i64);
        j.str("thermal_src", &t.hal_src);
        j.str("thermal_tag", &h_tag);
        j.str("thermal_label", t_lbl);
        j.uint("games_active", gcount as u64);
        j.uint("games_xarena", xcount as u64);
        j.uint("pid", pid as u64);
        j.str("updated_at", &now_str);

        let json_out = j.finish();
        write_atomic(STATE_JSON_FILE, &json_out);
        chmod_world_readable(STATE_JSON_FILE);
    }
}

pub fn pkg_needs_aot(pkg: &str) -> bool {
    let dump = run_cmd("dumpsys", &["package", pkg]).to_ascii_lowercase();
    dump.contains("status=verify")
        || dump.contains("status=quicken")
        || dump.contains("status=extract")
        || dump.contains("status=assume-verified")
}

pub fn get_aot_stamp(pkg: &str) -> i64 {
    for line in read_lines(AOT_STAMPS) {
        if let Some((k, v)) = line.split_once('=') {
            if k.trim() == pkg {
                return v.trim().parse().unwrap_or(0);
            }
        }
    }
    0
}

pub fn set_aot_stamp(pkg: &str, ts: i64) {
    ensure_dirs();
    let raw = fs::read_to_string(AOT_STAMPS).unwrap_or_default();
    let mut out = String::new();
    for line in raw.lines() {
        if line.split('=').next() != Some(pkg) {
            out.push_str(line.trim_end_matches('\r'));
            out.push('\n');
        }
    }
    out.push_str(&format!("{}={}\n", pkg, ts));
    write_atomic(AOT_STAMPS, &out);
    chmod_world_readable(AOT_STAMPS);
}

pub fn write_aot_status(msg: &str) {
    write_atomic(AOT_STATUS_FILE, &format!("{}\n", msg));
    chmod_world_readable(AOT_STATUS_FILE);
}

pub fn aot_idle_step(cfg: &Config, last_scan: &mut i64) {
    if !cfg.enable_idle_aot {
        return;
    }
    let games = read_lines(GAMES_ACTIVE);
    if games.is_empty() {
        return;
    }
    let now = now_epoch();
    if *last_scan > 0 && (now - *last_scan) < 300 {
        return;
    }
    *last_scan = now;

    let mut t = Telemetry::new();
    t.read_battery();
    t.read_thermal_hal();

    if t.pwr_mode == "BAT" && t.bat_level < 30 {
        write_aot_status(&format!("SKIP:LOW_BAT({}%)", t.bat_level));
        return;
    }
    if t.bat_temp_dc >= 385 || (t.soc_dc > 0 && t.soc_dc >= 600) || t.hal_tstat > 0 {
        write_aot_status("SKIP:WARM");
        return;
    }

    for pkg in games {
        if is_screen_awake() {
            return;
        }
        let r = GameRule::load_for(&pkg);
        if !r.aot {
            continue;
        }
        if (now - get_aot_stamp(&pkg)) < 86400 {
            continue;
        }
        if pkg_needs_aot(&pkg) {
            if is_screen_awake() {
                return;
            }
            set_aot_stamp(&pkg, now);
            write_aot_status(&format!("COMPILING:{}", pkg));
            if let Ok(mut child) = Command::new("cmd")
                .args(["package", "compile", "-m", "speed-profile", &pkg])
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .spawn()
            {
                loop {
                    match child.try_wait() {
                        Ok(Some(_)) => break,
                        Ok(None) => {
                            if is_screen_awake() {
                                let _ = child.kill();
                                let _ = child.wait();
                                write_aot_status(&format!("ABORTED_WAKE:{}", pkg));
                                return;
                            }
                            thread::sleep(Duration::from_secs(2));
                        }
                        Err(_) => break,
                    }
                }
                write_aot_status(&format!("OK:{}", pkg));
                return;
            }
        }
    }
    write_aot_status("CLEAN:ALL_PROFILE");
}

pub fn art_boost_now() -> (usize, usize) {
    let mut compiled = 0usize;
    let mut skipped = 0usize;
    let now = now_epoch();
    for pkg in read_lines(GAMES_ACTIVE) {
        let r = GameRule::load_for(&pkg);
        if !r.aot {
            skipped += 1;
            continue;
        }
        if pkg_needs_aot(&pkg) {
            if run_cmd_ok("cmd", &["package", "compile", "-m", "speed-profile", &pkg]) {
                compiled += 1;
                set_aot_stamp(&pkg, now);
            }
        } else {
            skipped += 1;
        }
    }
    write_aot_status(&format!("MANUAL:COMPILED={},CLEAN={}", compiled, skipped));
    (compiled, skipped)
}
