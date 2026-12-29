//! Configuration, per-game rules, per-game T-SAFE overrides, and labels.

use crate::util::*;
use std::collections::BTreeMap;
use std::fs;

#[derive(Clone, Debug)]
pub struct Config {
    pub control_mode: String,        // AUTO | MANUAL
    pub profile_mode: String,        // BALANCED | ESPORTS | THERMAL_SAFE
    pub hud_mode: String,            // EVENT | HUD_60S | TOAST_60S | OFF
    pub hud_interval: i64,           // 15 | 30 | 60
    pub notif_src: String,           // SHELL | OFF (legacy AUTO/APP/BOTH mapped to SHELL)
    pub xos_cpu_boost: String,       // OFF | ESPORTS | GAME (tran_cpupower_mode)
    pub notify_on_exit: bool,
    pub enable_game_mode_api: bool,
    pub enable_task_priority: bool,
    pub enable_emu_mem_prep: bool,
    pub keep_adpf_enabled: bool,
    pub enable_sf_adpf_hint: bool,
    pub global_uncap_60hz: bool,
    pub enable_idle_aot: bool,
    pub enable_thermal_guard: bool,
    pub enable_notifications: bool,
    pub enable_live_fps: bool,
    pub enable_bg_constants: bool,
    pub idle_check_interval: i64,
    pub game_check_interval: i64,
    pub fg_verify_interval: i64,
    pub ts_mode: String,             // AUTO | CUSTOM
    pub ts_sens: String,             // CONSERVADOR | ESTANDAR | GAMING
    pub ts_rr: String,               // off | 60 | 90 | 120
    pub ts_hwui: i32,                // 45..=65
    pub ts_hint: bool,
    pub ts_sf_adpf: bool,
    pub ts_keep_uncap: bool,
    pub ts_override_rr: bool,
    pub ts_trim: bool,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            control_mode: "AUTO".into(),
            profile_mode: "BALANCED".into(),
            hud_mode: "EVENT".into(),
            hud_interval: 60,
            notif_src: "SHELL".into(),
            xos_cpu_boost: "OFF".into(),
            notify_on_exit: true,
            enable_game_mode_api: true,
            enable_task_priority: true,
            enable_emu_mem_prep: true,
            keep_adpf_enabled: true,
            enable_sf_adpf_hint: true,
            global_uncap_60hz: false,
            enable_idle_aot: true,
            enable_thermal_guard: true,
            enable_notifications: true,
            enable_live_fps: true,
            enable_bg_constants: false,
            idle_check_interval: 10,
            game_check_interval: 3,
            fg_verify_interval: 15,
            ts_mode: "AUTO".into(),
            ts_sens: "ESTANDAR".into(),
            ts_rr: "90".into(),
            ts_hwui: 52,
            ts_hint: true,
            ts_sf_adpf: true,
            ts_keep_uncap: false,
            ts_override_rr: false,
            ts_trim: false,
        }
    }
}

fn parse_bool(v: &str, default: bool) -> bool {
    match v {
        "1" | "true" => true,
        "0" | "false" => false,
        _ => default,
    }
}

