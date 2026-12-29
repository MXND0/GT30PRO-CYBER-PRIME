//! Real MT6897 / XOS 16.3.0 hardware telemetry (zero-overhead sysfs + Binder reads).

use crate::util::*;
use std::fs;

#[derive(Clone, Debug, Default)]
pub struct Telemetry {
    pub soc_dc: i32,
    pub cpu_dc: i32,
    pub gpu_dc: i32,
    pub skin_dc: i32,
    pub hal_bat_dc: i32,
    pub board_dc: i32,
    pub mali_throttle: i32,
    pub mali_max: i32,
    pub hal_tstat: i32,
    pub hal_sys_tstat: i32,
    pub hal_chassis_stat: i32,
    pub hal_src: String,
    pub soc_stat: i32,
    pub cpu_stat: i32,
    pub gpu_stat: i32,
    pub skin_stat: i32,
    pub bat_stat: i32,

    pub bat_temp_dc: i32,
    pub bat_level: i32,
    pub bat_status: i32,
    pub pwr_mode: String,
    pub pwr_ma: i64,
    pub pwr_mv: i64,
    pub pwr_mw: i64,
    pub pwr_w_str: String,

    pub xos_bypass: bool,
    pub xos_rr_cap: bool,
    pub xos_game_mode: bool,
    pub xos_esports: bool,
    pub sys_low_power: bool,
    pub tran_cpupower: i32,

    pub cpu_l_mhz: i64,
    pub cpu_b_mhz: i64,
    pub cpu_p_mhz: i64,

    pub rr_sys_mode: String,
    pub live_sf_hz: i32,
    pub live_fps: i32,
    pub jank_pct: f64,
    pub frame_p95_ms: f64,
}

impl Telemetry {
    pub fn new() -> Self {
        Self {
            mali_max: 64,
            hal_src: "NONE".into(),
            bat_temp_dc: 350,
            bat_level: 50,
            bat_status: 3,
            pwr_mode: "BAT".into(),
            pwr_w_str: "--".into(),
            rr_sys_mode: "10000".into(),
            ..Default::default()
        }
    }

