//! Multi-source game discovery (XArena game_space_* + CATEGORY_GAME + extra + custom + SD) & labels.

use crate::config::{load_labels, save_label, GameRule};
use crate::util::*;
use std::collections::BTreeSet;
use std::fs;

pub fn auto_classify(pkg: &str) -> &'static str {
    let lc = pkg.to_ascii_lowercase();
    for kw in [
        "winlator", "gamenative", "egggame", "armsx", "aethersx", "nethersx", "ppsspp",
        "duckstation", "dolphin", "citra", "yuzu", "eden", "retroarch", "lime3ds", "halo",
        "xenoverse.pc", "exagear", "mobox", "horizon", "layla",
    ] {
        if lc.contains(kw) {
            return "EMU";
        }
    }
    for kw in [
        "genshin", "yuanshen", "hkrpg", "wuthering", "mingchao", "hotta", "carx",
        "blackdesert", "diablo", "ark", "zenless", "nap", "realracing", "crysis",
    ] {
        if lc.contains(kw) {
            return "HEAVY";
        }
    }
    "COMP"
}

pub fn effective_class(pkg: &str) -> String {
    let r = GameRule::load_for(pkg);
    if r.cls == "AUTO" {
        auto_classify(pkg).to_string()
    } else {
        r.cls
    }
}

pub fn known_label(pkg: &str) -> Option<&'static str> {
    Some(match pkg {
        "com.netease.newspike" => "Blood Strike",
        "com.activision.callofduty.shooter" => "Call of Duty Mobile",
        "com.activision.callofduty.warzone" => "COD Warzone Mobile",
        "com.garena.game.codm" => "COD Mobile Garena",
        "com.garena.game.df" => "Delta Force",
        "com.tencent.tmgp.dfjs" => "Delta Force CN",
        "com.tencent.ig" | "com.tencent.igce" | "com.vng.pubgmobile" | "com.rekoo.pubgm" => "PUBG Mobile",
        "com.pubg.imobile" => "BGMI",
        "com.pubg.krmobile" => "PUBG Mobile KR",
        "com.pubg.newstate" => "NEW STATE Mobile",
        "com.tencent.tmgp.pubgmhd" => "Game for Peace",
        "com.dts.freefireth" => "Free Fire",
        "com.dts.freefiremax" => "Free Fire MAX",
        "com.farlightgames.igame.gp" | "com.miraclegames.farlight84" => "Farlight 84",
        "com.axlebolt.standoff2" => "Standoff 2",
        "com.criticalforceentertainment.criticalops" => "Critical Ops",
        "com.epicgames.fortnite" => "Fortnite",
        "com.proximabeta.mf.uamo" => "Arena Breakout",
        "com.madfingergames.deadtrigger2" => "Dead Trigger 2",
        "gg.oneupgames.ggclient" => "Urban Heat",
        "com.racas.black" => "BLACK Android",
        "com.mobile.legends" | "com.mobilelegends.hwag" => "Mobile Legends",
        "com.riotgames.league.wildrift" => "LoL Wild Rift",
        "com.levelinfinite.sgameGlobal" => "Honor of Kings",
        "com.tencent.tmgp.sgame" => "Honor of Kings CN",
        "com.garena.game.kgid" | "com.garena.game.kgvn" | "com.garena.game.kgtw" | "com.garena.game.kgth" => "Arena of Valor",
        "com.supercell.brawlstars" => "Brawl Stars",
        "com.supercell.clashroyale" => "Clash Royale",
        "com.supercell.clashofclans" => "Clash of Clans",
        "com.miHoYo.GenshinImpact" | "com.miHoYo.Yuanshen" => "Genshin Impact",
        "com.HoYoverse.hkrpgoversea" | "com.miHoYo.hkrpg" => "Honkai Star Rail",
        "com.HoYoverse.Nap" => "Zenless Zone Zero",
        "com.kurogame.wutheringwaves.global" | "com.kurogame.mingchao" => "Wuthering Waves",
        "com.kurogame.haru" => "Punishing Gray Raven",
        "com.levelinfinite.hotta.gp" => "Tower of Fantasy",
        "com.pearlabyss.blackdesertm" => "Black Desert Mobile",
        "com.blizzard.diablo.immortal" => "Diablo Immortal",
        "com.proximabeta.nikke" => "GODDESS OF VICTORY NIKKE",
        "com.kakaogames.gdts" => "Guardian Tales",
        "com.pantheraplay.soulhuntresspremium" => "Soul Huntress RPG",
        "com.crysis2.medition" => "Crysis 2",
        "com.carxtech.sr" => "CarX Street",
        "com.carxtech.carxdr2" => "CarX Drift Racing 2",
        "com.ea.gp.needforspeednolimits" => "NFS No Limits",
        "com.ea.gp.realracing3" => "Real Racing 3",
        "com.gameloft.android.ANMP.GloftA9" => "Asphalt Legends Unite",
        "com.gameloft.android.ANMP.GloftGLCL" => "Gameloft Classics",
        "com.rockstargames.gtasa" => "GTA San Andreas",
        "com.rockstargames.gtavc" => "GTA Vice City",
        "com.rockstargames.gta3" => "GTA III",
        "com.mojang.minecraftpe" => "Minecraft",
        "com.roblox.client" => "Roblox",
        "com.konami.eFootball" => "eFootball",
        "com.ea.gp.fifamobile" => "EA SPORTS FC Mobile",
        "com.firsttouchgames.dls3" | "com.firsttouchgames.dls7" => "Dream League Soccer",
        "com.studiowildcard.wardrumstudios.ark" => "ARK Survival",
        "app.gamenative" => "GameNative",
        "com.winlator" | "com.winlator.vanilla" | "com.winlator.mali" => "Winlator",
        "com.xiaoji.egggame" => "Egg NS",
        "com.armsx2" | "com.nanodata.armsx" => "ARMSX2",
        "xyz.aethersx2.android" => "AetherSX2",
        "com.github.stenzek.duckstation" => "DuckStation",
        "org.ppsspp.ppsspp" => "PPSSPP",
        "org.ppsspp.ppssppgold" => "PPSSPP Gold",
        "org.dolphinemu.dolphinemu" => "Dolphin Emulator",
        "org.citra.citra_emu" => "Citra",
        "com.retroarch" | "com.retroarch.aarch64" => "RetroArch",
        "io.github.lime3ds.android" => "Lime3DS",
        "org.yuzu.yuzu_emu" => "Yuzu",
        "dev.eden.eden_emulator" => "Eden Emulator",
        "com.rfandango.haku_x" | "com.rfandango.haku_x.debug" => "hakuX Xbox",
        "com.brunosousaf.xenoverse.pc" => "DB Xenoverse PC",
        "com.halo.decomp" => "Halo Combat Evolved",
        "com.halo2.edition.debug" => "Halo 2",
        "com.xport.halo3" => "Halo 3",
        "com.layla" => "Layla",
        _ => return None,
    })
}

