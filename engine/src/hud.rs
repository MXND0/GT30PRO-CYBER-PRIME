//! Shell HUD notifications with embedded custom Cyber Prime icons (Android 16 snooze fix).
//! Companion app IPC removed in v2.1.0 to eliminate wasted `am broadcast` forks.

use crate::config::Config;
use crate::state::SystemState;
use crate::telemetry::Telemetry;
use crate::thermal::trigger_pretty;
use crate::util::*;
use std::fs;
use std::path::Path;

// Embedded PNG icons matching app/res/drawable/ic_cyber.xml (keeps module ZIP at exact 11 files)
const ICON_SMALL_PNG: &[u8] = include_bytes!("../assets/notif_small.png");
const ICON_LARGE_PNG: &[u8] = include_bytes!("../assets/notif_large.png");

pub fn ensure_notif_icons() {
    ensure_dirs();
    if !Path::new(NOTIF_ICON_SMALL).exists()
        || fs::metadata(NOTIF_ICON_SMALL).map(|m| m.len()).unwrap_or(0) != ICON_SMALL_PNG.len() as u64
    {
        if fs::write(NOTIF_ICON_SMALL, ICON_SMALL_PNG).is_ok() {
            chmod_world_readable(NOTIF_ICON_SMALL);
        }
    }
    if !Path::new(NOTIF_ICON_LARGE).exists()
        || fs::metadata(NOTIF_ICON_LARGE).map(|m| m.len()).unwrap_or(0) != ICON_LARGE_PNG.len() as u64
    {
        if fs::write(NOTIF_ICON_LARGE, ICON_LARGE_PNG).is_ok() {
            chmod_world_readable(NOTIF_ICON_LARGE);
        }
    }
}

pub fn should_post_shell(cfg: &Config) -> bool {
    if !cfg.enable_notifications || cfg.hud_mode == "OFF" {
        return false;
    }
    cfg.notif_src != "OFF"
}

pub fn notify_shell(tag: &str, title: &str, body: &str) {
    ensure_notif_icons();
    let key = format!("0|com.android.shell|2020|{}|2000", tag);
    let small_uri = format!("file://{}", NOTIF_ICON_SMALL);
    let large_uri = format!("file://{}", NOTIF_ICON_LARGE);
    let has_small = Path::new(NOTIF_ICON_SMALL).exists();
    let has_large = Path::new(NOTIF_ICON_LARGE).exists();

    if has_bin("su") {
        let escaped_body = body.replace('"', "\\\"");
        let icon_flags = if has_small && has_large {
            format!(" -i '{}' -I '{}'", small_uri, large_uri)
        } else {
            String::new()
        };
        let cmdline = format!(
            "cmd notification unsnooze '{}' >/dev/null 2>&1; cmd notification post -S bigtext{} -t '{}' '{}' \"{}\"",
            key,
            icon_flags,
            title.replace('\'', ""),
            tag,
            escaped_body
        );
        let _ = run_cmd_ok("su", &["-lp", "2000", "-c", &cmdline]);
    } else {
        // Ensure previously snoozed live tag is re-shown on Android 16 (where `cancel` was removed)
        let _ = run_cmd_ok("cmd", &["notification", "unsnooze", &key]);
        let mut args: Vec<&str> = vec!["notification", "post", "-S", "bigtext"];
        if has_small {
            args.push("-i");
            args.push(&small_uri);
        }
        if has_large {
            args.push("-I");
            args.push(&large_uri);
        }
        args.push("-t");
        args.push(title);
        args.push(tag);
        args.push(body);
        let _ = run_cmd_ok("cmd", &args);
    }
}

pub fn cancel_notif_tag(tag: &str) {
    let key = format!("0|com.android.shell|2020|{}|2000", tag);
    if has_bin("su") {
        let cmdline = format!(
            "cmd notification cancel '{}' >/dev/null 2>&1 || cmd notification snooze --for 86400000 '{}' >/dev/null 2>&1",
            tag, key
        );
        let _ = run_cmd_ok("su", &["-lp", "2000", "-c", &cmdline]);
    } else {
        // Android 16 removed `cmd notification cancel`; snoozing 24h cleanly dismisses the shell tag
        let _ = run_cmd_ok("cmd", &["notification", "snooze", "--for", "86400000", &key]);
    }
}

