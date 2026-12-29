//! GT 30 PRO CYBER PRIME v2.3.0 — Native Rust Daemon & CLI (`cyber_prime_d`).
//! Usage:
//!   cyber_prime_d daemon
//!   cyber_prime_d ctl <command> [args...]

mod config;
mod fg_watch;
mod games;
mod hud;
mod json;
mod state;
mod telemetry;
mod thermal;
mod util;

use config::{save_label, Config, GameRule, GameTsRule};
use fg_watch::{kill_stale_fg_watch, FgWatcher};
use games::{
    count_active_games, count_xarena_games, discover_games_all, effective_class, is_active_game,
    resolve_label, user_packages,
};
use hud::{cancel_live_hud, ensure_notif_icons, post_live_game_hud};
use state::{aot_idle_step, art_boost_now, write_aot_status, SystemState};
use telemetry::{is_screen_awake, Telemetry};
use thermal::{trigger_pretty, ThermalEngine};
use util::*;

use std::env;
use std::fs;
use std::path::Path;
use std::process::{Command, Stdio};
use std::thread;
use std::time::Duration;

struct SessionStats {
    start_ts: i64,
    last_loop_ts: i64,
    start_bat_dc: i32,
    max_bat_dc: i32,
    max_soc_dc: i32,
    max_gpu_dc: i32,
    max_skin_dc: i32,
    max_mali: i32,
    max_hal_stat: i32,
    max_hal_src: String,
    guard_hits: i32,
    triggers: Vec<String>,
    last_trig: String,
    time_esports_s: i64,
    time_sust_s: i64,
    time_tsafe_s: i64,
    fps_samples: Vec<i32>,
    hz_start: i32,
    hz_min: i32,
    pwr_sum_mw: i64,
    pwr_cnt: i64,
    xos_rrcap: bool,
    used_boost: bool,
    p95_samples: Vec<f64>,
    jank_samples: Vec<f64>,
}

impl SessionStats {
    fn new(t: &Telemetry) -> Self {
        let now = now_epoch();
        Self {
            start_ts: now,
            last_loop_ts: now,
            start_bat_dc: t.bat_temp_dc,
            max_bat_dc: t.bat_temp_dc,
            max_soc_dc: t.soc_dc,
            max_gpu_dc: t.gpu_dc,
            max_skin_dc: t.skin_dc,
            max_mali: t.mali_throttle,
            max_hal_stat: t.hal_tstat,
            max_hal_src: t.hal_src.clone(),
            guard_hits: 0,
            triggers: Vec::new(),
            last_trig: "NONE".into(),
            time_esports_s: 0,
            time_sust_s: 0,
            time_tsafe_s: 0,
            fps_samples: Vec::new(),
            hz_start: 0,
            hz_min: 0,
            pwr_sum_mw: 0,
            pwr_cnt: 0,
            xos_rrcap: false,
            used_boost: false,
            p95_samples: Vec::new(),
            jank_samples: Vec::new(),
        }
    }

    fn record_peaks(&mut self, t: &Telemetry) {
        if t.bat_temp_dc > self.max_bat_dc { self.max_bat_dc = t.bat_temp_dc; }
        if t.soc_dc > self.max_soc_dc { self.max_soc_dc = t.soc_dc; }
        if t.gpu_dc > self.max_gpu_dc { self.max_gpu_dc = t.gpu_dc; }
        if t.skin_dc > self.max_skin_dc { self.max_skin_dc = t.skin_dc; }
        if t.mali_throttle > self.max_mali { self.max_mali = t.mali_throttle; }
        if t.hal_tstat > self.max_hal_stat {
            self.max_hal_stat = t.hal_tstat;
            self.max_hal_src = t.hal_src.clone();
        } else if t.hal_tstat == self.max_hal_stat && t.hal_tstat > 0 && t.hal_src == "SKIN" {
            self.max_hal_src = "SKIN".into();
        }
        if t.xos_rr_cap { self.xos_rrcap = true; }
        if t.jank_pct > 0.0 || t.live_fps >= 5 {
            self.jank_samples.push(t.jank_pct);
        }
        if t.frame_p95_ms > 0.0 {
            self.p95_samples.push(t.frame_p95_ms);
        }
    }

    fn record_power(&mut self, t: &Telemetry) {
        if t.pwr_w_str != "--" {
            self.pwr_sum_mw += t.pwr_mw;
            self.pwr_cnt += 1;
        }
    }

    fn record_hz(&mut self, st: &SystemState, t: &Telemetry) {
        let cur_hz = if st.eff_rr != "off" {
            st.eff_rr.parse::<i32>().unwrap_or(0)
        } else {
            t.live_sf_hz
        };
        if cur_hz > 0 {
            if self.hz_start == 0 {
                self.hz_start = cur_hz;
            }
            if self.hz_min == 0 || cur_hz < self.hz_min {
                self.hz_min = cur_hz;
            }
        }
    }

    fn record_fps(&mut self, fps: i32) {
        if fps >= 5 {
            self.fps_samples.push(fps);
        }
    }

    fn add_trigger(&mut self, code: &str) {
        if code.is_empty() || code == "NONE" || code == "COOLING" {
            return;
        }
        self.last_trig = code.to_string();
        let pretty = trigger_pretty(code);
        if pretty != "NONE" && self.triggers.len() < 6 && !self.triggers.iter().any(|x| x == pretty) {
            self.triggers.push(pretty.to_string());
        }
    }

