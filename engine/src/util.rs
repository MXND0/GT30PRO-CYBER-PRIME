//! Shared OS, file, time, and command utilities (zero-bloat std only).

use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::Path;
use std::process::{Command, Stdio};
use std::time::{SystemTime, UNIX_EPOCH};

pub const MODULE_VER: &str = "2.3.0";
pub const STATE_DIR: &str = "/data/local/tmp/cyber_prime";
pub const MARKER_DIR: &str = "/data/local/tmp/cyber_prime/markers";
pub const CONFIG_FILE: &str = "/data/local/tmp/cyber_prime/config.conf";
pub const STRINGSLOG: &str = "/data/local/tmp/cyber_prime/stringslog";
pub const GAMES_AUTO: &str = "/data/local/tmp/cyber_prime/games_auto.txt";
pub const GAMES_XARENA: &str = "/data/local/tmp/cyber_prime/games_xarena.txt";
pub const GAMES_CUSTOM: &str = "/data/local/tmp/cyber_prime/games_custom.txt";
pub const GAMES_EXCLUDE: &str = "/data/local/tmp/cyber_prime/games_exclude.txt";
pub const GAMES_ACTIVE: &str = "/data/local/tmp/cyber_prime/games_active.txt";
pub const GAMES_EXTRA: &str = "/data/local/tmp/cyber_prime/games_extra.txt";
pub const GAME_RULES: &str = "/data/local/tmp/cyber_prime/game_rules.conf";
pub const GAME_TS_RULES: &str = "/data/local/tmp/cyber_prime/game_ts_rules.conf";
pub const GAME_LABELS: &str = "/data/local/tmp/cyber_prime/game_labels.conf";
pub const AOT_STAMPS: &str = "/data/local/tmp/cyber_prime/aot_stamps.conf";
pub const AOT_STATUS_FILE: &str = "/data/local/tmp/cyber_prime/aot_status.txt";
pub const USER_SD_GAMES: &str = "/storage/emulated/0/Download/CYBER_PRIME_games.txt";
pub const SESSION_LOG: &str = "/data/local/tmp/cyber_prime/session_log.txt";
pub const PID_FILE: &str = "/data/local/tmp/cyber_prime/service.pid";
pub const FG_WATCH_DEX_PATH: &str = "/data/local/tmp/cyber_prime/fg_watch.dex";
pub const FG_WATCH_PID_FILE: &str = "/data/local/tmp/cyber_prime/fg_watch.pid";
pub const RELOAD_FLAG: &str = "/data/local/tmp/cyber_prime/reload.flag";
pub const RESCAN_FLAG: &str = "/data/local/tmp/cyber_prime/rescan.flag";
pub const STATUS_FILE: &str = "/data/local/tmp/cyber_prime/status.txt";
pub const STATE_JSON_FILE: &str = "/data/local/tmp/cyber_prime/state.json";
pub const NOTIF_TAG_LIVE: &str = "gt30pro_cyber_prime_live";
pub const NOTIF_ICON_SMALL: &str = "/data/local/tmp/cyber_prime/notif_small.png";
pub const NOTIF_ICON_LARGE: &str = "/data/local/tmp/cyber_prime/notif_large.png";
pub const TERMUX_NOTIF_ID: &str = "3030";
pub const BRAND_TITLE: &str = "GT 30 PRO CYBER PRIME";

pub fn ensure_dirs() {
    let _ = fs::create_dir_all(STATE_DIR);
    let _ = fs::create_dir_all(MARKER_DIR);
}

pub fn read_trimmed(path: &str) -> String {
    fs::read_to_string(path)
        .map(|s| s.trim().to_string())
        .unwrap_or_default()
}

pub fn read_lines(path: &str) -> Vec<String> {
    fs::read_to_string(path)
        .map(|s| {
            s.lines()
                .map(|l| l.trim_end_matches('\r').trim().to_string())
                .filter(|l| !l.is_empty() && !l.starts_with('#'))
                .collect()
        })
        .unwrap_or_default()
}

pub fn write_atomic(path: &str, content: &str) {
    if let Some(parent) = Path::new(path).parent() {
        let _ = fs::create_dir_all(parent);
    }
    let tmp = format!("{}.tmp.{}", path, std::process::id());
    if fs::write(&tmp, content).is_ok() {
        let _ = fs::rename(&tmp, path);
    }
}

