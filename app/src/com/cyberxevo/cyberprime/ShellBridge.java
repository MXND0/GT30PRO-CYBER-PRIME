package com.cyberxevo.cyberprime;

import android.content.Context;
import org.json.JSONObject;
import android.util.Log;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.FileReader;
import java.nio.charset.StandardCharsets;

/**
 * SELinux-safe IPC bridge between Cyber Prime app and cyber_prime_d (Rust engine).
 *
 * Uses the app's own external files dir (/storage/emulated/0/Android/data/com.cyberxevo.cyberprime/files/):
 *  - state.json   (mirrored by cyber_prime_d, readable directly with zero extra permissions)
 *  - app_alive.ts (heartbeat written by Cyber Prime every 15s to silence shell_cmd duplicates)
 *  - cmd.txt      (allowlisted control command queue polled by cyber_prime_d every ~2s)
 *
 * Falls back to reading /data/local/tmp/cyber_prime/state.json when accessible (e.g. rooted setups).
 */
public final class ShellBridge {
    public static final String FALLBACK_STATE_JSON = "/data/local/tmp/cyber_prime/state.json";
    private static final String FILE_STATE = "state.json";
    private static final String FILE_HEARTBEAT = "app_alive.ts";
    private static final String FILE_CMD = "cmd.txt";

    public static final class StateData {
        public boolean online = false;
        public boolean ipcLinked = false;
        public long stateAgeSec = -1;
        public String version = "2.0.0";
        public String engine = "rust";
        public String controlMode = "AUTO";
        public String activeMode = "BALANCED";
        public String state = "idle";
        public String game = "none";
        public String gameLabel = "none";
        public String gameClass = "NONE";
        public int hwuiPct = 55;
        public int liveFps = 0;
        public int liveHz = 0;
        public double jankPct = 0.0;
        public double p95Ms = 0.0;
        public int batTempDc = 0;
        public int socTempDc = 0;
        public int gpuTempDc = 0;
        public int skinTempDc = 0;
        public int maliThrottle = 0;
        public int batLevel = 0;
        public String pwrMode = "BAT";
        public String pwrW = "--";
        public int pwrMa = 0;
        public long cpuL = 0, cpuB = 0, cpuP = 0;
        public String thermalTag = "NONE";
        public String lastTriggerLabel = "NONE";
        public String xosCpuBoost = "OFF";
        public boolean effCpuBoost = false;
        public boolean xosBypass = false;
        public boolean xosRrCap = false;
        public boolean rrOverride = false;
        public String effRr = "off";
        public boolean uncap60 = false;
        public String effTsSrc = "GLOBAL";
        public String effTsSens = "ESTANDAR";
        public String notifSrc = "AUTO";
        public String hudMode = "EVENT";
        public boolean appAlive = false;
        public String updatedAt = "--";
        public String rawError = "";
    }

    public static File getIpcDir(Context ctx) {
        if (ctx == null) return null;
        File dir = ctx.getExternalFilesDir(null);
        if (dir != null && !dir.exists()) {
            // Ensure directory exists so cyber_prime_d detects it and mirrors state.json
            //noinspection ResultOfMethodCallIgnored
            dir.mkdirs();
        }
        return dir;
    }

    public static boolean hasDataLink(Context ctx) {
        File dir = getIpcDir(ctx);
        if (dir != null) {
            File ext = new File(dir, FILE_STATE);
            if (ext.exists() && ext.canRead()) return true;
        }
        File fb = new File(FALLBACK_STATE_JSON);
        return fb.exists() && fb.canRead();
    }