impl Config {
    pub fn load() -> Self {
        let mut c = Self::default();
        if let Ok(raw) = fs::read_to_string(CONFIG_FILE) {
            for line in raw.lines() {
                let l = line.trim_end_matches('\r').trim();
                if l.is_empty() || l.starts_with('#') {
                    continue;
                }
                if let Some((k, v)) = l.split_once('=') {
                    let k = k.trim();
                    let v = v.trim().trim_matches('"').trim_matches('\'');
                    match k {
                        "CONTROL_MODE" => c.control_mode = v.into(),
                        "PROFILE_MODE" => c.profile_mode = v.into(),
                        "HUD_MODE" => c.hud_mode = v.into(),
                        "HUD_INTERVAL" => c.hud_interval = v.parse().unwrap_or(60),
                        "NOTIF_SRC" => c.notif_src = v.into(),
                        "XOS_CPU_BOOST" => c.xos_cpu_boost = v.into(),
                        "NOTIFY_ON_EXIT" => c.notify_on_exit = parse_bool(v, true),
                        "ENABLE_GAME_MODE_API" => c.enable_game_mode_api = parse_bool(v, true),
                        "ENABLE_TASK_PRIORITY" => c.enable_task_priority = parse_bool(v, true),
                        "ENABLE_EMU_MEM_PREP" => c.enable_emu_mem_prep = parse_bool(v, true),
                        "KEEP_ADPF_ENABLED" => c.keep_adpf_enabled = parse_bool(v, true),
                        "ENABLE_SF_ADPF_HINT" => c.enable_sf_adpf_hint = parse_bool(v, true),
                        "GLOBAL_UNCAP_60HZ" => c.global_uncap_60hz = parse_bool(v, false),
                        "ENABLE_IDLE_AOT" => c.enable_idle_aot = parse_bool(v, true),
                        "ENABLE_THERMAL_GUARD" => c.enable_thermal_guard = parse_bool(v, true),
                        "ENABLE_NOTIFICATIONS" => c.enable_notifications = parse_bool(v, true),
                        "ENABLE_LIVE_FPS" => c.enable_live_fps = parse_bool(v, true),
                        "ENABLE_BG_CONSTANTS" => c.enable_bg_constants = parse_bool(v, false),
                        "IDLE_CHECK_INTERVAL" => c.idle_check_interval = v.parse().unwrap_or(10),
                        "GAME_CHECK_INTERVAL" => c.game_check_interval = v.parse().unwrap_or(3),
                        "FG_VERIFY_INTERVAL" => c.fg_verify_interval = v.parse().unwrap_or(15),
                        "TS_MODE" => c.ts_mode = v.into(),
                        "TS_SENS" => c.ts_sens = v.into(),
                        "TS_RR" => c.ts_rr = v.into(),
                        "TS_HWUI" => c.ts_hwui = v.parse().unwrap_or(52),
                        "TS_HINT" => c.ts_hint = parse_bool(v, true),
                        "TS_SF_ADPF" => c.ts_sf_adpf = parse_bool(v, true),
                        "TS_KEEP_UNCAP" => c.ts_keep_uncap = parse_bool(v, false),
                        "TS_OVERRIDE_RR" => c.ts_override_rr = parse_bool(v, false),
                        "TS_TRIM" => c.ts_trim = parse_bool(v, false),
                        _ => {}
                    }
                }
            }
        }
        c.sanitize();
        c
    }

    pub fn sanitize(&mut self) {
        if !matches!(self.control_mode.as_str(), "AUTO" | "MANUAL") {
            self.control_mode = "AUTO".into();
        }
        if !matches!(self.profile_mode.as_str(), "BALANCED" | "ESPORTS" | "THERMAL_SAFE") {
            self.profile_mode = "BALANCED".into();
        }
        if !matches!(self.hud_mode.as_str(), "EVENT" | "HUD_60S" | "TOAST_60S" | "OFF") {
            self.hud_mode = "EVENT".into();
        }
        if !matches!(self.hud_interval, 15 | 30 | 60) {
            self.hud_interval = 60;
        }
        if self.notif_src != "OFF" {
            self.notif_src = "SHELL".into();
        }
        if !matches!(self.xos_cpu_boost.as_str(), "OFF" | "ESPORTS" | "GAME") {
            self.xos_cpu_boost = "OFF".into();
        }
        if !matches!(self.ts_mode.as_str(), "AUTO" | "CUSTOM") {
            self.ts_mode = "AUTO".into();
        }
        if !matches!(self.ts_sens.as_str(), "CONSERVADOR" | "ESTANDAR" | "GAMING") {
            self.ts_sens = "ESTANDAR".into();
        }
        if !matches!(self.ts_rr.as_str(), "off" | "60" | "90" | "120") {
            self.ts_rr = "90".into();
        }
        self.ts_hwui = self.ts_hwui.clamp(45, 65);
        self.idle_check_interval = self.idle_check_interval.clamp(4, 30);
        self.game_check_interval = self.game_check_interval.clamp(2, 10);
        self.fg_verify_interval = self.fg_verify_interval.clamp(6, 30);
    }

    pub fn set_key(key: &str, val: &str) {
        ensure_dirs();
        let existing = fs::read_to_string(CONFIG_FILE).unwrap_or_default();
        let prefix = format!("{}=", key);
        let mut done = false;
        let mut out = String::new();
        for line in existing.lines() {
            let l = line.trim_end_matches('\r');
            if l.starts_with(&prefix) {
                out.push_str(&format!("{}={}\n", key, val));
                done = true;
            } else {
                out.push_str(l);
                out.push('\n');
            }
        }
        if !done {
            out.push_str(&format!("{}={}\n", key, val));
        }
        write_atomic(CONFIG_FILE, &out);
        chmod_world_readable(CONFIG_FILE);
    }