    pub fn read_thermal_hal(&mut self) {
        let raw = run_cmd("dumpsys", &["thermalservice"]);
        let mut sec = "";
        let mut st_sys = 0i32;
        let mut mali = 0i32;
        let mut hal_vals: [Option<(i32, i32)>; 5] = [None; 5]; // SOC, CPU, GPU, SKIN, BATTERY
        let mut cache_vals: [Option<(i32, i32)>; 5] = [None; 5];

        let idx_for = |name: &str| -> Option<usize> {
            match name {
                "SOC" => Some(0),
                "CPU" => Some(1),
                "GPU" => Some(2),
                "SKIN" => Some(3),
                "BATTERY" => Some(4),
                _ => None,
            }
        };

        for line in raw.lines() {
            let l = line.trim();
            if l.starts_with("Thermal Status:") || l.starts_with("Current Status:") {
                if let Some(tok) = l.split_whitespace().nth(2) {
                    st_sys = tok.parse::<i32>().unwrap_or(0);
                }
            } else if l.starts_with("Cached temperatures:") {
                sec = "cache";
            } else if l.starts_with("Current temperatures from HAL:") {
                sec = "hal";
            } else if l.starts_with("Current cooling devices from HAL:") {
                sec = "cool";
            } else if l.starts_with("Temperature static thresholds") || l.starts_with("Temperature headroom") {
                sec = "other";
            } else if l.contains("Temperature{") {
                let val = extract_field(l, "mValue=").and_then(|s| s.parse::<f64>().ok()).unwrap_or(-1.0);
                let name = extract_field(l, "mName=").unwrap_or("");
                let mstat = extract_field(l, "mStatus=").and_then(|s| s.parse::<i32>().ok()).unwrap_or(0);
                if let Some(idx) = idx_for(name) {
                    if val > 1.0 && val < 130.0 {
                        let dc = (val * 10.0 + 0.5) as i32;
                        if sec == "hal" {
                            hal_vals[idx] = Some((dc, mstat));
                        } else if sec == "cache" && cache_vals[idx].is_none() {
                            cache_vals[idx] = Some((dc, mstat));
                        }
                    }
                }
            } else if sec == "cool" && l.contains("CoolingDevice{") {
                if l.contains("mali") || l.contains("mType=3,") || l.contains("mType=3}") {
                    if let Some(v) = extract_field(l, "mValue=").and_then(|s| s.parse::<i32>().ok()) {
                        mali = v;
                    }
                }
            }
        }

        let pick = |i: usize| hal_vals[i].or(cache_vals[i]).unwrap_or((0, 0));
        let (soc, soc_st) = pick(0);
        let (cpu, cpu_st) = pick(1);
        let (gpu, gpu_st) = pick(2);
        let (skin, skin_st) = pick(3);
        let (bat, bat_st) = pick(4);

        self.soc_dc = soc;
        self.cpu_dc = cpu;
        self.gpu_dc = gpu;
        self.skin_dc = skin;
        self.hal_bat_dc = bat;
        self.soc_stat = soc_st;
        self.cpu_stat = cpu_st;
        self.gpu_stat = gpu_st;
        self.skin_stat = skin_st;
        self.bat_stat = bat_st;
        self.mali_throttle = mali;
        self.mali_max = 64;
        self.hal_sys_tstat = st_sys;

        let chassis_st = st_sys.max(skin_st).max(bat_st);
        let eff_st = chassis_st.max(soc_st).max(gpu_st).max(cpu_st);
        self.hal_chassis_stat = chassis_st;
        self.hal_tstat = eff_st;
        self.hal_src = if eff_st <= 0 {
            "NONE"
        } else if skin_st == eff_st {
            "SKIN"
        } else if soc_st == eff_st {
            "SOC"
        } else if gpu_st == eff_st {
            "GPU"
        } else if bat_st == eff_st {
            "BAT"
        } else if cpu_st == eff_st {
            "CPU"
        } else {
            "SYS"
        }
        .to_string();

        if bat > 0 {
            self.bat_temp_dc = bat;
        }

        let brd_raw = settings_get("system", "tran_board_temperature");
        if let Ok(v) = brd_raw.parse::<f64>() {
            if v > 1.0 && v < 120.0 {
                self.board_dc = (v * 10.0 + 0.5) as i32;
            }
        }
    }

    pub fn read_xos_flags(&mut self) {
        self.xos_bypass = false;
        self.xos_rr_cap = false;
        self.xos_game_mode = false;
        self.xos_esports = false;
        self.sys_low_power = false;
        let global = run_cmd("settings", &["list", "global"]);
        for line in global.lines() {
            if let Some((k, v)) = line.split_once('=') {
                let on = v.trim().parse::<i32>().unwrap_or(0) > 0;
                match k.trim() {
                    "os_bypass_status" => self.xos_bypass = on,
                    "tran_high_temperature_limit_refresh_rate" => self.xos_rr_cap = on,
                    "transsion_game_mode" => self.xos_game_mode = on,
                    "os_game_e_sports_mode" => self.xos_esports = on,
                    "low_power" => self.sys_low_power = on,
                    _ => {}
                }
            }
        }
        self.tran_cpupower = settings_get("system", "tran_cpupower_mode").parse().unwrap_or(0);
    }

    pub fn read_power_draw(&mut self) {
        self.pwr_ma = 0;
        self.pwr_mv = 0;
        self.pwr_mw = 0;
        self.pwr_w_str = "--".into();

        let cur_now = read_trimmed("/sys/class/power_supply/battery/current_now");
        let cur_s = if cur_now.parse::<i64>().is_ok() {
            cur_now
        } else {
            read_trimmed("/sys/class/power_supply/battery/current_avg")
        };
        let volt_s = read_trimmed("/sys/class/power_supply/battery/voltage_now");
        let Ok(c) = cur_s.parse::<f64>() else { return };
        let Ok(v) = volt_s.parse::<f64>() else { return };
        if v <= 0.0 {
            return;
        }
        let ma = c / 1000.0;
        let mv = if v > 100_000.0 { v / 1000.0 } else { v };
        let mw = (ma * mv) / 1000.0;
        let w = mw / 1000.0;

        self.pwr_ma = ma.round() as i64;
        self.pwr_mv = mv.round() as i64;
        self.pwr_mw = mw.round() as i64;
        self.pwr_w_str = if w > 0.05 {
            format!("+{:.1}W", w)
        } else if w < -0.05 {
            format!("{:.1}W", w)
        } else {
            "0.0W".into()
        };
    }

