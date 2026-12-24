//! Smart notification handoff between the Rust daemon (shell_cmd) and the Cyber Prime app.
//! Modes: AUTO (App if alive -> silent native channel, else Shell) | APP | SHELL | BOTH | OFF

use crate::config::Config;
use crate::state::SystemState;
use crate::telemetry::Telemetry;
use crate::thermal::trigger_pretty;
use crate::util::*;

pub fn is_app_alive() -> bool {
    let raw = read_trimmed(APP_HEARTBEAT_FILE);
    let Ok(ts) = raw.parse::<i64>() else { return false };
    let now = now_epoch();
    now >= ts && (now - ts) <= 45
}

pub fn should_post_shell(cfg: &Config, app_alive: bool) -> bool {
    if !cfg.enable_notifications || cfg.hud_mode == "OFF" {
        return false;
    }
    match cfg.notif_src.as_str() {
        "OFF" | "APP" => false,
        "SHELL" | "BOTH" => true,
        _ => !app_alive, // AUTO: mute shell when Cyber Prime app is handling notifications
    }
}

pub fn notify_shell(tag: &str, title: &str, body: &str) {
    if has_bin("su") {
        let escaped_body = body.replace('"', "\\\"");
        let cmdline = format!(
            "cmd notification post -S bigtext -t '{}' '{}' \"{}\"",
            title.replace('\'', ""),
            tag,
            escaped_body
        );
        let _ = run_cmd_ok("su", &["-lp", "2000", "-c", &cmdline]);
    } else {
        let _ = run_cmd_ok(
            "cmd",
            &["notification", "post", "-S", "bigtext", "-t", title, tag, body],
        );
    }
}

pub fn cancel_notif_tag(tag: &str) {
    if has_bin("su") {
        let cmdline = format!("cmd notification cancel {}", tag);
        let _ = run_cmd_ok("su", &["-lp", "2000", "-c", &cmdline]);
    } else {
        let _ = run_cmd_ok("cmd", &["notification", "cancel", tag]);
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
    app_alive: bool,
) {
    if game_pkg.is_empty() || !should_post_shell(cfg, app_alive) {
        if app_alive && cfg.notif_src == "AUTO" {
            cancel_live_hud();
        }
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

    let xos_cap_part = if t.xos_rr_cap { " [XOS-RR-CAP]" } else { "" };
    let boost_part = if st.eff_cpu_boost { " [BOOST]" } else { "" };
    let ts_tag = if ts.src == "GAME" { " | TS:Juego" } else { "" };
    let fps_part = if t.live_fps > 0 { format!(" | {}fps", t.live_fps) } else { String::new() };
    let rr_part = if st.eff_rr != "off" {
        format!(" | Hz:{}(Set)", st.eff_rr)
    } else if t.live_sf_hz > 0 {
        format!(" | Hz:{}", t.live_sf_hz)
    } else {
        String::new()
    };
    let uncap_part = if st.eff_uncap { " | Uncap" } else { "" };
    let pwr_w_part = if t.pwr_w_str != "--" { format!(" {}", t.pwr_w_str) } else { String::new() };

    let title = format!("CYBER PRIME v{} - {}", MODULE_VER, game_label);
    let body = format!(
        "{}{}{}{} [{}/{}] | SoC:{} GPU:{}\nSkin:{} Bat:{} | HAL:{} Mali:{}\nUI-CPU:{}%{}{}{}{} | {}m | {} {}%{}",
        active_mode,
        trig_part,
        xos_cap_part,
        boost_part,
        cfg.control_mode,
        game_class,
        fmt_dc(t.soc_dc),
        fmt_dc(t.gpu_dc),
        fmt_dc(t.skin_dc),
        fmt_dc(t.bat_temp_dc),
        t.hal_tag(),
        t.mali_throttle,
        st.current_hwui,
        fps_part,
        rr_part,
        ts_tag,
        uncap_part,
        elapsed_m,
        t.pwr_mode,
        t.bat_level,
        pwr_w_part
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
                        "{} | {}{}{} {} | SoC:{} | UI:{}%{} | {}m",
                        game_label, active_mode, trig_part, xos_cap_part, fps_part,
                        fmt_dc(t.soc_dc), st.current_hwui, pwr_w_part, elapsed_m
                    ),
                    cfg.enable_notifications,
                );
            }
        }
        _ => {}
    }
}