pub fn resolve_label(pkg: &str) -> String {
    if pkg.is_empty() || pkg == "none" {
        return "none".into();
    }
    let labels = load_labels();
    if let Some(l) = labels.get(pkg) {
        return l.clone();
    }
    if let Some(l) = known_label(pkg) {
        return l.to_string();
    }
    let dump = run_cmd("dumpsys", &["package", pkg]);
    for line in dump.lines() {
        if let Some(pos) = line.find("nonLocalizedLabel=") {
            let mut s = &line[pos + 18..];
            for end in [" icon=", " logo=", " banner=", " dataDir="] {
                if let Some(ep) = s.find(end) {
                    s = &s[..ep];
                }
            }
            let s = s.trim();
            if !s.is_empty() && s != "null" {
                save_label(pkg, s);
                return s.to_string();
            }
        }
    }
    fallback_label(pkg)
}

fn fallback_label(pkg: &str) -> String {
    let parts: Vec<&str> = pkg.split('.').collect();
    let skip = [
        "android", "gp", "global", "oversea", "vanilla", "debug", "release", "shooter",
        "client", "mobile", "pc", "th", "max", "hwag", "eu", "us", "jp", "kr", "tw",
        "vn", "id", "vnggames", "game", "app", "games",
    ];
    let mut idx = parts.len();
    while idx > 1 {
        let seg = parts[idx - 1].to_ascii_lowercase();
        if skip.contains(&seg.as_str()) {
            idx -= 1;
        } else {
            break;
        }
    }
    let w = parts.get(idx.saturating_sub(1)).copied().unwrap_or(pkg).replace('_', " ");
    let mut chars = w.chars();
    match chars.next() {
        Some(c) => format!("{}{}", c.to_ascii_uppercase(), chars.as_str()),
        None => pkg.to_string(),
    }
}