    pub fn resolve_ts(&self, pkg: &str) -> EffTsParams {
        if !pkg.is_empty() && pkg != "none" {
            if let Some(g) = GameTsRule::load_for(pkg) {
                return EffTsParams {
                    src: "GAME".into(),
                    sens: g.sens,
                    rr: g.rr,
                    hwui: g.hwui,
                    hint: g.hint,
                    sf_adpf: g.sf_adpf,
                    keep_uncap: g.keep_uncap,
                    override_rr: g.override_rr,
                    trim: g.trim,
                };
            }
        }
        if self.ts_mode == "AUTO" {
            EffTsParams {
                src: "GLOBAL".into(),
                sens: self.ts_sens.clone(),
                rr: "90".into(),
                hwui: 52,
                hint: true,
                sf_adpf: true,
                keep_uncap: false,
                override_rr: false,
                trim: false,
            }
        } else {
            EffTsParams {
                src: "GLOBAL".into(),
                sens: self.ts_sens.clone(),
                rr: self.ts_rr.clone(),
                hwui: self.ts_hwui,
                hint: self.ts_hint,
                sf_adpf: self.ts_sf_adpf,
                keep_uncap: self.ts_keep_uncap,
                override_rr: self.ts_override_rr,
                trim: self.ts_trim,
            }
        }
    }
}

#[derive(Clone, Debug)]
pub struct EffTsParams {
    pub src: String,
    pub sens: String,
    pub rr: String,
    pub hwui: i32,
    pub hint: bool,
    pub sf_adpf: bool,
    pub keep_uncap: bool,
    pub override_rr: bool,
    pub trim: bool,
}

impl EffTsParams {
    pub fn hwui_for_mode(&self, mode: &str) -> i32 {
        match mode {
            "ESPORTS" => 68,
            "SUSTAINED" => 60,
            "THERMAL_SAFE" => self.hwui,
            _ => 55,
        }
    }
}

#[derive(Clone, Debug)]
pub struct GameRule {
    pub cls: String,   // AUTO | COMP | HEAVY | EMU
    pub fps: String,   // off | 30 | 45 | 60 | 90 | 120
    pub down: String,  // off | 0.90 | 0.85 | 0.75 | 0.70
    pub rr: String,    // off | 60 | 90 | 120 | 144
    pub uncap: bool,
    pub aot: bool,
    pub dnd: bool,
}

impl Default for GameRule {
    fn default() -> Self {
        Self {
            cls: "AUTO".into(),
            fps: "off".into(),
            down: "off".into(),
            rr: "off".into(),
            uncap: false,
            aot: true,
            dnd: false,
        }
    }
}

impl GameRule {
    pub fn load_for(pkg: &str) -> Self {
        let mut r = Self::default();
        if pkg.is_empty() || pkg == "none" {
            return r;
        }
        for line in read_lines(GAME_RULES) {
            let parts: Vec<&str> = line.split('|').collect();
            if parts.first().copied() == Some(pkg) {
                if let Some(&c) = parts.get(1) {
                    if matches!(c, "AUTO" | "COMP" | "HEAVY" | "EMU") {
                        r.cls = c.into();
                    }
                }
                if let Some(&f) = parts.get(2) {
                    if matches!(f, "off" | "30" | "45" | "60" | "90" | "120") {
                        r.fps = f.into();
                    }
                }
                if let Some(&d) = parts.get(3) {
                    if matches!(d, "off" | "0.90" | "0.85" | "0.75" | "0.70") {
                        r.down = d.into();
                    }
                }
                if let Some(&rr) = parts.get(4) {
                    if matches!(rr, "off" | "60" | "90" | "120" | "144") {
                        r.rr = rr.into();
                    }
                }
                if let Some(&u) = parts.get(5) {
                    r.uncap = u == "1";
                }
                if let Some(&a) = parts.get(6) {
                    r.aot = a != "0";
                }
                if let Some(&d) = parts.get(7) {
                    r.dnd = d == "1";
                }
                break;
            }
        }
        r
    }

    pub fn save(pkg: &str, r: &Self) {
        ensure_dirs();
        let raw = fs::read_to_string(GAME_RULES).unwrap_or_default();
        let mut out = String::new();
        for line in raw.lines() {
            let l = line.trim_end_matches('\r');
            if l.split('|').next() != Some(pkg) {
                out.push_str(l);
                out.push('\n');
            }
        }
        if r.cls != "AUTO" || r.fps != "off" || r.down != "off" || r.rr != "off" || r.uncap || !r.aot || r.dnd {
            out.push_str(&format!(
                "{}|{}|{}|{}|{}|{}|{}|{}\n",
                pkg,
                r.cls,
                r.fps,
                r.down,
                r.rr,
                if r.uncap { "1" } else { "0" },
                if r.aot { "1" } else { "0" },
                if r.dnd { "1" } else { "0" }
            ));
        }
        write_atomic(GAME_RULES, &out);
        chmod_world_readable(GAME_RULES);
    }
}

