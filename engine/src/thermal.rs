//! Calibrated MT6897 ThermalHAL AIDL 3 state machine (EMERG_* > LOW_BAT, GPU hysteresis,
//! anti-spike 24s, and MANUAL anti-bounce cooldown 180s + cooling margin).

use crate::config::{Config, EffTsParams};
use crate::telemetry::Telemetry;
use crate::util::now_epoch;

pub fn trigger_pretty(code: &str) -> &'static str {
    match code {
        "BAT" => "TempBat",
        "SKIN" => "Skin",
        "SOC" => "SoC",
        "GPU" => "GPU",
        "MALI" => "Mali",
        "HAL_MOD" => "HAL-Mod",
        "HAL_SEV" => "HAL-Sev",
        "LOW_BAT" => "BatBaja",
        "EMERG_BAT" => "EmergBat",
        "EMERG_SKIN" => "EmergSkin",
        "EMERG_SOC" => "EmergSoC",
        "MANUAL" => "Manual",
        "COOLING" => "Enfriando",
        _ => "NONE",
    }
}

pub struct ThermalEngine {
    pub sust_streak: i32,
    pub guard_streak: i32,
    pub last_trigger: String,
    pub prev_soc_dc: i32,
    pub emerg_until_ts: i64,
}

impl ThermalEngine {
    pub fn new() -> Self {
        Self {
            sust_streak: 0,
            guard_streak: 0,
            last_trigger: "NONE".into(),
            prev_soc_dc: 0,
            emerg_until_ts: 0,
        }
    }

    pub fn reset(&mut self) {
        self.sust_streak = 0;
        self.guard_streak = 0;
        self.last_trigger = "NONE".into();
        self.prev_soc_dc = 0;
        self.emerg_until_ts = 0;
    }