    fn log_summary(&self, cfg: &Config, pkg: &str, label: &str, cls: &str, t: &Telemetry) {
        let now = now_epoch();
        let dur_s = (now - self.start_ts).max(0);
        let dur_m = (dur_s + 30) / 60;
        let ts = cfg.resolve_ts(pkg);

        let hz_str = if self.hz_start > 0 {
            if self.hz_min > 0 && self.hz_min != self.hz_start {
                format!("{}->{}", self.hz_start, self.hz_min)
            } else {
                self.hz_start.to_string()
            }
        } else {
            "--".into()
        };

        let mut menu_mix = false;
        let fps_str = if !self.fps_samples.is_empty() {
            let active_floor = if cls == "COMP" { 40 } else { 15 };
            let active_s: Vec<i32> = self.fps_samples.iter().copied().filter(|&v| v >= active_floor).collect();
            let use_active = active_s.len() >= 5 && active_s.len() * 2 >= self.fps_samples.len();
            if use_active && active_s.len() < self.fps_samples.len() {
                let low_cnt = self.fps_samples.len() - active_s.len();
                if low_cnt * 4 >= self.fps_samples.len() {
                    menu_mix = true;
                }
            }
            let base = if use_active { &active_s } else { &self.fps_samples };
            let sum: i64 = base.iter().map(|&v| v as i64).sum();
            let avg = (sum + (base.len() as i64) / 2) / (base.len() as i64);
            let min = *base.iter().min().unwrap_or(&0);
            let mut sorted = base.clone();
            if sorted.len() >= 5 {
                sorted.sort_unstable();
                let idx = ((sorted.len() as f64) * 0.05) as usize;
                let p5 = sorted[idx.min(sorted.len() - 1)];
                format!("{}/p5:{}/min:{}", avg, p5, min)
            } else {
                format!("{}/{}", avg, min)
            }
        } else {
            "--".into()
        };

        let pwr_log = if self.pwr_cnt > 0 {
            let avg_w = (self.pwr_sum_mw as f64 / self.pwr_cnt as f64) / 1000.0;
            let s = if avg_w > 0.05 {
                format!("+{:.1}W", avg_w)
            } else if avg_w < -0.05 {
                format!("{:.1}W", avg_w)
            } else {
                "0.0W".into()
            };
            format!("{}({})", t.pwr_mode, s)
        } else {
            t.pwr_mode.clone()
        };

        let trig_str = if !self.triggers.is_empty() {
            self.triggers.join(">")
        } else {
            trigger_pretty(&self.last_trig).to_string()
        };

        let hal_sh = match self.max_hal_stat {
            0 => "NONE",
            1 => "LGT",
            2 => "MOD",
            3 => "SEV",
            _ => "CRIT",
        };
        let hal_tag = if self.max_hal_stat > 0 && self.max_hal_src != "NONE" {
            format!("{}({})", hal_sh, self.max_hal_src)
        } else {
            hal_sh.into()
        };

        let mut extras = String::new();
        if self.xos_rrcap { extras.push_str(" | xos_cap=1"); }
        if self.used_boost { extras.push_str(" | boost=1"); }
        if !self.p95_samples.is_empty() {
            let mut p95s = self.p95_samples.clone();
            p95s.sort_by(|a, b| a.partial_cmp(b).unwrap_or(std::cmp::Ordering::Equal));
            let med_p95 = p95s[p95s.len() / 2];
            extras.push_str(&format!(" | p95={:.1}ms", med_p95));
        }
        if !self.jank_samples.is_empty() {
            let avg_jank = self.jank_samples.iter().sum::<f64>() / (self.jank_samples.len() as f64);
            extras.push_str(&format!(" | jank={:.1}%", avg_jank));
        }
        if menu_mix { extras.push_str(" | menu_filtered=1"); }

        let line = format!(
            "{} | {} [{}] | {}m | E:{} S:{} TS:{} | bat={}->{} soc={} gpu={} skin={} hal={} mali={} | ts={}({}) | trig={} | hz={} | fps={} | guard={} | pwr={}{}",
            fmt_stamp(), label, cls, dur_m,
            fmt_dur_compact(self.time_esports_s),
            fmt_dur_compact(self.time_sust_s),
            fmt_dur_compact(self.time_tsafe_s),
            fmt_dc(self.start_bat_dc), fmt_dc(self.max_bat_dc),
            fmt_dc(self.max_soc_dc), fmt_dc(self.max_gpu_dc), fmt_dc(self.max_skin_dc),
            hal_tag, self.max_mali,
            ts.src, ts.sens, trig_str, hz_str, fps_str,
            self.guard_hits, pwr_log, extras
        );
        append_line(SESSION_LOG, &line);

        if let Ok(raw) = fs::read_to_string(SESSION_LOG) {
            let lines: Vec<&str> = raw.lines().collect();
            if lines.len() > 30 {
                let tail = lines[lines.len() - 30..].join("\n") + "\n";
                write_atomic(SESSION_LOG, &tail);
            }
        }
    }
}

fn run_daemon() {
    ensure_dirs();
    let my_pid = std::process::id();

    // Single-instance guard
    if let Ok(old) = read_trimmed(PID_FILE).parse::<u32>() {
        if old != my_pid && pid_alive(old) {
            let _ = run_cmd_ok("kill", &[&old.to_string()]);
            thread::sleep(Duration::from_millis(800));
        }
    }
    write_atomic(PID_FILE, &format!("{}\n", my_pid));
    chmod_world_readable(PID_FILE);

    // Wait for boot completion
    while getprop("sys.boot_completed") != "1" {
        thread::sleep(Duration::from_secs(2));
    }
    thread::sleep(Duration::from_secs(3));

    let mut cfg = Config::load();
    let mut st = SystemState::new();
    let mut eng = ThermalEngine::new();
    let mut tel = Telemetry::new();

    SystemState::apply_cached_props();
    ensure_notif_icons();
    st.boot_hygiene(&cfg);
    let _ = discover_games_all();
    write_aot_status("READY");
    let fg_watcher = FgWatcher::start();
    thread::sleep(Duration::from_millis(600));
    st.fg_watch_on = fg_watcher.is_alive();

    let idle_mode = if cfg.control_mode == "AUTO" { "BALANCED" } else { cfg.profile_mode.as_str() };
    tel.read_thermal_hal();
    tel.read_battery();
    tel.read_live_rr();
    tel.read_cpu_clocks();
    let low_bat = (tel.pwr_mode == "BAT" && tel.bat_level <= 15) || tel.sys_low_power;
    st.apply_unified_state(&cfg, idle_mode, "", low_bat);
    st.write_snapshots(&cfg, &tel, idle_mode, "idle", "none", "none", "NONE", "NONE", my_pid);
    toast(
        &format!("v{} Rust Ready ({} | T-SAFE:{} | HUD:{}s)", MODULE_VER, cfg.control_mode, cfg.ts_sens, cfg.hud_interval),
        cfg.enable_notifications,
    );

    let mut idle_accum = 0i64;
    let mut screen_off_secs = 0i64;
    let mut last_aot_scan = 0i64;

    loop {
        let reload_req = Path::new(RELOAD_FLAG).exists();
        if reload_req {
            let _ = fs::remove_file(RELOAD_FLAG);
            cfg = Config::load();
            let im = if cfg.control_mode == "AUTO" { "BALANCED" } else { cfg.profile_mode.as_str() };
            tel.read_thermal_hal();
            tel.read_battery();
            tel.read_live_rr();
            tel.read_cpu_clocks();
            let lb = (tel.pwr_mode == "BAT" && tel.bat_level <= 15) || tel.sys_low_power;
            st.apply_unified_state(&cfg, im, "", lb);
            st.write_snapshots(&cfg, &tel, im, "idle", "none", "none", "NONE", "NONE", my_pid);
        }
        if Path::new(RESCAN_FLAG).exists() {
            let _ = fs::remove_file(RESCAN_FLAG);
            tel.read_thermal_hal();
            tel.read_battery();
            tel.read_live_rr();
            tel.read_cpu_clocks();
            let im = if cfg.control_mode == "AUTO" { "BALANCED" } else { cfg.profile_mode.as_str() };
            st.write_snapshots(&cfg, &tel, im, "idle", "none", "none", "NONE", "NONE", my_pid);
        }

        if idle_accum >= cfg.idle_check_interval || fg_watcher.is_alive() {
            let check_aot = idle_accum >= cfg.idle_check_interval;
            if check_aot {
                idle_accum = 0;
            }
            st.fg_watch_on = fg_watcher.is_alive();
            if is_screen_awake() {
                screen_off_secs = 0;
                let fg = fg_watcher.current_fg();
                if is_active_game(&fg) {
                    watch_game_session(&fg, &mut cfg, &mut st, &mut eng, &mut tel, &fg_watcher, my_pid);
                    let im = if cfg.control_mode == "AUTO" { "BALANCED" } else { cfg.profile_mode.as_str() };
                    tel.live_fps = 0;
                    tel.jank_pct = 0.0;
                    tel.frame_p95_ms = 0.0;
                    // Restore unified state FIRST so post-exit telemetry reflects tran_cpupower=0 cleanly
                    st.apply_unified_state(&cfg, im, "", true);
                    tel.read_thermal_hal();
                    tel.read_battery();
                    tel.read_live_rr();
                    tel.read_cpu_clocks();
                    let lb = (tel.pwr_mode == "BAT" && tel.bat_level <= 15) || tel.sys_low_power;
                    st.apply_unified_state(&cfg, im, "", lb);
                    st.fg_watch_on = fg_watcher.is_alive();
                    st.write_snapshots(&cfg, &tel, im, "idle", "none", "none", "NONE", "NONE", my_pid);
                    continue;
                }
            } else if check_aot {
                screen_off_secs += cfg.idle_check_interval;
                if screen_off_secs >= 120 {
                    aot_idle_step(&cfg, &mut last_aot_scan);
                }
            }
        }

        thread::sleep(Duration::from_secs(2));
        idle_accum += 2;
    }
}