    pub fn read_cpu_clocks(&mut self) {
        let read_mhz = |path: &str| -> i64 {
            fs::read_to_string(path)
                .ok()
                .and_then(|s| s.trim().parse::<i64>().ok())
                .map(|khz| khz / 1000)
                .unwrap_or(0)
        };
        self.cpu_l_mhz = read_mhz("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq");
        self.cpu_b_mhz = read_mhz("/sys/devices/system/cpu/cpu4/cpufreq/scaling_cur_freq");
        self.cpu_p_mhz = read_mhz("/sys/devices/system/cpu/cpu7/cpufreq/scaling_cur_freq");
    }

    pub fn read_battery(&mut self) {
        self.read_xos_flags();
        self.read_power_draw();

        let dump = run_cmd("dumpsys", &["battery"]);
        let mut ac = false;
        let mut usb = false;
        let mut wl = false;
        for line in dump.lines() {
            let l = line.trim();
            if let Some(v) = l.strip_prefix("temperature:") {
                if let Ok(dc) = v.trim().parse::<i32>() {
                    self.bat_temp_dc = dc;
                }
            } else if let Some(v) = l.strip_prefix("level:") {
                if let Ok(lv) = v.trim().parse::<i32>() {
                    self.bat_level = lv;
                }
            } else if let Some(v) = l.strip_prefix("status:") {
                if let Ok(st) = v.trim().parse::<i32>() {
                    self.bat_status = st;
                }
            } else if let Some(v) = l.strip_prefix("AC powered:") {
                ac = v.trim() == "true";
            } else if let Some(v) = l.strip_prefix("USB powered:") {
                usb = v.trim() == "true";
            } else if let Some(v) = l.strip_prefix("Wireless powered:") {
                wl = v.trim() == "true";
            }
        }
        self.pwr_mode = if ac || usb || wl {
            if self.xos_bypass || self.bat_status == 4 || self.bat_status == 3 {
                "BYPASS"
            } else if ac {
                "AC"
            } else if wl {
                "WIRELESS"
            } else {
                "USB"
            }
        } else {
            "BAT"
        }
        .to_string();
    }

    pub fn read_live_rr(&mut self) {
        let rm = settings_get("system", "tran_refresh_mode");
        if rm == "null" || (!rm.is_empty() && rm.bytes().all(|b| b.is_ascii_digit())) {
            self.rr_sys_mode = rm;
        }
        let sf = run_cmd("dumpsys", &["SurfaceFlinger"]);
        self.live_sf_hz = 0;
        for line in sf.lines() {
            if line.contains("activeMode=") {
                if let Some(idx) = line.find("vsyncRate=") {
                    let rest = &line[idx + 10..];
                    let num_s = rest.split_whitespace().next().unwrap_or("");
                    if let Ok(hz) = num_s.parse::<f64>() {
                        self.live_sf_hz = (hz + 0.5) as i32;
                        break;
                    }
                }
            }
        }
    }