    pub fn compute_target(
        &mut self,
        cfg: &Config,
        ts: &EffTsParams,
        t: &Telemetry,
        game_class: &str,
        active_mode: &str,
        oneshot: bool,
    ) -> String {
        let prev_trig = self.last_trigger.clone();
        self.last_trigger = "NONE".into();
        if t.soc_dc > 0 {
            self.prev_soc_dc = t.soc_dc;
        }

        if cfg.control_mode == "MANUAL" {
            if cfg.enable_thermal_guard {
                let now = now_epoch();
                let emerg_trig = if t.bat_temp_dc >= 450 {
                    Some("EMERG_BAT")
                } else if t.skin_dc >= 510 {
                    Some("EMERG_SKIN")
                } else if t.soc_dc >= 1000 {
                    Some("EMERG_SOC")
                } else if t.hal_chassis_stat >= 3 {
                    Some("HAL_SEV")
                } else {
                    None
                };

                if let Some(code) = emerg_trig {
                    self.last_trigger = code.into();
                    self.emerg_until_ts = now + 180;
                    return "THERMAL_SAFE".into();
                }

                // Anti-bounce hysteresis: hold THERMAL_SAFE for >= 180s AND until cooled well below emerg limits
                if self.emerg_until_ts > 0 {
                    let cooled = (t.bat_temp_dc == 0 || t.bat_temp_dc <= 420)
                        && (t.skin_dc == 0 || t.skin_dc <= 475)
                        && (t.soc_dc == 0 || t.soc_dc <= 940)
                        && t.hal_chassis_stat < 2;
                    if now < self.emerg_until_ts || !cooled {
                        self.last_trigger = if !prev_trig.is_empty() && prev_trig != "NONE" {
                            prev_trig
                        } else {
                            "COOLING".into()
                        };
                        return "THERMAL_SAFE".into();
                    }
                    self.emerg_until_ts = 0;
                }
            } else {
                self.emerg_until_ts = 0;
            }
            if cfg.profile_mode == "THERMAL_SAFE" {
                self.last_trigger = "MANUAL".into();
            }
            return cfg.profile_mode.clone();
        }
        self.emerg_until_ts = 0;

        // Base ESPORTS -> SUSTAINED thresholds (COMP, on BAT)
        let (mut t_sust_bat, mut t_rec_esp_bat) = (395, 380);
        let (mut t_sust_skin, mut t_rec_esp_skin) = (430, 410);
        let (mut t_sust_soc, mut t_rec_esp_soc) = (890, 830);
        let (mut t_sust_gpu, mut t_rec_esp_gpu) = (890, 830);
        let m_sust = 2;

        // Base THERMAL_SAFE thresholds by effective sensitivity
        let (mut tg_bat, mut trg_bat, mut tg_skin, mut trg_skin, mut tg_soc, mut trg_soc, mut tg_gpu, mut trg_gpu, m_guard) =
            match ts.sens.as_str() {
                "CONSERVADOR" => (415, 395, 460, 435, 950, 880, 950, 880, 5),
                "GAMING" => (435, 415, 490, 460, 990, 920, 990, 920, 8),
                _ => (425, 405, 475, 445, 970, 900, 970, 900, 6),
            };

        if game_class == "HEAVY" || game_class == "EMU" {
            t_sust_bat -= 5; t_rec_esp_bat -= 5;
            t_sust_skin -= 10; t_rec_esp_skin -= 10;
            t_sust_soc -= 20; t_rec_esp_soc -= 20;
            t_sust_gpu -= 20; t_rec_esp_gpu -= 20;
            tg_bat -= 5; trg_bat -= 5;
            tg_skin -= 10; trg_skin -= 10;
            tg_soc -= 20; trg_soc -= 20;
            tg_gpu -= 20; trg_gpu -= 20;
        }

        if t.pwr_mode == "BYPASS" || t.pwr_mode == "AC" {
            t_sust_bat += 10; t_rec_esp_bat += 10;
            t_sust_skin += 10; t_rec_esp_skin += 10;
            t_sust_soc += 20; t_rec_esp_soc += 20;
            t_sust_gpu += 20; t_rec_esp_gpu += 20;
            tg_bat += 10; trg_bat += 10;
            tg_skin += 10; trg_skin += 10;
            tg_soc += 20; trg_soc += 20;
            tg_gpu += 20; trg_gpu += 20;
        }

        // Priority 1A: Hard thermal emergencies ALWAYS override LOW_BAT
        if cfg.enable_thermal_guard {
            if t.bat_temp_dc >= 450 {
                self.last_trigger = "EMERG_BAT".into();
                self.guard_streak = 2;
                return "THERMAL_SAFE".into();
            } else if t.skin_dc >= 510 {
                self.last_trigger = "EMERG_SKIN".into();
                self.guard_streak = 2;
                return "THERMAL_SAFE".into();
            } else if t.soc_dc >= 1000 {
                self.last_trigger = "EMERG_SOC".into();
                self.guard_streak = 2;
                return "THERMAL_SAFE".into();
            } else if t.hal_chassis_stat >= 2 {
                self.last_trigger = "HAL_MOD".into();
                self.guard_streak = 2;
                return "THERMAL_SAFE".into();
            }
        }

        // Priority 1B: Critical battery without charger
        if t.pwr_mode == "BAT" && t.bat_level <= 15 {
            self.last_trigger = "LOW_BAT".into();
            return "THERMAL_SAFE".into();
        }

        if cfg.enable_thermal_guard {
            if t.bat_temp_dc >= tg_bat {
                self.last_trigger = "BAT".into();
                self.guard_streak = 2;
                return "THERMAL_SAFE".into();
            } else if t.skin_dc > 0 && t.skin_dc >= tg_skin {
                self.last_trigger = "SKIN".into();
                self.guard_streak = 2;
                return "THERMAL_SAFE".into();
            } else if t.mali_throttle >= m_guard {
                self.last_trigger = "MALI".into();
                self.guard_streak = 2;
                return "THERMAL_SAFE".into();
            }

            // Sustained silicon heat (2 ticks = ~24s)
            let (soc_hot, trig_si) = if t.soc_dc > 0 && t.soc_dc >= tg_soc {
                (true, "SOC")
            } else if t.gpu_dc > 0 && t.gpu_dc >= tg_gpu {
                (true, "GPU")
            } else {
                (false, "SOC")
            };
            if soc_hot {
                self.guard_streak += 1;
                if self.guard_streak >= 2 || oneshot || active_mode == "THERMAL_SAFE" {
                    self.last_trigger = trig_si.into();
                    return "THERMAL_SAFE".into();
                }
            } else {
                self.guard_streak = 0;
            }

            // Hysteresis while in THERMAL_SAFE (includes GPU)
            if active_mode == "THERMAL_SAFE" {
                let stay = t.bat_temp_dc > trg_bat
                    || (t.skin_dc > 0 && t.skin_dc > trg_skin)
                    || (t.soc_dc > 0 && t.soc_dc > trg_soc)
                    || (t.gpu_dc > 0 && t.gpu_dc > trg_gpu)
                    || t.mali_throttle >= m_guard
                    || t.hal_chassis_stat >= 2;
                if stay {
                    self.last_trigger = if !prev_trig.is_empty() && prev_trig != "NONE" {
                        prev_trig
                    } else {
                        "COOLING".into()
                    };
                    return "THERMAL_SAFE".into();
                } else {
                    self.sust_streak = 2;
                    return "SUSTAINED".into();
                }
            }

            // ESPORTS -> SUSTAINED (24s anti-spike persistence)
            let sust_fast = t.bat_temp_dc >= t_sust_bat + 10 || t.hal_chassis_stat >= 1;
            let sust_hit = sust_fast
                || t.bat_temp_dc >= t_sust_bat
                || (t.skin_dc > 0 && t.skin_dc >= t_sust_skin)
                || (t.soc_dc > 0 && t.soc_dc >= t_sust_soc)
                || (t.gpu_dc > 0 && t.gpu_dc >= t_sust_gpu)
                || t.mali_throttle >= m_sust;

            if sust_hit {
                self.sust_streak += 1;
                if sust_fast || self.sust_streak >= 2 || oneshot || active_mode == "SUSTAINED" {
                    return "SUSTAINED".into();
                }
            } else {
                self.sust_streak = 0;
            }

            // Hysteresis while in SUSTAINED -> back to ESPORTS
            if active_mode == "SUSTAINED" {
                let stay = t.bat_temp_dc > t_rec_esp_bat
                    || (t.skin_dc > 0 && t.skin_dc > t_rec_esp_skin)
                    || (t.soc_dc > 0 && t.soc_dc > t_rec_esp_soc)
                    || (t.gpu_dc > 0 && t.gpu_dc > t_rec_esp_gpu)
                    || t.mali_throttle > 0
                    || t.hal_chassis_stat > 0;
                if stay {
                    return "SUSTAINED".into();
                }
            }
        }

        "ESPORTS".into()
    }
}