fn watch_game_session(
    game: &str,
    cfg: &mut Config,
    st: &mut SystemState,
    eng: &mut ThermalEngine,
    tel: &mut Telemetry,
    fg_watcher: &FgWatcher,
    my_pid: u32,
) {
    let mut label = resolve_label(game);
    let mut cls = effective_class(game);
    eng.reset();

    tel.read_thermal_hal();
    tel.read_battery();
    tel.read_live_rr();
    tel.read_cpu_clocks();
    tel.live_fps = 0;
    tel.jank_pct = 0.0;
    tel.frame_p95_ms = 0.0;

    let mut stats = SessionStats::new(tel);

    if cls == "EMU" && cfg.enable_emu_mem_prep {
        let g = game.to_string();
        thread::spawn(move || SystemState::prep_emulator_memory(&g));
    }

    let mut active_mode = "BALANCED".to_string();
    let ts_init = cfg.resolve_ts(game);
    let target = eng.compute_target(cfg, &ts_init, tel, &cls, &active_mode, false);
    stats.record_peaks(tel);
    stats.record_power(tel);
    if target == "THERMAL_SAFE" {
        stats.guard_hits = 1;
        stats.add_trigger(&eng.last_trigger);
        if ts_init.trim && cls != "EMU" {
            let g = game.to_string();
            thread::spawn(move || SystemState::prep_emulator_memory(&g));
        }
    }
    active_mode = target;
    let low_bat_init = (tel.pwr_mode == "BAT" && tel.bat_level <= 15) || tel.sys_low_power;
    st.apply_unified_state(cfg, &active_mode, game, low_bat_init);
    if st.eff_cpu_boost { stats.used_boost = true; }
    stats.record_hz(st, tel);

    let mut ac_warned = false;
    let mut low_bat_warned = false;
    if low_bat_init && cfg.xos_cpu_boost != "OFF" && active_mode != "THERMAL_SAFE" {
        low_bat_warned = true;
        toast("Batería <=15%: XOS CPU Boost pausado por seguridad", cfg.enable_notifications);
    }
    if tel.pwr_mode == "AC" && !tel.xos_bypass && tel.bat_temp_dc >= 390 {
        ac_warned = true;
        toast("Carga AC caliente (>=39C): considera activar Bypass Charging", cfg.enable_notifications);
    }

    st.write_snapshots(cfg, tel, &active_mode, "game", game, &label, &cls, &eng.last_trigger, my_pid);
    post_live_game_hud("event", cfg, st, tel, &active_mode, game, &label, &cls, &eng.last_trigger, 0);

    let mut fg_tick = 0i64;
    let mut thermal_tick = 0i64;
    let mut notif_tick = 0i64;
    let mut gfx_tick = 0i64;

    loop {
        let reload_req = Path::new(RELOAD_FLAG).exists();
        if reload_req {
            let _ = fs::remove_file(RELOAD_FLAG);
            *cfg = Config::load();
            label = resolve_label(game);
            cls = effective_class(game);
            let ts = cfg.resolve_ts(game);
            let tgt = eng.compute_target(cfg, &ts, tel, &cls, &active_mode, true);
            if tgt == "THERMAL_SAFE" {
                if active_mode != "THERMAL_SAFE" {
                    stats.guard_hits += 1;
                    if ts.trim {
                        let g = game.to_string();
                        thread::spawn(move || SystemState::prep_emulator_memory(&g));
                    }
                }
                stats.add_trigger(&eng.last_trigger);
            }
            active_mode = tgt;
            let lb = (tel.pwr_mode == "BAT" && tel.bat_level <= 15) || tel.sys_low_power;
            st.apply_unified_state(cfg, &active_mode, game, lb);
            if st.eff_cpu_boost { stats.used_boost = true; }
            stats.record_hz(st, tel);
            st.write_snapshots(cfg, tel, &active_mode, "game", game, &label, &cls, &eng.last_trigger, my_pid);
            let el_m = (now_epoch() - stats.start_ts).max(0) / 60;
            if cfg.hud_mode == "OFF" {
                cancel_live_hud();
            } else {
                post_live_game_hud("event", cfg, st, tel, &active_mode, game, &label, &cls, &eng.last_trigger, el_m);
            }
            notif_tick = 0;
        }
        if Path::new(RESCAN_FLAG).exists() {
            let _ = fs::remove_file(RESCAN_FLAG);
            st.write_snapshots(cfg, tel, &active_mode, "game", game, &label, &cls, &eng.last_trigger, my_pid);
        }

        if !pidof_exists(game) {
            break;
        }

        let now = now_epoch();
        let mut dt = now - stats.last_loop_ts;
        if dt <= 0 || dt > 60 {
            dt = cfg.game_check_interval;
        }
        stats.last_loop_ts = now;

        match active_mode.as_str() {
            "ESPORTS" => stats.time_esports_s += dt,
            "SUSTAINED" => stats.time_sust_s += dt,
            "THERMAL_SAFE" => stats.time_tsafe_s += dt,
            _ => {}
        }

        fg_tick += dt;
        thermal_tick += dt;
        notif_tick += dt;
        gfx_tick += dt;

        if fg_watcher.is_alive() {
            let cur_fg = fg_watcher.current_fg();
            if !cur_fg.is_empty() && cur_fg != game {
                break;
            }
        } else if fg_tick >= cfg.fg_verify_interval {
            fg_tick = 0;
            let cur_fg = fg_watcher.current_fg();
            if !cur_fg.is_empty() && cur_fg != game {
                break;
            }
        }

        if thermal_tick >= 12 {
            thermal_tick = 0;
            tel.read_thermal_hal();
            tel.read_battery();
            tel.read_live_rr();
            tel.read_cpu_clocks();
            tel.read_live_fps(game, cfg.enable_live_fps);
            if gfx_tick >= 24 {
                gfx_tick = 0;
                tel.read_gfxinfo_summary(game);
            }
            let ts = cfg.resolve_ts(game);
            let tgt = eng.compute_target(cfg, &ts, tel, &cls, &active_mode, false);
            stats.record_peaks(tel);
            stats.record_power(tel);
            stats.record_fps(tel.live_fps);
            stats.record_hz(st, tel);
            let lb = (tel.pwr_mode == "BAT" && tel.bat_level <= 15) || tel.sys_low_power;
            if lb && st.eff_cpu_boost {
                st.apply_xos_cpu_boost(false);
                if !low_bat_warned {
                    low_bat_warned = true;
                    toast(
                        if tel.sys_low_power {
                            "Ahorro de batería activo: XOS CPU Boost pausado"
                        } else {
                            "Batería <=15%: XOS CPU Boost pausado por seguridad"
                        },
                        cfg.enable_notifications,
                    );
                }
            }
            if !ac_warned && tel.pwr_mode == "AC" && !tel.xos_bypass && tel.bat_temp_dc >= 390 {
                ac_warned = true;
                toast("Carga AC caliente (>=39C): considera activar Bypass Charging", cfg.enable_notifications);
            }

            if tgt != active_mode {
                if tgt == "THERMAL_SAFE" {
                    stats.guard_hits += 1;
                    stats.add_trigger(&eng.last_trigger);
                    if ts.trim {
                        let g = game.to_string();
                        thread::spawn(move || SystemState::prep_emulator_memory(&g));
                    }
                }
                active_mode = tgt;
                st.apply_unified_state(cfg, &active_mode, game, lb);
                if st.eff_cpu_boost { stats.used_boost = true; }
                stats.record_hz(st, tel);
                st.write_snapshots(cfg, tel, &active_mode, "game", game, &label, &cls, &eng.last_trigger, my_pid);
                let el_m = (now - stats.start_ts).max(0) / 60;
                post_live_game_hud("event", cfg, st, tel, &active_mode, game, &label, &cls, &eng.last_trigger, el_m);
                notif_tick = 0;
            } else {
                if active_mode == "THERMAL_SAFE" {
                    stats.add_trigger(&eng.last_trigger);
                }
                st.write_snapshots(cfg, tel, &active_mode, "game", game, &label, &cls, &eng.last_trigger, my_pid);
            }
        }

        if notif_tick >= cfg.hud_interval {
            notif_tick = 0;
            let el_m = (now - stats.start_ts).max(0) / 60;
            post_live_game_hud("tick", cfg, st, tel, &active_mode, game, &label, &cls, &eng.last_trigger, el_m);
        }

        thread::sleep(Duration::from_secs(cfg.game_check_interval as u64));
    }

    stats.log_summary(cfg, game, &label, &cls, tel);
    cancel_live_hud();
    eng.reset();
    if cfg.notify_on_exit {
        let fps_msg = if !stats.fps_samples.is_empty() {
            let sum: i64 = stats.fps_samples.iter().map(|&v| v as i64).sum();
            let avg = (sum + (stats.fps_samples.len() as i64) / 2) / (stats.fps_samples.len() as i64);
            format!(" | FPS:{}avg", avg)
        } else {
            String::new()
        };
        toast(
            &format!("Idle | Max Bat:{} SoC:{}{}", fmt_dc(stats.max_bat_dc), fmt_dc(stats.max_soc_dc), fps_msg),
            cfg.enable_notifications,
        );
    }
}