    pub fn read_live_fps(&mut self, pkg: &str, enabled: bool) {
        self.live_fps = 0;
        if !enabled || pkg.is_empty() || pkg == "none" {
            return;
        }
        let list = run_cmd("dumpsys", &["SurfaceFlinger", "--list"]);
        let mut p1 = Vec::new();
        let mut p2 = Vec::new();
        let mut p3 = Vec::new();
        let mut p4 = Vec::new();

        for line in list.lines() {
            if !line.contains(pkg) {
                continue;
            }
            if line.contains("ActivityRecord{")
                || line.contains("ActivityRecordInputSink")
                || line.contains("Bounds for - ")
                || line.contains("Background for ")
                || line.contains("_transition-leash")
                || line.contains("animation-leash")
            {
                continue;
            }
            let mut s = line.trim();
            if let Some(rest) = s.strip_prefix("RequestedLayerState{") {
                s = rest;
            }
            for marker in [" parentId=", " relativeParentId=", " z="] {
                if let Some(pos) = s.find(marker) {
                    s = &s[..pos];
                }
            }
            s = s.trim_end_matches('}').trim();
            if s.is_empty() {
                continue;
            }
            if s.contains("(BLAST)") {
                p1.push(s);
            } else if s.contains("SurfaceView[") {
                p2.push(s);
            } else if !starts_hex_addr(s) {
                p3.push(s);
            } else {
                p4.push(s);
            }
        }

        let mut best_fps = 0i32;
        let mut best_ts = 0i64;
        let mut best_p95 = 0.0f64;
        let mut best_jank = 0.0f64;
        for layer in p1.into_iter().chain(p2).chain(p3).chain(p4).take(8) {
            let lat = run_cmd("dumpsys", &["SurfaceFlinger", "--latency", layer]);
            let mut ts: Vec<i64> = Vec::with_capacity(128);
            for (i, line) in lat.lines().enumerate() {
                if i == 0 {
                    continue;
                }
                let mut cols = line.split_whitespace();
                let _ = cols.next();
                if let Some(c2) = cols.next() {
                    if let Ok(t) = c2.parse::<i64>() {
                        if t > 1_000_000_000 && t < 9_000_000_000_000_000_000 {
                            ts.push(t);
                        }
                    }
                }
            }
            if ts.len() >= 4 {
                let n = ts.len();
                let end_t = ts[n - 1];
                let mut si = n - 1;
                while si > 0 && (end_t - ts[si - 1]) <= 1_200_000_000 {
                    si -= 1;
                }
                let fc = (n - 1 - si) as f64;
                let span = (end_t - ts[si]) as f64;
                if fc >= 2.0 && span > 50_000_000.0 {
                    let mut fps = (fc * 1_000_000_000.0) / span;
                    if fps > 146.0 {
                        fps = 146.0;
                    }
                    if fps >= 1.0 && end_t > best_ts {
                        best_ts = end_t;
                        best_fps = (fps + 0.5) as i32;

                        // Compute REAL frame-time P95 & jank% from the actual game SurfaceView
                        // instead of dumpsys gfxinfo (which only tracks HWUI UI overlays).
                        let mut dts: Vec<f64> = Vec::with_capacity(n);
                        for k in 1..n {
                            let d_ms = (ts[k] - ts[k - 1]) as f64 / 1_000_000.0;
                            if (1.0..=250.0).contains(&d_ms) {
                                dts.push(d_ms);
                            }
                        }
                        if dts.len() >= 5 {
                            dts.sort_by(|a, b| a.partial_cmp(b).unwrap_or(std::cmp::Ordering::Equal));
                            let m = dts.len();
                            let med = dts[m / 2];
                            let p95_idx = (((m - 1) as f64) * 0.95).round() as usize;
                            best_p95 = dts[p95_idx.min(m - 1)];
                            let jank_thr = (med * 1.5).max(med + 3.0);
                            let janks = dts.iter().filter(|&&d| d > jank_thr).count();
                            best_jank = (janks as f64 * 100.0) / (m as f64);
                        } else {
                            best_p95 = 0.0;
                            best_jank = 0.0;
                        }
                    }
                }
            }
        }
        self.live_fps = best_fps;
        if best_fps > 0 && best_p95 > 0.0 {
            self.frame_p95_ms = best_p95;
            self.jank_pct = best_jank;
        }
    }