pub fn chmod_world_readable(path: &str) {
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        if let Ok(meta) = fs::metadata(path) {
            let mut perms = meta.permissions();
            perms.set_mode(0o644);
            let _ = fs::set_permissions(path, perms);
        }
    }
}

pub fn append_line(path: &str, line: &str) {
    if let Ok(mut f) = OpenOptions::new().create(true).append(true).open(path) {
        let _ = writeln!(f, "{}", line);
    }
}

pub fn now_epoch() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0)
}

pub fn run_cmd(bin: &str, args: &[&str]) -> String {
    Command::new(bin)
        .args(args)
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).into_owned())
        .unwrap_or_default()
}

pub fn run_cmd_both(bin: &str, args: &[&str]) -> (i32, String) {
    match Command::new(bin).args(args).stdin(Stdio::null()).output() {
        Ok(o) => {
            let mut s = String::from_utf8_lossy(&o.stdout).into_owned();
            if !o.stderr.is_empty() {
                s.push_str(&String::from_utf8_lossy(&o.stderr));
            }
            (o.status.code().unwrap_or(-1), s)
        }
        Err(_) => (-1, String::new()),
    }
}

pub fn run_cmd_ok(bin: &str, args: &[&str]) -> bool {
    Command::new(bin)
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

pub fn has_bin(name: &str) -> bool {
    for dir in ["/system/bin", "/system/xbin", "/vendor/bin", "/data/data/com.termux/files/usr/bin"] {
        if Path::new(dir).join(name).exists() {
            return true;
        }
    }
    Command::new("which")
        .arg(name)
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

pub fn getprop(prop: &str) -> String {
    run_cmd("getprop", &[prop]).trim().to_string()
}

pub fn setprop(prop: &str, val: &str) -> bool {
    run_cmd_ok("setprop", &[prop, val])
}

pub fn settings_get(ns: &str, key: &str) -> String {
    run_cmd("settings", &["get", ns, key]).trim().to_string()
}

pub fn settings_put(ns: &str, key: &str, val: &str) -> bool {
    run_cmd_ok("settings", &["put", ns, key, val])
}

pub fn settings_del(ns: &str, key: &str) -> bool {
    run_cmd_ok("settings", &["delete", ns, key])
}

pub fn is_root() -> bool {
    run_cmd("id", &["-u"]).trim() == "0"
}

pub fn is_valid_pkg(pkg: &str) -> bool {
    !pkg.is_empty()
        && pkg.contains('.')
        && pkg
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'.')
}

pub fn pidof_exists(pkg: &str) -> bool {
    !run_cmd("pidof", &["-s", pkg]).trim().is_empty()
}

pub fn pid_alive(pid: u32) -> bool {
    if pid == 0 {
        return false;
    }
    let status_path = format!("/proc/{}/status", pid);
    match fs::read_to_string(&status_path) {
        Ok(text) => {
            for line in text.lines() {
                if let Some(rest) = line.strip_prefix("State:") {
                    let st = rest.trim().chars().next().unwrap_or('Z');
                    return st != 'Z' && st != 'X';
                }
            }
            true
        }
        Err(_) => false,
    }
}

pub fn fmt_hms() -> String {
    let s = run_cmd("date", &["+%H:%M:%S"]);
    let t = s.trim();
    if t.is_empty() { "00:00:00".to_string() } else { t.to_string() }
}

pub fn fmt_stamp() -> String {
    let s = run_cmd("date", &["+%Y-%m-%d %H:%M"]);
    let t = s.trim();
    if t.is_empty() { "now".to_string() } else { t.to_string() }
}

pub fn fmt_dur_compact(s: i64) -> String {
    let secs = if s < 0 { 0 } else { s };
    if secs == 0 {
        "0m".to_string()
    } else if secs < 60 {
        format!("{}s", secs)
    } else {
        format!("{}m", (secs + 30) / 60)
    }
}

pub fn fmt_dc(dc: i32) -> String {
    format!("{}.{}C", dc / 10, (dc % 10).abs())
}

pub fn list_has_pkg(path: &str, pkg: &str) -> bool {
    read_lines(path).iter().any(|l| l == pkg)
}

pub fn list_add_pkg(path: &str, pkg: &str) {
    if pkg.is_empty() || list_has_pkg(path, pkg) {
        return;
    }
    let mut lines = fs::read_to_string(path).unwrap_or_default();
    if !lines.is_empty() && !lines.ends_with('\n') {
        lines.push('\n');
    }
    lines.push_str(pkg);
    lines.push('\n');
    write_atomic(path, &lines);
    chmod_world_readable(path);
}

pub fn list_del_pkg(path: &str, pkg: &str) {
    let Ok(raw) = fs::read_to_string(path) else { return };
    let mut out = String::new();
    for line in raw.lines() {
        if line.trim_end_matches('\r').trim() != pkg {
            out.push_str(line.trim_end_matches('\r'));
            out.push('\n');
        }
    }
    write_atomic(path, &out);
    chmod_world_readable(path);
}

pub fn toast(msg: &str, enabled: bool) {
    if !enabled {
        return;
    }
    let text = format!("{}: {}", BRAND_TITLE, msg);
    let _ = run_cmd_ok(
        "cmd",
        &["activity", "start", "-a", "AxManager.TOAST", "-e", "text", &text],
    );
}

pub fn print_cyber_banner() {
    println!("====================================================");
    println!(" #### ## ## ####  #### ####       #### ## ##  ### ");
    println!("##    ## ## ## ## ##   ## ## \\\\// ##   ## ## ## ##");
    println!("##     ###  ####  ###  ####   ><  ###  ## ## ## ##");
    println!("##      #   ## ## ##   ## #  //\\\\ ##    ###  ## ##");
    println!(" ####   #   ####  #### ## ##      ####   #    ### ");
    println!("====================================================");
    println!(" GT 30 PRO CYBER PRIME v2.3.0 | RUST / MT6897       ");
    println!("====================================================");
}

const B64_CHARS: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

pub fn b64_encode(input: &[u8]) -> String {
    let mut out = String::with_capacity(((input.len() + 2) / 3) * 4);
    for chunk in input.chunks(3) {
        let b0 = chunk[0] as u32;
        let b1 = if chunk.len() > 1 { chunk[1] as u32 } else { 0 };
        let b2 = if chunk.len() > 2 { chunk[2] as u32 } else { 0 };
        let triple = (b0 << 16) | (b1 << 8) | b2;
        out.push(B64_CHARS[((triple >> 18) & 0x3f) as usize] as char);
        out.push(B64_CHARS[((triple >> 12) & 0x3f) as usize] as char);
        if chunk.len() > 1 {
            out.push(B64_CHARS[((triple >> 6) & 0x3f) as usize] as char);
        } else {
            out.push('=');
        }
        if chunk.len() > 2 {
            out.push(B64_CHARS[(triple & 0x3f) as usize] as char);
        } else {
            out.push('=');
        }
    }
    out
}

pub fn b64_decode(input: &str) -> Option<Vec<u8>> {
    let cleaned: Vec<u8> = input
        .bytes()
        .filter(|b| !b.is_ascii_whitespace())
        .collect();
    if cleaned.is_empty() || cleaned.len() % 4 != 0 {
        return None;
    }
    let val = |c: u8| -> Option<u32> {
        match c {
            b'A'..=b'Z' => Some((c - b'A') as u32),
            b'a'..=b'z' => Some((c - b'a' + 26) as u32),
            b'0'..=b'9' => Some((c - b'0' + 52) as u32),
            b'+' => Some(62),
            b'/' => Some(63),
            _ => None,
        }
    };
    let mut out = Vec::with_capacity((cleaned.len() / 4) * 3);
    for chunk in cleaned.chunks(4) {
        let a = val(chunk[0])?;
        let b = val(chunk[1])?;
        let c_pad = chunk[2] == b'=';
        let d_pad = chunk[3] == b'=';
        if c_pad && !d_pad {
            return None;
        }
        let c = if c_pad { 0 } else { val(chunk[2])? };
        let d = if d_pad { 0 } else { val(chunk[3])? };
        let triple = (a << 18) | (b << 12) | (c << 6) | d;
        out.push(((triple >> 16) & 0xff) as u8);
        if !c_pad {
            out.push(((triple >> 8) & 0xff) as u8);
        }
        if !d_pad {
            out.push((triple & 0xff) as u8);
        }
    }
    Some(out)
}