fn read_status_kv(key: &str) -> String {
    if let Ok(raw) = fs::read_to_string(STATUS_FILE) {
        for line in raw.lines() {
            if let Some((k, v)) = line.split_once('=') {
                if k.trim() == key {
                    return v.trim().to_string();
                }
            }
        }
    }
    String::new()
}

fn spawn_daemon_bg() -> bool {
    let exe = env::current_exe().ok();
    if let Some(p) = exe {
        if Command::new(p)
            .arg("daemon")
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()
            .is_ok()
        {
            return true;
        }
    }
    false
}

fn run_ctl(args: &[String]) {
    ensure_dirs();
    let cmd = args.first().map(|s| s.as_str()).unwrap_or("");
    let arg = |i: usize, def: &'static str| -> &str {
        args.get(i).map(|s| s.as_str()).unwrap_or(def)
    };

    match cmd {
        "set" => {
            let ctrl = match arg(1, "AUTO") { "MANUAL" => "MANUAL", _ => "AUTO" };
            let prof = match arg(2, "BALANCED") {
                "ESPORTS" => "ESPORTS",
                "THERMAL_SAFE" => "THERMAL_SAFE",
                _ => "BALANCED",
            };
            Config::set_key("CONTROL_MODE", ctrl);
            Config::set_key("PROFILE_MODE", prof);
            let cfg = Config::load();
            let mut st = SystemState::new();
            let mut tel = Telemetry::new();
            tel.read_thermal_hal();
            tel.read_battery();
            tel.read_live_rr();
            tel.read_cpu_clocks();
            let cur_state = read_status_kv("state");
            let cur_game = read_status_kv("active_game");
            let cur_cls = read_status_kv("active_class");
            let cur_lbl = read_status_kv("active_game_label");
            let cur_act = read_status_kv("active_mode");
            let pid = read_trimmed(PID_FILE).parse::<u32>().unwrap_or(0);

            let lb = (tel.pwr_mode == "BAT" && tel.bat_level <= 15) || tel.sys_low_power;
            let (act, trig) = if cur_state == "game" && !cur_game.is_empty() && cur_game != "none" {
                let mut eng = ThermalEngine::new();
                let ts = cfg.resolve_ts(&cur_game);
                let tgt = eng.compute_target(&cfg, &ts, &tel, &cur_cls, &cur_act, true);
                st.apply_unified_state(&cfg, &tgt, &cur_game, lb);
                (tgt, eng.last_trigger)
            } else {
                let a = if ctrl == "MANUAL" { prof } else { "BALANCED" };
                let tr = if a == "THERMAL_SAFE" { "MANUAL" } else { "NONE" };
                st.apply_unified_state(&cfg, a, "", lb);
                (a.to_string(), tr.to_string())
            };
            st.write_snapshots(&cfg, &tel, &act, if cur_state.is_empty() { "idle" } else { &cur_state }, &cur_game, &cur_lbl, &cur_cls, &trig, pid);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:CTRL={} PROF={} ACT={} UI_CPU={}% RR={} BOOST={}", ctrl, prof, act, st.current_hwui, st.eff_rr, if st.eff_cpu_boost { "ON" } else { "OFF" });
        }

        "set_ts" => {
            let mode = match arg(1, "AUTO") { "CUSTOM" => "CUSTOM", _ => "AUTO" };
            let sens = match arg(9, "") {
                "CONSERVADOR" => "CONSERVADOR",
                "GAMING" => "GAMING",
                "ESTANDAR" => "ESTANDAR",
                _ => {
                    let old = Config::load().ts_sens;
                    if old == "CONSERVADOR" { "CONSERVADOR" } else if old == "GAMING" { "GAMING" } else { "ESTANDAR" }
                }
            };
            let (rr, hwui, hint, sf, uncap, ovrr, trim) = if mode == "AUTO" {
                ("90", 52, "1", "1", "0", "0", "0")
            } else {
                let rr = match arg(2, "90") { "off" => "off", "60" => "60", "120" => "120", _ => "90" };
                let hwui = arg(3, "52").parse::<i32>().unwrap_or(52).clamp(45, 65);
                let b = |i: usize, d: &'static str| if arg(i, d) == "1" { "1" } else { "0" };
                (rr, hwui, b(4, "1"), b(5, "1"), b(6, "0"), b(7, "0"), b(8, "0"))
            };
            Config::set_key("TS_MODE", mode);
            Config::set_key("TS_SENS", sens);
            Config::set_key("TS_RR", rr);
            Config::set_key("TS_HWUI", &hwui.to_string());
            Config::set_key("TS_HINT", hint);
            Config::set_key("TS_SF_ADPF", sf);
            Config::set_key("TS_KEEP_UNCAP", uncap);
            Config::set_key("TS_OVERRIDE_RR", ovrr);
            Config::set_key("TS_TRIM", trim);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:TS_MODE={} SENS={} RR={} HWUI={}% HINT={} SF_ADPF={} UNCAP={} OVRR={} TRIM={}", mode, sens, rr, hwui, hint, sf, uncap, ovrr, trim);
        }

        "set_game_ts" => {
            let pkg = arg(1, "");
            if !is_valid_pkg(pkg) {
                println!("ERR:INVALID_PKG");
                std::process::exit(1);
            }
            let r = GameTsRule {
                sens: match arg(2, "ESTANDAR") { "CONSERVADOR" => "CONSERVADOR", "GAMING" => "GAMING", _ => "ESTANDAR" }.into(),
                rr: match arg(3, "90") { "off" => "off", "60" => "60", "120" => "120", _ => "90" }.into(),
                hwui: arg(4, "52").parse::<i32>().unwrap_or(52).clamp(45, 65),
                hint: arg(5, "1") != "0",
                sf_adpf: arg(6, "1") != "0",
                keep_uncap: arg(7, "0") == "1",
                override_rr: arg(8, "0") == "1",
                trim: arg(9, "0") == "1",
            };
            GameTsRule::save(pkg, &r);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:GAME_TS={}|sens={}|rr={}|hwui={}%|ovrr={}|trim={}", pkg, r.sens, r.rr, r.hwui, if r.override_rr { 1 } else { 0 }, if r.trim { 1 } else { 0 });
        }

        "del_game_ts" => {
            let pkg = arg(1, "");
            if !is_valid_pkg(pkg) {
                println!("ERR:INVALID_PKG");
                std::process::exit(1);
            }
            GameTsRule::delete(pkg);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:GAME_TS_DELETED={}(GLOBAL)", pkg);
        }

        "set_sens" => {
            let sens = arg(1, "");
            if !matches!(sens, "CONSERVADOR" | "ESTANDAR" | "GAMING") {
                println!("ERR:INVALID_SENS");
                std::process::exit(1);
            }
            Config::set_key("TS_SENS", sens);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:TS_SENS={}", sens);
        }

        "set_cpuboost" => {
            let mode = arg(1, "OFF");
            if !matches!(mode, "OFF" | "ESPORTS" | "GAME") {
                println!("ERR:INVALID_CPUBOOST");
                std::process::exit(1);
            }
            Config::set_key("XOS_CPU_BOOST", mode);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:XOS_CPU_BOOST={}", mode);
        }

        "notif_src" => {
            let src = if arg(1, "SHELL") == "OFF" { "OFF" } else { "SHELL" };
            Config::set_key("NOTIF_SRC", src);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:NOTIF_SRC={}", src);
        }

        "hud_interval" => {
            let iv = match arg(1, "60") {
                "15" => "15",
                "30" => "30",
                "60" => "60",
                _ => {
                    println!("ERR:INVALID_HUD_INTERVAL");
                    std::process::exit(1);
                }
            };
            Config::set_key("HUD_INTERVAL", iv);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:HUD_INTERVAL={}", iv);
        }

        "set_opt" => {
            let k = arg(1, "");
            let v = arg(2, "");
            let valid = matches!(
                k,
                "ENABLE_IDLE_AOT" | "ENABLE_SF_ADPF_HINT" | "KEEP_ADPF_ENABLED" | "GLOBAL_UNCAP_60HZ"
                    | "ENABLE_EMU_MEM_PREP" | "ENABLE_THERMAL_GUARD" | "ENABLE_NOTIFICATIONS"
                    | "NOTIFY_ON_EXIT" | "ENABLE_GAME_MODE_API" | "ENABLE_LIVE_FPS"
                    | "ENABLE_BG_CONSTANTS"
            );
            if !valid || !matches!(v, "0" | "1") {
                println!("ERR:INVALID_OPT");
                std::process::exit(1);
            }
            Config::set_key(k, v);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:{}={}", k, v);
        }

        "hud" => {
            let hud = match arg(1, "EVENT") {
                "HUD_60S" => "HUD_60S",
                "TOAST_60S" => "TOAST_60S",
                "OFF" => "OFF",
                _ => "EVENT",
            };
            Config::set_key("HUD_MODE", hud);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:HUD_MODE={}", hud);
        }

        "status_json" => {
            let cfg = Config::load();
            let mut st = SystemState::new();
            let mut tel = Telemetry::new();
            tel.read_thermal_hal();
            tel.read_battery();
            tel.read_live_rr();
            tel.read_cpu_clocks();
            let cur_state = read_status_kv("state");
            let cur_game = read_status_kv("active_game");
            let cur_lbl = read_status_kv("active_game_label");
            let cur_cls = read_status_kv("active_class");
            let cur_act = read_status_kv("active_mode");
            let cur_trig = read_status_kv("last_trigger");
            if cur_state == "game" && !cur_game.is_empty() && cur_game != "none" {
                tel.read_live_fps(&cur_game, cfg.enable_live_fps);
                tel.read_gfxinfo_summary(&cur_game);
            }
            let pid = read_trimmed(PID_FILE).parse::<u32>().unwrap_or(0);
            st.current_hwui = read_status_kv("hwui_pct").parse().unwrap_or(55);
            st.eff_cpu_boost = tel.tran_cpupower == 1;
            st.write_snapshots(&cfg, &tel, if cur_act.is_empty() { "BALANCED" } else { &cur_act }, if cur_state.is_empty() { "idle" } else { &cur_state }, &cur_game, &cur_lbl, &cur_cls, &cur_trig, pid);
            print!("{}", fs::read_to_string(STATE_JSON_FILE).unwrap_or_else(|_| "{}".into()));
        }

        "status" => {
            let cfg = Config::load();
            let mut st = SystemState::new();
            let mut tel = Telemetry::new();
            tel.read_thermal_hal();
            tel.read_battery();
            tel.read_live_rr();
            tel.read_cpu_clocks();
            let cur_state = read_status_kv("state");
            let cur_game = read_status_kv("active_game");
            if cur_state == "game" && !cur_game.is_empty() && cur_game != "none" {
                tel.read_live_fps(&cur_game, cfg.enable_live_fps);
                tel.read_gfxinfo_summary(&cur_game);
            }
            let ts = cfg.resolve_ts(&cur_game);
            let pid = read_trimmed(PID_FILE).parse::<u32>().unwrap_or(0);
            let alive = if pid_alive(pid) { 1 } else { 0 };
            let termux_api = if has_bin("termux-notification") { 1 } else { 0 };
            let gm = if st.probe_gm_api() { 1 } else { 0 };
            let b = |v: bool| if v { 1 } else { 0 };

            println!("alive={}", alive);
            println!("engine=rust");
            println!("termux_api={}", termux_api);
            println!("live_app_alive=0");
            println!("live_is_root={}", if is_root() { 1 } else { 0 });
            println!("live_gm_api={}", gm);
            println!("live_sf_hz={}", tel.live_sf_hz);
            println!("live_fps_now={}", tel.live_fps);
            println!("live_jank_pct={:.1}", tel.jank_pct);
            println!("live_frame_p95_ms={:.1}", tel.frame_p95_ms);
            println!("live_ts_src={}", ts.src);
            println!("live_ts_sens={}", ts.sens);
            println!("live_rr_sys={}", tel.rr_sys_mode);
            println!("live_rr_ovr={}", b(st.rr_override_on));
            println!("live_temp_dc={}", tel.bat_temp_dc);
            println!("live_soc_dc={}", tel.soc_dc);
            println!("live_cpu_dc={}", tel.cpu_dc);
            println!("live_gpu_dc={}", tel.gpu_dc);
            println!("live_skin_dc={}", tel.skin_dc);
            println!("live_board_dc={}", tel.board_dc);
            println!("live_mali_thr={}", tel.mali_throttle);
            println!("live_mali_max={}", tel.mali_max);
            println!("live_bat={}", tel.bat_level);
            println!("live_pwr={}", tel.pwr_mode);
            println!("live_pwr_ma={}", tel.pwr_ma);
            println!("live_pwr_mv={}", tel.pwr_mv);
            println!("live_pwr_mw={}", tel.pwr_mw);
            println!("live_pwr_w={}", tel.pwr_w_str);
            println!("live_xos_bypass={}", b(tel.xos_bypass));
            println!("live_xos_rr_cap={}", b(tel.xos_rr_cap));
            println!("live_xos_game_mode={}", b(tel.xos_game_mode));
            println!("live_xos_esports={}", b(tel.xos_esports));
            println!("live_low_power={}", b(tel.sys_low_power));
            let fg_pid = read_trimmed(FG_WATCH_PID_FILE).parse::<u32>().unwrap_or(0);
            println!("live_fg_watch={}", if pid_alive(fg_pid) { 1 } else { 0 });
            println!("live_tran_cpupower={}", tel.tran_cpupower);
            println!("live_cpu_l_mhz={}", tel.cpu_l_mhz);
            println!("live_cpu_b_mhz={}", tel.cpu_b_mhz);
            println!("live_cpu_p_mhz={}", tel.cpu_p_mhz);
            println!("live_tstat={}", tel.hal_tstat);
            println!("live_tsys={}", tel.hal_sys_tstat);
            println!("live_tchassis={}", tel.hal_chassis_stat);
            println!("live_hal_src={}", tel.hal_src);
            println!("live_htag={}", tel.hal_tag());
            println!("live_tlbl={}", tel.thermal_label());
            if let Ok(s) = fs::read_to_string(STATUS_FILE) {
                print!("{}", s);
            }
            println!("CONTROL_MODE={}", cfg.control_mode);
            println!("PROFILE_MODE={}", cfg.profile_mode);
            println!("HUD_MODE={}", cfg.hud_mode);
            println!("HUD_INTERVAL={}", cfg.hud_interval);
            println!("NOTIF_SRC={}", cfg.notif_src);
            println!("XOS_CPU_BOOST={}", cfg.xos_cpu_boost);
            println!("TS_MODE={}", cfg.ts_mode);
            println!("TS_SENS={}", cfg.ts_sens);
            println!("TS_RR={}", cfg.ts_rr);
            println!("TS_HWUI={}", cfg.ts_hwui);
            println!("TS_HINT={}", b(cfg.ts_hint));
            println!("TS_SF_ADPF={}", b(cfg.ts_sf_adpf));
            println!("TS_KEEP_UNCAP={}", b(cfg.ts_keep_uncap));
            println!("TS_OVERRIDE_RR={}", b(cfg.ts_override_rr));
            println!("TS_TRIM={}", b(cfg.ts_trim));
            println!("ENABLE_IDLE_AOT={}", b(cfg.enable_idle_aot));
            println!("ENABLE_SF_ADPF_HINT={}", b(cfg.enable_sf_adpf_hint));
            println!("KEEP_ADPF_ENABLED={}", b(cfg.keep_adpf_enabled));
            println!("GLOBAL_UNCAP_60HZ={}", b(cfg.global_uncap_60hz));
            println!("ENABLE_EMU_MEM_PREP={}", b(cfg.enable_emu_mem_prep));
            println!("ENABLE_THERMAL_GUARD={}", b(cfg.enable_thermal_guard));
            println!("ENABLE_LIVE_FPS={}", b(cfg.enable_live_fps));
            println!("ENABLE_BG_CONSTANTS={}", b(cfg.enable_bg_constants));
        }

        "apps" => {
            println!("===USER===");
            for p in user_packages() {
                println!("{}", p);
            }
            println!("===ACTIVE===");
            for p in read_lines(GAMES_ACTIVE) {
                println!("{}", p);
            }
            println!("===XARENA===");
            for p in read_lines(GAMES_XARENA) {
                println!("{}", p);
            }
            println!("===RULES===");
            for l in read_lines(GAME_RULES) {
                println!("{}", l);
            }
            println!("===TSRULES===");
            for l in read_lines(GAME_TS_RULES) {
                println!("{}", l);
            }
            println!("===LABELS===");
            for gp in read_lines(GAMES_ACTIVE) {
                println!("{}={}", gp, resolve_label(&gp));
            }
        }

        "set_label" => {
            let pkg = arg(1, "");
            if !is_valid_pkg(pkg) {
                println!("ERR:INVALID_PKG");
                std::process::exit(1);
            }
            let lbl = if args.len() > 2 { args[2..].join(" ") } else { String::new() };
            save_label(pkg, &lbl);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:LABEL={}={}", pkg, if lbl.is_empty() { "AUTO" } else { &lbl });
        }

        "set_rule" => {
            let pkg = arg(1, "");
            if !is_valid_pkg(pkg) {
                println!("ERR:INVALID_PKG");
                std::process::exit(1);
            }
            let r = GameRule {
                cls: match arg(2, "AUTO") { "COMP" => "COMP", "HEAVY" => "HEAVY", "EMU" => "EMU", _ => "AUTO" }.into(),
                fps: match arg(3, "off") { "30" => "30", "45" => "45", "60" => "60", "90" => "90", "120" => "120", _ => "off" }.into(),
                down: match arg(4, "off") { "0.90" => "0.90", "0.85" => "0.85", "0.75" => "0.75", "0.70" => "0.70", _ => "off" }.into(),
                rr: match arg(5, "off") { "60" => "60", "90" => "90", "120" => "120", "144" => "144", _ => "off" }.into(),
                uncap: arg(6, "0") == "1",
                aot: arg(7, "1") != "0",
                dnd: arg(8, "0") == "1",
            };
            GameRule::save(pkg, &r);
            write_atomic(RELOAD_FLAG, "");
            println!("OK:RULE={}|cls={}|rr={}|uncap={}|aot={}|dnd={}", pkg, r.cls, r.rr, if r.uncap { 1 } else { 0 }, if r.aot { 1 } else { 0 }, if r.dnd { 1 } else { 0 });
        }

        "add" => {
            let pkg = arg(1, "");
            if !is_valid_pkg(pkg) {
                println!("ERR:INVALID_PKG");
                std::process::exit(1);
            }
            list_del_pkg(GAMES_EXCLUDE, pkg);
            list_add_pkg(GAMES_CUSTOM, pkg);
            let (g, _) = discover_games_all();
            write_atomic(RESCAN_FLAG, "");
            println!("OK:ADDED={} TOTAL={}", pkg, g);
        }

        "del" => {
            let pkg = arg(1, "");
            if !is_valid_pkg(pkg) {
                println!("ERR:INVALID_PKG");
                std::process::exit(1);
            }
            list_del_pkg(GAMES_CUSTOM, pkg);
            list_add_pkg(GAMES_EXCLUDE, pkg);
            let (g, _) = discover_games_all();
            write_atomic(RESCAN_FLAG, "");
            println!("OK:REMOVED={} TOTAL={}", pkg, g);
        }

        "rescan" => {
            let (g, x) = discover_games_all();
            write_atomic(RESCAN_FLAG, "");
            println!("OK:GAMES={} XARENA={}", g, x);
        }

        "silence_ui" => {
            if run_cmd_ok(
                "am",
                &[
                    "start", "-a", "android.settings.CHANNEL_NOTIFICATION_SETTINGS",
                    "--es", "android.provider.extra.APP_PACKAGE", "com.android.shell",
                    "--es", "android.provider.extra.CHANNEL_ID", "shell_cmd",
                ],
            ) {
                println!("OK:OPENED_SHELL_CHANNEL_SETTINGS");
            } else if run_cmd_ok(
                "am",
                &[
                    "start", "-a", "android.settings.APP_NOTIFICATION_SETTINGS",
                    "--es", "android.provider.extra.APP_PACKAGE", "com.android.shell",
                ],
            ) {
                println!("OK:OPENED_SHELL_APP_NOTIF_SETTINGS");
            } else {
                println!("WARN:SETTINGS_BLOCKED_USE_APP_OR_EVENT_MODE");
            }
        }

        "art_boost" => {
            let (c, s) = art_boost_now();
            println!("OK:COMPILED={} ALREADY_CLEAN_OR_EXCL={}", c, s);
        }

        "reload" => {
            let pid = read_trimmed(PID_FILE).parse::<u32>().unwrap_or(0);
            if pid_alive(pid) {
                write_atomic(RELOAD_FLAG, "");
                println!("OK:DAEMON_RELOAD_SIGNALED");
            } else if spawn_daemon_bg() {
                println!("OK:DAEMON_STARTED");
            } else {
                println!("WARN:START_FAILED");
            }
        }

        "restart" => {
            if spawn_daemon_bg() {
                println!("OK:DAEMON_RESTARTED");
            } else {
                println!("WARN:RESTART_FAILED");
            }
        }

        "log" => {
            if let Ok(raw) = fs::read_to_string(SESSION_LOG) {
                let lines: Vec<&str> = raw.lines().collect();
                let start = lines.len().saturating_sub(20);
                for l in &lines[start..] {
                    println!("{}", l);
                }
            } else {
                println!("No gaming sessions recorded yet.");
            }
        }

        "uninstall_rollback" => {
            kill_stale_fg_watch();
            let mut st = SystemState::new();
            st.full_rollback();
            cancel_live_hud();
            println!("OK:ROLLBACK_COMPLETE");
        }

        "banner" => {
            print_cyber_banner();
            let g = count_active_games();
            let x = count_xarena_games();
            println!("  [>] Active Games: {} (XArena: {})", g, x);
        }

        "export_cfg" => {
            let mut blob = String::from("CYBER_PRIME_BACKUP_V1\n");
            let push_sec = |dst: &mut String, tag: &str, path: &str| {
                dst.push_str(&format!("===SEC:{}===\n", tag));
                if let Ok(raw) = fs::read_to_string(path) {
                    dst.push_str(&raw);
                    if !raw.ends_with('\n') && !raw.is_empty() {
                        dst.push('\n');
                    }
                }
            };
            push_sec(&mut blob, "CONFIG", CONFIG_FILE);
            push_sec(&mut blob, "RULES", GAME_RULES);
            push_sec(&mut blob, "TSRULES", GAME_TS_RULES);
            push_sec(&mut blob, "LABELS", GAME_LABELS);
            println!("OK:B64={}", b64_encode(blob.as_bytes()));
        }

        "import_cfg" => {
            let b64 = arg(1, "");
            if b64.is_empty() || b64.len() > 65536 {
                println!("ERR:INVALID_B64");
                std::process::exit(1);
            }
            let Some(bytes) = b64_decode(b64) else {
                println!("ERR:DECODE_FAILED");
                std::process::exit(1);
            };
            let Ok(text) = String::from_utf8(bytes) else {
                println!("ERR:INVALID_UTF8");
                std::process::exit(1);
            };
            if !text.starts_with("CYBER_PRIME_BACKUP_V1\n") {
                println!("ERR:INVALID_MAGIC");
                std::process::exit(1);
            }
            let mut cur_sec = "";
            let mut s_cfg = String::new();
            let mut s_rules = String::new();
            let mut s_ts = String::new();
            let mut s_lbl = String::new();
            for line in text.lines().skip(1) {
                let l = line.trim_end_matches('\r');
                match l {
                    "===SEC:CONFIG===" => cur_sec = "CONFIG",
                    "===SEC:RULES===" => cur_sec = "RULES",
                    "===SEC:TSRULES===" => cur_sec = "TSRULES",
                    "===SEC:LABELS===" => cur_sec = "LABELS",
                    _ => match cur_sec {
                        "CONFIG" => { s_cfg.push_str(l); s_cfg.push('\n'); }
                        "RULES" => { s_rules.push_str(l); s_rules.push('\n'); }
                        "TSRULES" => { s_ts.push_str(l); s_ts.push('\n'); }
                        "LABELS" => { s_lbl.push_str(l); s_lbl.push('\n'); }
                        _ => {}
                    }
                }
            }
            let mut restored = 0usize;
            if !s_cfg.trim().is_empty() {
                write_atomic(CONFIG_FILE, &s_cfg);
                chmod_world_readable(CONFIG_FILE);
                restored += 1;
            }
            write_atomic(GAME_RULES, &s_rules);
            chmod_world_readable(GAME_RULES);
            restored += 1;
            write_atomic(GAME_TS_RULES, &s_ts);
            chmod_world_readable(GAME_TS_RULES);
            restored += 1;
            write_atomic(GAME_LABELS, &s_lbl);
            chmod_world_readable(GAME_LABELS);
            restored += 1;
            write_atomic(RELOAD_FLAG, "");
            println!("OK:IMPORTED_SECTIONS={}", restored);
        }

        "io_bench" => {
            let path = format!("{}/.io_bench_tmp", STATE_DIR);
            let buf = vec![0xA5u8; 1_048_576];
            let t0 = std::time::Instant::now();
            let write_ok = fs::File::create(&path)
                .and_then(|mut f| {
                    use std::io::Write;
                    f.write_all(&buf)?;
                    f.sync_all()
                })
                .is_ok();
            let wr_ms = t0.elapsed().as_secs_f64() * 1000.0;
            if !write_ok {
                let _ = fs::remove_file(&path);
                println!("ERR:IO_WRITE_FAILED");
                std::process::exit(1);
            }
            let t1 = std::time::Instant::now();
            let read_len = fs::read(&path).map(|v| v.len()).unwrap_or(0);
            let rd_ms = t1.elapsed().as_secs_f64() * 1000.0;
            let _ = fs::remove_file(&path);
            let wr_mb_s = if wr_ms > 0.01 { 1000.0 / wr_ms } else { 9999.0 };
            let rd_mb_s = if rd_ms > 0.01 { 1000.0 / rd_ms } else { 9999.0 };
            println!(
                "OK:IO_1MB WRITE={:.2}ms ({:.0} MB/s) | READ={:.2}ms ({:.0} MB/s) | BYTES={}",
                wr_ms, wr_mb_s, rd_ms, rd_mb_s, read_len
            );
        }

        _ => {
            println!("Usage: cyber_prime_d {{daemon|ctl <set|set_ts|set_game_ts|del_game_ts|set_sens|set_cpuboost|notif_src|hud_interval|set_opt|hud|status|status_json|apps|set_label|set_rule|add|del|rescan|silence_ui|art_boost|export_cfg|import_cfg|io_bench|reload|restart|log|uninstall_rollback|banner>}}");
            std::process::exit(1);
        }
    }
}

fn main() {
    let args: Vec<String> = env::args().collect();
    match args.get(1).map(|s| s.as_str()).unwrap_or("") {
        "daemon" => run_daemon(),
        "ctl" => run_ctl(&args[2..]),
        "version" | "--version" | "-v" => println!("cyber_prime_d {}", MODULE_VER),
        _ => run_ctl(&args[1..]),
    }
}