    pub fn read_gfxinfo_summary(&mut self, pkg: &str) {
        // When SurfaceFlinger --latency already provided real game P95/jank%, keep it!
        if self.live_fps > 0 && self.frame_p95_ms > 0.0 {
            return;
        }
        self.jank_pct = 0.0;
        self.frame_p95_ms = 0.0;
        if pkg.is_empty() || pkg == "none" {
            return;
        }
        let out = run_cmd("dumpsys", &["gfxinfo", pkg]);
        for line in out.lines() {
            let l = line.trim();
            if l.starts_with("Janky frames:") {
                if let Some(p_start) = l.find('(') {
                    if let Some(p_end) = l[p_start..].find('%') {
                        if let Ok(v) = l[p_start + 1..p_start + p_end].trim().parse::<f64>() {
                            self.jank_pct = v;
                        }
                    }
                }
            } else if let Some(rest) = l.strip_prefix("95th percentile:") {
                let num = rest.trim().trim_end_matches("ms").trim();
                if let Ok(v) = num.parse::<f64>() {
                    self.frame_p95_ms = v;
                }
            }
        }
    }

    pub fn thermal_label(&self) -> &'static str {
        match self.hal_tstat {
            0 => "NONE",
            1 => "LIGHT",
            2 => "MODERATE",
            3 => "SEVERE",
            _ => "CRITICAL",
        }
    }

    pub fn hal_tag(&self) -> String {
        let sh = match self.hal_tstat {
            0 => "NONE",
            1 => "LGT",
            2 => "MOD",
            3 => "SEV",
            _ => "CRIT",
        };
        if self.hal_tstat > 0 && !self.hal_src.is_empty() && self.hal_src != "NONE" {
            format!("{}({})", sh, self.hal_src)
        } else {
            sh.to_string()
        }
    }
}

fn extract_field<'a>(line: &'a str, key: &str) -> Option<&'a str> {
    let pos = line.find(key)?;
    let rest = &line[pos + key.len()..];
    let end = rest.find([',', '}']).unwrap_or(rest.len());
    Some(rest[..end].trim())
}

fn starts_hex_addr(s: &str) -> bool {
    let mut chars = s.split_whitespace();
    let Some(first) = chars.next() else { return false };
    (5..=8).contains(&first.len()) && first.bytes().all(|b| b.is_ascii_hexdigit()) && chars.next().is_some()
}

pub fn is_screen_awake() -> bool {
    let pw = run_cmd("dumpsys", &["power"]);
    for line in pw.lines() {
        if let Some(rest) = line.trim().strip_prefix("mWakefulness=") {
            return rest.trim() == "Awake";
        }
    }
    let disp = run_cmd("dumpsys", &["display"]);
    for line in disp.lines() {
        if let Some(rest) = line.trim().strip_prefix("mState=") {
            return rest.trim() == "ON";
        }
    }
    true
}

pub fn fg_pkg() -> String {
    let act = run_cmd("dumpsys", &["activity", "activities"]);
    for line in act.lines() {
        if line.contains("topResumedActivity=") || line.contains("mResumedActivity:") {
            if let Some(pkg) = parse_u_pkg(line) {
                return pkg;
            }
        }
    }
    let win = run_cmd("dumpsys", &["window", "displays"]);
    for line in win.lines() {
        if line.contains("mCurrentFocus=Window{") {
            if let Some(pkg) = parse_u_pkg(line) {
                return pkg;
            }
        }
    }
    let stack = run_cmd("cmd", &["activity", "stack", "info", "1", "1"]);
    for line in stack.lines() {
        if let Some(pos) = line.find("topActivity=ComponentInfo{") {
            let rest = &line[pos + 26..];
            if let Some(pkg) = rest.split('/').next() {
                if is_valid_pkg(pkg) {
                    return pkg.to_string();
                }
            }
        }
    }
    String::new()
}

fn parse_u_pkg(line: &str) -> Option<String> {
    let bytes = line.as_bytes();
    for i in 0..bytes.len().saturating_sub(2) {
        if bytes[i] == b'u' && bytes[i + 1].is_ascii_digit() {
            let mut j = i + 1;
            while j < bytes.len() && bytes[j].is_ascii_digit() {
                j += 1;
            }
            if j < bytes.len() && bytes[j] == b' ' {
                let rest = line[j..].trim_start();
                let pkg = rest.split(['/', '}', ' ']).next().unwrap_or("");
                if is_valid_pkg(pkg) {
                    return Some(pkg.to_string());
                }
            }
        }
    }
    None
}