#[derive(Clone, Debug)]
pub struct GameTsRule {
    pub sens: String,
    pub rr: String,
    pub hwui: i32,
    pub hint: bool,
    pub sf_adpf: bool,
    pub keep_uncap: bool,
    pub override_rr: bool,
    pub trim: bool,
}

impl GameTsRule {
    pub fn load_for(pkg: &str) -> Option<Self> {
        for line in read_lines(GAME_TS_RULES) {
            let parts: Vec<&str> = line.split('|').collect();
            if parts.first().copied() == Some(pkg) {
                let s = parts.get(1).copied().unwrap_or("ESTANDAR");
                let sens = if matches!(s, "CONSERVADOR" | "ESTANDAR" | "GAMING") { s } else { "ESTANDAR" };
                let r = parts.get(2).copied().unwrap_or("90");
                let rr = if matches!(r, "off" | "60" | "90" | "120") { r } else { "90" };
                let hwui = parts.get(3).and_then(|v| v.parse::<i32>().ok()).unwrap_or(52).clamp(45, 65);
                let hint = parts.get(4).copied().unwrap_or("1") != "0";
                let sf_adpf = parts.get(5).copied().unwrap_or("1") != "0";
                let keep_uncap = parts.get(6).copied().unwrap_or("0") == "1";
                let override_rr = parts.get(7).copied().unwrap_or("0") == "1";
                let trim = parts.get(8).copied().unwrap_or("0") == "1";
                return Some(Self {
                    sens: sens.into(),
                    rr: rr.into(),
                    hwui,
                    hint,
                    sf_adpf,
                    keep_uncap,
                    override_rr,
                    trim,
                });
            }
        }
        None
    }

    pub fn save(pkg: &str, r: &Self) {
        ensure_dirs();
        let raw = fs::read_to_string(GAME_TS_RULES).unwrap_or_default();
        let mut out = String::new();
        for line in raw.lines() {
            let l = line.trim_end_matches('\r');
            if l.split('|').next() != Some(pkg) {
                out.push_str(l);
                out.push('\n');
            }
        }
        out.push_str(&format!(
            "{}|{}|{}|{}|{}|{}|{}|{}|{}\n",
            pkg,
            r.sens,
            r.rr,
            r.hwui.clamp(45, 65),
            if r.hint { "1" } else { "0" },
            if r.sf_adpf { "1" } else { "0" },
            if r.keep_uncap { "1" } else { "0" },
            if r.override_rr { "1" } else { "0" },
            if r.trim { "1" } else { "0" }
        ));
        write_atomic(GAME_TS_RULES, &out);
        chmod_world_readable(GAME_TS_RULES);
    }

    pub fn delete(pkg: &str) {
        let Ok(raw) = fs::read_to_string(GAME_TS_RULES) else { return };
        let mut out = String::new();
        for line in raw.lines() {
            let l = line.trim_end_matches('\r');
            if l.split('|').next() != Some(pkg) {
                out.push_str(l);
                out.push('\n');
            }
        }
        write_atomic(GAME_TS_RULES, &out);
        chmod_world_readable(GAME_TS_RULES);
    }
}

pub fn load_labels() -> BTreeMap<String, String> {
    let mut map = BTreeMap::new();
    for line in read_lines(GAME_LABELS) {
        if let Some((k, v)) = line.split_once('=') {
            let k = k.trim();
            let v = v.trim();
            if !k.is_empty() && !v.is_empty() {
                map.insert(k.to_string(), v.to_string());
            }
        }
    }
    map
}

pub fn save_label(pkg: &str, label: &str) {
    ensure_dirs();
    let raw = fs::read_to_string(GAME_LABELS).unwrap_or_default();
    let mut out = String::new();
    for line in raw.lines() {
        let l = line.trim_end_matches('\r');
        if l.split('=').next() != Some(pkg) {
            out.push_str(l);
            out.push('\n');
        }
    }
    let clean: String = label
        .chars()
        .filter(|c| *c != '\r' && *c != '\n' && *c != '=')
        .collect();
    let clean = clean.trim();
    if !clean.is_empty() {
        out.push_str(&format!("{}={}\n", pkg, clean));
    }
    write_atomic(GAME_LABELS, &out);
    chmod_world_readable(GAME_LABELS);
}