    public static StateData readState(Context ctx) {
        StateData d = new StateData();
        File target = null;
        File dir = getIpcDir(ctx);
        if (dir != null) {
            File ext = new File(dir, FILE_STATE);
            if (ext.exists() && ext.canRead()) {
                target = ext;
                d.ipcLinked = true;
            }
        }
        if (target == null) {
            File fb = new File(FALLBACK_STATE_JSON);
            if (fb.exists() && fb.canRead()) {
                target = fb;
                d.ipcLinked = true;
            }
        }
        if (target == null) {
            d.rawError = "Esperando state.json (instala/reinicia módulo v2.0.0-fix)";
            return d;
        }

        d.stateAgeSec = Math.max(0L, (System.currentTimeMillis() - target.lastModified()) / 1000L);
        StringBuilder sb = new StringBuilder();
        try (BufferedReader br = new BufferedReader(new FileReader(target))) {
            String line;
            while ((line = br.readLine()) != null) sb.append(line);
            JSONObject o = new JSONObject(sb.toString());
            d.online = o.optBoolean("alive", false);
            d.version = o.optString("version", "2.0.0");
            d.engine = o.optString("engine", "rust");
            d.controlMode = o.optString("control_mode", "AUTO");
            d.activeMode = o.optString("active_mode", "BALANCED");
            d.state = o.optString("state", "idle");
            d.game = o.optString("active_game", "none");
            d.gameLabel = o.optString("active_game_label", "none");
            d.gameClass = o.optString("active_class", "NONE");
            d.hwuiPct = o.optInt("hwui_pct", 55);
            d.liveFps = o.optInt("live_fps", 0);
            d.liveHz = o.optInt("live_sf_hz", 0);
            d.jankPct = o.optDouble("jank_pct", 0.0);
            d.p95Ms = o.optDouble("frame_p95_ms", 0.0);
            d.batTempDc = o.optInt("temp_dc", 0);
            d.socTempDc = o.optInt("soc_dc", 0);
            d.gpuTempDc = o.optInt("gpu_dc", 0);
            d.skinTempDc = o.optInt("skin_dc", 0);
            d.maliThrottle = o.optInt("mali_throttle", 0);
            d.batLevel = o.optInt("bat_level", 0);
            d.pwrMode = o.optString("pwr_mode", "BAT");
            d.pwrW = o.optString("pwr_w", "--");
            d.pwrMa = o.optInt("pwr_ma", 0);
            d.cpuL = o.optLong("cpu_l_mhz", 0);
            d.cpuB = o.optLong("cpu_b_mhz", 0);
            d.cpuP = o.optLong("cpu_p_mhz", 0);
            d.thermalTag = o.optString("thermal_tag", "NONE");
            d.lastTriggerLabel = o.optString("last_trigger_label", "NONE");
            d.xosCpuBoost = o.optString("xos_cpu_boost", "OFF");
            d.effCpuBoost = o.optBoolean("eff_cpu_boost", false);
            d.xosBypass = o.optBoolean("xos_bypass", false);
            d.xosRrCap = o.optBoolean("xos_rr_cap", false);
            d.rrOverride = o.optBoolean("rr_override", false);
            d.effRr = o.optString("eff_rr", "off");
            d.uncap60 = o.optBoolean("uncap_60", false);
            d.effTsSrc = o.optString("eff_ts_src", "GLOBAL");
            d.effTsSens = o.optString("eff_ts_sens", "ESTANDAR");
            d.notifSrc = o.optString("notif_src", "AUTO");
            d.hudMode = o.optString("hud_mode", "EVENT");
            d.appAlive = o.optBoolean("app_alive", false);
            d.updatedAt = o.optString("updated_at", "--");
        } catch (Exception e) {
            d.rawError = e.getMessage() != null ? e.getMessage() : "JSON inválido";
        }
        return d;
    }

    public static void sendHeartbeat(Context ctx) {
        File dir = getIpcDir(ctx);
        if (dir == null) return;
        File hb = new File(dir, FILE_HEARTBEAT);
        String now = (System.currentTimeMillis() / 1000L) + "\n";
        try (FileOutputStream fos = new FileOutputStream(hb, false)) {
            fos.write(now.getBytes(StandardCharsets.UTF_8));
            fos.flush();
        } catch (Throwable e) {
            Log.e("CyberPrime", "sendHeartbeat failed", e);
        }
    }

    public static void clearHeartbeat(Context ctx) {
        File dir = getIpcDir(ctx);
        if (dir == null) return;
        File hb = new File(dir, FILE_HEARTBEAT);
        if (hb.exists()) {
            //noinspection ResultOfMethodCallIgnored
            hb.delete();
        }
    }

    public static boolean isAllowedCtl(String subArgs) {
        if (subArgs == null) return false;
        String s = subArgs.trim();
        if (s.isEmpty() || s.indexOf('\n') >= 0 || s.indexOf('\r') >= 0
            || s.indexOf(';') >= 0 || s.indexOf('&') >= 0 || s.indexOf('|') >= 0) {
            return false;
        }
        return s.startsWith("set ")
            || s.startsWith("set_cpuboost ")
            || s.startsWith("notif_src ")
            || s.startsWith("hud ");
    }

    public static String runCtl(Context ctx, String subArgs) {
        if (!isAllowedCtl(subArgs)) {
            return "ERR:CMD_NOT_ALLOWED";
        }
        File dir = getIpcDir(ctx);
        if (dir == null) {
            return "ERR:NO_IPC_DIR";
        }
        File cmdFile = new File(dir, FILE_CMD);
        String line = subArgs.trim() + "\n";
        try (FileOutputStream fos = new FileOutputStream(cmdFile, true)) {
            fos.write(line.getBytes(StandardCharsets.UTF_8));
            fos.flush();
            return "OK:QUEUED";
        } catch (Throwable e) {
            return "ERR:" + e.getMessage();
        }
    }
}