pub fn user_packages() -> BTreeSet<String> {
    let out = run_cmd("pm", &["list", "packages", "-3"]);
    out.lines()
        .filter_map(|l| l.trim().strip_prefix("package:"))
        .filter(|p| is_valid_pkg(p))
        .map(|s| s.to_string())
        .collect()
}

pub fn discover_games_all() -> (usize, usize) {
    ensure_dirs();
    let user = user_packages();
    let mut xarena = BTreeSet::new();
    let mut raw = BTreeSet::new();

    if !user.is_empty() {
        let g = run_cmd("settings", &["list", "global"]);
        let s = run_cmd("settings", &["list", "system"]);
        let sec = run_cmd("settings", &["list", "secure"]);
        for line in g.lines() {
            if let Some(rest) = line.strip_prefix("game_space_") {
                if let Some((pkg, val)) = rest.split_once('=') {
                    if val.trim().starts_with('1') && is_valid_pkg(pkg) && user.contains(pkg) {
                        xarena.insert(pkg.to_string());
                    }
                }
            }
        }
        for blob in [g, s, sec] {
            for line in blob.lines() {
                let lc = line.to_ascii_lowercase();
                if ["xarena", "game_mode", "tran_game", "game_list", "game_boost", "game_app", "gameturbo", "game_pkg", "esport"]
                    .iter()
                    .any(|kw| lc.contains(kw))
                {
                    for tok in line.split([',', ';', ':', '|', '[', ']', '{', '}', '(', ')', '"', '\'', '=', ' ']) {
                        let p = tok.strip_prefix("game_space_").unwrap_or(tok);
                        if is_valid_pkg(p) && user.contains(p) {
                            xarena.insert(p.to_string());
                        }
                    }
                }
            }
        }
    }

    let xa_txt: String = xarena.iter().map(|p| format!("{}\n", p)).collect();
    write_atomic(GAMES_XARENA, &xa_txt);
    chmod_world_readable(GAMES_XARENA);
    raw.extend(xarena.iter().cloned());

    // CATEGORY_GAME / IS_GAME from dumpsys package packages
    let dump = run_cmd("dumpsys", &["package", "packages"]);
    let mut cur_pkg = String::new();
    for line in dump.lines() {
        let t = line.trim();
        if let Some(rest) = t.strip_prefix("Package [") {
            if let Some(end) = rest.find(']') {
                cur_pkg = rest[..end].to_string();
            }
        } else if !cur_pkg.is_empty() && (t.contains("category=0") || t.contains("IS_GAME")) {
            let valid_cat = t.contains("IS_GAME")
                || t.contains("category=0 ")
                || t.contains("category=0,")
                || t.contains("category=0}")
                || t.ends_with("category=0");
            if valid_cat && is_valid_pkg(&cur_pkg) {
                raw.insert(cur_pkg.clone());
                cur_pkg.clear();
            }
        }
    }

    for p in read_lines(GAMES_EXTRA) {
        if is_valid_pkg(&p) && user.contains(&p) {
            raw.insert(p);
        }
    }
    for p in read_lines(GAMES_CUSTOM) {
        if is_valid_pkg(&p) {
            raw.insert(p);
        }
    }
    for p in read_lines(USER_SD_GAMES) {
        if is_valid_pkg(&p) {
            raw.insert(p);
        }
    }

    let auto_txt: String = raw.iter().map(|p| format!("{}\n", p)).collect();
    write_atomic(GAMES_AUTO, &auto_txt);
    chmod_world_readable(GAMES_AUTO);

    let excl: BTreeSet<String> = read_lines(GAMES_EXCLUDE).into_iter().collect();
    let active: Vec<String> = raw.into_iter().filter(|p| !excl.contains(p)).collect();
    let active_txt: String = active.iter().map(|p| format!("{}\n", p)).collect();
    write_atomic(GAMES_ACTIVE, &active_txt);
    chmod_world_readable(GAMES_ACTIVE);

    (active.len(), xarena.len())
}

pub fn count_active_games() -> usize {
    read_lines(GAMES_ACTIVE).len()
}

pub fn count_xarena_games() -> usize {
    read_lines(GAMES_XARENA).len()
}

pub fn is_active_game(pkg: &str) -> bool {
    !pkg.is_empty() && list_has_pkg(GAMES_ACTIVE, pkg)
}

pub fn count_lines_in_file(path: &str) -> usize {
    fs::read_to_string(path)
        .map(|s| s.lines().filter(|l| !l.trim().is_empty() && !l.starts_with('#')).count())
        .unwrap_or(0)
}