pub fn cancel_live_hud() {
    cancel_notif_tag(NOTIF_TAG_LIVE);
    if has_bin("termux-notification-remove") {
        let _ = run_cmd_ok("termux-notification-remove", &[TERMUX_NOTIF_ID]);
    }
}

pub fn post_live_game_hud(
    reason: &str,
    cfg: &Config,
    st: &SystemState,
    t: &Telemetry,
    active_mode: &str,
    game_pkg: &str,
    game_label: &str,
    game_class: &str,
    last_trig: &str,
    elapsed_m: i64,
) {
    if game_pkg.is_empty() || !should_post_shell(cfg) {
        return;
    }

    let ts = cfg.resolve_ts(game_pkg);
    let trig_part = if active_mode == "THERMAL_SAFE" {
        let tp = trigger_pretty(last_trig);
        if tp != "NONE" {
            format!(" [Por:{}]", tp)
        } else {
            String::new()
        }
    } else {
        String::new()
    };

    let xos_cap_part = if t.xos_rr_cap { " [XOS-CAP]" } else { "" };
    let boost_part = if st.eff_cpu_boost { " [BOOST]" } else { "" };
    let ts_tag = if ts.src == "GAME" {
        " | TS:Juego".to_string()
    } else {
        format!(" | TS:{}", ts.sens)
    };
    let fps_str = if t.live_fps > 0 {
        format!("{} FPS", t.live_fps)
    } else {
        "-- FPS".to_string()
    };
    let p95_str = if t.frame_p95_ms > 0.0 {
        format!(" (P95 {:.1}ms · Jank {:.1}%)", t.frame_p95_ms, t.jank_pct)
    } else {
        String::new()
    };
    let rr_part = if st.eff_rr != "off" {
        format!("Hz:{}(Set)", st.eff_rr)
    } else if t.live_sf_hz > 0 {
        format!("Hz:{}", t.live_sf_hz)
    } else {
        "Hz:--".to_string()
    };
    let uncap_part = if st.eff_uncap { " | Uncap" } else { "" };
    let pwr_w_part = if t.pwr_w_str != "--" {
        format!(" {}", t.pwr_w_str)
    } else {
        String::new()
    };

    let title = format!(
        "{} · {}{}{}{} [{}/{}]",
        game_label,
        active_mode,
        trig_part,
        xos_cap_part,
        boost_part,
        cfg.control_mode,
        game_class
    );
    let body = format!(
        "{}{} | {} | UI-CPU:{}%{}\nSoC {} · GPU {} · Skin {} · Bat {} | HAL:{} · Mali:{}\nCPU L:{} B:{} P:{} MHz | {} {}%{}{} | {}m",
        fps_str,
        p95_str,
        rr_part,
        st.current_hwui,
        uncap_part,
        fmt_dc(t.soc_dc),
        fmt_dc(t.gpu_dc),
        fmt_dc(t.skin_dc),
        fmt_dc(t.bat_temp_dc),
        t.hal_tag(),
        t.mali_throttle,
        t.cpu_l_mhz,
        t.cpu_b_mhz,
        t.cpu_p_mhz,
        t.pwr_mode,
        t.bat_level,
        pwr_w_part,
        ts_tag,
        elapsed_m
    );

    if has_bin("termux-notification") {
        let _ = run_cmd_ok(
            "termux-notification",
            &[
                "--id", TERMUX_NOTIF_ID,
                "--ongoing",
                "--alert-once",
                "--priority", "low",
                "--title", &title,
                "--content", &body,
            ],
        );
        return;
    }

    match cfg.hud_mode.as_str() {
        "EVENT" => {
            if reason == "event" {
                notify_shell(NOTIF_TAG_LIVE, &title, &body);
            }
        }
        "HUD_60S" => notify_shell(NOTIF_TAG_LIVE, &title, &body),
        "TOAST_60S" => {
            if reason == "event" {
                notify_shell(NOTIF_TAG_LIVE, &title, &body);
            } else {
                toast(
                    &format!(
                        "{} | {}{}{} | {} | SoC:{} | UI:{}%{} | {}m",
                        game_label, active_mode, trig_part, xos_cap_part, fps_str,
                        fmt_dc(t.soc_dc), st.current_hwui, pwr_w_part, elapsed_m
                    ),
                    cfg.enable_notifications,
                );
            }
        }
        _ => {}
    }
}
