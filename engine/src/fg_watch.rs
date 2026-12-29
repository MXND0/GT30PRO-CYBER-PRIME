//! Embedded clean-room `ITaskStackListener` event watcher (`app_process` / `fg_watch.dex`).
//! Replaces polling `dumpsys activity activities` when available, with automatic fallback.

use crate::telemetry::fg_pkg;
use crate::util::*;
use std::fs;
use std::io::{BufRead, BufReader};
use std::path::Path;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;

const FG_WATCH_DEX: &[u8] = include_bytes!("../assets/fg_watch.dex");

pub fn ensure_fg_watch_dex() -> bool {
    ensure_dirs();
    let expected = FG_WATCH_DEX.len() as u64;
    let ok = Path::new(FG_WATCH_DEX_PATH).exists()
        && fs::metadata(FG_WATCH_DEX_PATH).map(|m| m.len()).unwrap_or(0) == expected;
    if !ok {
        if fs::write(FG_WATCH_DEX_PATH, FG_WATCH_DEX).is_ok() {
            chmod_world_readable(FG_WATCH_DEX_PATH);
        } else {
            return false;
        }
    }
    true
}

pub fn kill_stale_fg_watch() {
    if let Ok(old) = read_trimmed(FG_WATCH_PID_FILE).parse::<u32>() {
        if pid_alive(old) {
            let _ = run_cmd_ok("kill", &[&old.to_string()]);
        }
    }
    let _ = fs::remove_file(FG_WATCH_PID_FILE);
}

#[derive(Clone)]
pub struct FgWatcher {
    latest: Arc<Mutex<String>>,
    alive: Arc<AtomicBool>,
}

impl FgWatcher {
    pub fn start() -> Self {
        let latest = Arc::new(Mutex::new(String::new()));
        let alive = Arc::new(AtomicBool::new(false));
        let watcher = Self {
            latest: Arc::clone(&latest),
            alive: Arc::clone(&alive),
        };

        if !has_bin("app_process") || !ensure_fg_watch_dex() {
            return watcher;
        }

        kill_stale_fg_watch();

        thread::spawn(move || {
            let mut fail_streak = 0u32;
            loop {
                let mut child = match Command::new("app_process")
                    .env("CLASSPATH", FG_WATCH_DEX_PATH)
                    .args(["/", "CyberFgWatch"])
                    .stdin(Stdio::null())
                    .stdout(Stdio::piped())
                    .stderr(Stdio::null())
                    .spawn()
                {
                    Ok(c) => c,
                    Err(_) => {
                        alive.store(false, Ordering::SeqCst);
                        fail_streak = fail_streak.saturating_add(1);
                        let wait_s = if fail_streak >= 3 { 60 } else { 15 };
                        thread::sleep(Duration::from_secs(wait_s));
                        continue;
                    }
                };

                write_atomic(FG_WATCH_PID_FILE, &format!("{}\n", child.id()));
                chmod_world_readable(FG_WATCH_PID_FILE);

                if let Some(stdout) = child.stdout.take() {
                    let reader = BufReader::new(stdout);
                    for line in reader.lines().map_while(Result::ok) {
                        let t = line.trim();
                        if t == "READY" {
                            alive.store(true, Ordering::SeqCst);
                            fail_streak = 0;
                        } else if let Some(pkg) = t.strip_prefix("FG:") {
                            let pkg = pkg.trim();
                            if is_valid_pkg(pkg) {
                                if let Ok(mut guard) = latest.lock() {
                                    *guard = pkg.to_string();
                                }
                                alive.store(true, Ordering::SeqCst);
                            }
                        }
                    }
                }

                let _ = child.wait();
                alive.store(false, Ordering::SeqCst);
                let _ = fs::remove_file(FG_WATCH_PID_FILE);
                fail_streak = fail_streak.saturating_add(1);
                let wait_s = if fail_streak >= 5 { 60 } else { 10 };
                thread::sleep(Duration::from_secs(wait_s));
            }
        });

        watcher
    }

    pub fn is_alive(&self) -> bool {
        self.alive.load(Ordering::SeqCst)
    }

    /// Returns the live foreground package via ITaskStackListener (O(1) memory read),
    /// falling back to `dumpsys activity activities` if the helper isn't active yet.
    pub fn current_fg(&self) -> String {
        if self.is_alive() {
            if let Ok(guard) = self.latest.lock() {
                if !guard.is_empty() {
                    return guard.clone();
                }
            }
        }
        fg_pkg()
    }
}
