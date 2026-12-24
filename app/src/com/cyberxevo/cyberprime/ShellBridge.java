package com.cyberxevo.cyberprime;

import android.content.Context;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Bundle;
import android.os.IBinder;
import android.os.Parcel;
import android.os.ParcelFileDescriptor;
import org.json.JSONObject;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.InputStreamReader;

/**
 * Reads /data/local/tmp/cyber_prime/state.json directly (fast, zero overhead)
 * and sends CLI commands to cyber_prime_d via AxManager/Shizuku Binder (uid=2000).
 */
public final class ShellBridge {
    public static final String STATE_JSON = "/data/local/tmp/cyber_prime/state.json";
    public static final String CTL_CMD = "sh /data/local/tmp/cyber_prime/cyber_ctl.sh ";
    public static final String HEARTBEAT_PATH = "/data/local/tmp/cyber_prime/app_alive.ts";

    private static final String SHIZUKU_DESCRIPTOR = "moe.shizuku.server.IShizukuService";
    private static final int TXN_NEW_PROCESS = 8; // IShizukuService.newProcess
    private static final int TXN_CHECK_PERMISSION = 14;

    public static final class StateData {
        public boolean online = false;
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
        public String notifSrc = "AUTO";
        public String hudMode = "EVENT";
        public boolean appAlive = false;
        public String updatedAt = "--";
        public String rawError = "";
    }

    public static StateData readState() {
        StateData d = new StateData();
        File f = new File(STATE_JSON);
        if (!f.exists() || !f.canRead()) {
            d.rawError = "state.json no encontrado (instala/activa v2.0.0)";
            return d;
        }
        StringBuilder sb = new StringBuilder();
        try (BufferedReader br = new BufferedReader(new FileReader(f))) {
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
            d.notifSrc = o.optString("notif_src", "AUTO");
            d.hudMode = o.optString("hud_mode", "EVENT");
            d.appAlive = o.optBoolean("app_alive", false);
            d.updatedAt = o.optString("updated_at", "--");
        } catch (Exception e) {
            d.rawError = e.getMessage();
        }
        return d;
    }

    public static IBinder acquireBinder(Context ctx) {
        String[] authorities = new String[] {
            "frb.axeron.manager.shizuku",
            "moe.shizuku.privileged.api.shizuku"
        };
        for (String auth : authorities) {
            try {
                Bundle b = ctx.getContentResolver().call(
                    Uri.parse("content://" + auth),
                    "getBinder",
                    null,
                    null
                );
                if (b != null) {
                    b.setClassLoader(ctx.getClassLoader());
                    IBinder binder = b.getBinder("binder");
                    if (binder != null && binder.pingBinder()) {
                        return binder;
                    }
                }
            } catch (Throwable ignored) {}
        }
        return null;
    }

    public static boolean hasPrivilege(Context ctx) {
        return ctx.checkSelfPermission("moe.shizuku.manager.permission.API_V23") == PackageManager.PERMISSION_GRANTED
            && acquireBinder(ctx) != null;
    }

    public static String execPrivileged(Context ctx, String shellCmd) {
        IBinder binder = acquireBinder(ctx);
        if (binder != null) {
            try {
                // Attempt IShizukuService.newProcess(String[] cmd, String[] env, String dir)
                Parcel data = Parcel.obtain();
                Parcel reply = Parcel.obtain();
                try {
                    data.writeInterfaceToken(SHIZUKU_DESCRIPTOR);
                    data.writeStringArray(new String[] { "/system/bin/sh", "-c", shellCmd });
                    data.writeStringArray(null);
                    data.writeString(null);
                    boolean ok = binder.transact(TXN_NEW_PROCESS, data, reply, 0);
                    if (ok) {
                        reply.readException();
                        IBinder proc = reply.readStrongBinder();
                        if (proc != null) {
                            return readRemoteProcess(proc);
                        }
                    }
                } finally {
                    data.recycle();
                    reply.recycle();
                }
            } catch (Throwable ignored) {}
        }
        return execLocal(shellCmd);
    }

    private static String readRemoteProcess(IBinder proc) {
        try {
            // IRemoteProcess.getInputStream() = txn 2
            Parcel d = Parcel.obtain();
            Parcel r = Parcel.obtain();
            try {
                d.writeInterfaceToken("moe.shizuku.server.IRemoteProcess");
                if (proc.transact(2, d, r, 0)) {
                    r.readException();
                    ParcelFileDescriptor pfd = r.readFileDescriptor();
                    if (pfd != null) {
                        try (BufferedReader br = new BufferedReader(new InputStreamReader(new ParcelFileDescriptor.AutoCloseInputStream(pfd)))) {
                            StringBuilder sb = new StringBuilder();
                            String line;
                            while ((line = br.readLine()) != null) sb.append(line).append('\n');
                            return sb.toString().trim();
                        }
                    }
                }
            } finally {
                d.recycle();
                r.recycle();
            }
        } catch (Throwable ignored) {}
        return "OK";
    }

    private static String execLocal(String shellCmd) {
        try {
            Process p = Runtime.getRuntime().exec(new String[] { "/system/bin/sh", "-c", shellCmd });
            StringBuilder sb = new StringBuilder();
            try (BufferedReader br = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String line;
                while ((line = br.readLine()) != null) sb.append(line).append('\n');
            }
            p.waitFor();
            return sb.toString().trim();
        } catch (Exception e) {
            return "ERR:" + e.getMessage();
        }
    }

    public static void sendHeartbeat(Context ctx) {
        long now = System.currentTimeMillis() / 1000L;
        execPrivileged(ctx, "printf '%s\\n' " + now + " > " + HEARTBEAT_PATH + " && chmod 644 " + HEARTBEAT_PATH);
    }

    public static void clearHeartbeat(Context ctx) {
        execPrivileged(ctx, "rm -f " + HEARTBEAT_PATH);
    }

    public static String runCtl(Context ctx, String subArgs) {
        return execPrivileged(ctx, CTL_CMD + subArgs);
    }
}
