package com.cyberxevo.cyberprime;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.PixelFormat;
import android.graphics.Typeface;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.provider.Settings;
import android.util.DisplayMetrics;
import android.util.Log;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;

/**
 * Lightweight Foreground Service providing:
 * 1) 100% silent native NotificationChannel HUD with FULL shell-parity telemetry
 *    and interactive Mode/Boost/Stop actions directly from the notification shade
 * 2) Heartbeat (app_alive.ts) + external broadcast sync (StateReceiver) to beat XOS Game Mode pause
 * 3) Crisp draggable translucent Floating HUD Overlay (NO FLAG_BLUR_BEHIND so background stays sharp)
 */
public class HudOverlayService extends Service {
    public static final String CHANNEL_ID = "cyber_prime_silent_hud";
    public static final int NOTIF_ID = 2077;
    public static final String ACTION_START = "com.cyberxevo.cyberprime.START";
    public static final String ACTION_STOP = "com.cyberxevo.cyberprime.STOP";
    public static final String ACTION_STOP_OVERLAY = "com.cyberxevo.cyberprime.STOP_OVERLAY";
    public static final String ACTION_CYCLE_MODE = "com.cyberxevo.cyberprime.CYCLE_MODE";
    public static final String ACTION_TOGGLE_BOOST = "com.cyberxevo.cyberprime.TOGGLE_BOOST";
    public static final String ACTION_REFRESH_THEME = "com.cyberxevo.cyberprime.THEME";
    public static final String ACTION_SET_OVERLAY = "com.cyberxevo.cyberprime.OVERLAY";
    public static final String EXTRA_OVERLAY = "overlay_enabled";

    private static final String PREF = "cyber_prime_prefs";
    private static final String KEY_OVERLAY = "overlay_enabled";
    private static final String KEY_X = "hud_x";
    private static final String KEY_Y = "hud_y";
    private static final String KEY_NOTIF_STYLE = "notif_style"; // COMPACT | FULL

    private static volatile HudOverlayService sInstance = null;

    private final Handler ui = new Handler(Looper.getMainLooper());
    private final ExecutorService bg = Executors.newSingleThreadExecutor();
    private final ScheduledExecutorService scheduler = Executors.newSingleThreadScheduledExecutor();
    private ScheduledFuture<?> tickFuture;
    private WindowManager wm;
    private LinearLayout hudRoot;
    private TextView hudTitle, hudStats;
    private LinearLayout hudActions;
    private WindowManager.LayoutParams hudLp;
    private boolean expanded = false;
    private volatile boolean running = false;
    private volatile long lastHeartbeat = 0;
    private volatile long gameSessionStartMs = 0;
    private volatile String lastGamePkg = "";
    private String lastNotifKey = "";

    public static void syncFromReceiver(Context appCtx) {
        HudOverlayService inst = sInstance;
        if (inst != null && inst.running) {
            Log.i("CyberPrime", "SYNC received -> running tick");
            inst.runTick(true);
        } else {
            Log.w("CyberPrime", "SYNC received but service inactive: inst=" + (inst != null) + " running=" + (inst != null && inst.running));
        }
    }

    private void runTick(boolean forceHeartbeat) {
        if (!running) return;
        try {
            long now = System.currentTimeMillis();
            if (forceHeartbeat || (now - lastHeartbeat) > 10_000L) {
                lastHeartbeat = now;
                ShellBridge.sendHeartbeat(HudOverlayService.this);
            }
            ShellBridge.StateData d = ShellBridge.readState(HudOverlayService.this);
            trackGameStart(d);
            updateNotification(d, forceHeartbeat);
            if (hudRoot != null) {
                ui.post(() -> {
                    if (running) updateOverlay(d);
                });
            }
        } catch (Throwable e) {
            Log.e("CyberPrime", "runTick error", e);
        }
    }

    private void trackGameStart(ShellBridge.StateData d) {
        if ("game".equals(d.state) && d.game != null && !"none".equals(d.game)) {
            if (!d.game.equals(lastGamePkg)) {
                lastGamePkg = d.game;
                gameSessionStartMs = System.currentTimeMillis();
            }
        } else {
            lastGamePkg = "";
            gameSessionStartMs = 0;
        }
    }

    @Override
    public void onCreate() {
        super.onCreate();
        sInstance = this;
        wm = (WindowManager) getSystemService(WINDOW_SERVICE);
        createSilentChannel();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        String act = intent != null ? intent.getAction() : ACTION_START;

        if (ACTION_STOP.equals(act)) {
            setOverlayEnabled(this, false);
            removeOverlay();
            running = false;
            if (tickFuture != null) { tickFuture.cancel(false); tickFuture = null; }
            ShellBridge.clearHeartbeat(getApplicationContext());
            stopForeground(STOP_FOREGROUND_REMOVE);
            stopSelf();
            return START_NOT_STICKY;
        }

        if (ACTION_STOP_OVERLAY.equals(act)) {
            setOverlayEnabled(this, false);
            removeOverlay();
            lastNotifKey = "";
            if (running) {
                ShellBridge.StateData d = ShellBridge.readState(this);
                updateNotification(d, true);
            }
            return START_STICKY;
        }

        if (ACTION_CYCLE_MODE.equals(act)) {
            bg.execute(() -> {
                ShellBridge.StateData cur = ShellBridge.readState(getApplicationContext());
                String cmd = nextModeCmd(cur);
                ShellBridge.runCtl(getApplicationContext(), cmd);
                ShellBridge.sendHeartbeat(getApplicationContext());
                lastHeartbeat = System.currentTimeMillis();
            });
            scheduler.schedule(() -> runTick(true), 1300L, TimeUnit.MILLISECONDS);
            scheduler.schedule(() -> runTick(true), 2700L, TimeUnit.MILLISECONDS);
            return START_STICKY;
        }

        if (ACTION_TOGGLE_BOOST.equals(act)) {
            bg.execute(() -> {
                ShellBridge.StateData cur = ShellBridge.readState(getApplicationContext());
                String next = "OFF".equals(cur.xosCpuBoost) ? "GAME" : "OFF";
                ShellBridge.runCtl(getApplicationContext(), "set_cpuboost " + next);
                ShellBridge.sendHeartbeat(getApplicationContext());
                lastHeartbeat = System.currentTimeMillis();
            });
            scheduler.schedule(() -> runTick(true), 1300L, TimeUnit.MILLISECONDS);
            scheduler.schedule(() -> runTick(true), 2700L, TimeUnit.MILLISECONDS);
            return START_STICKY;
        }

        if (ACTION_SET_OVERLAY.equals(act) && intent != null) {
            boolean en = intent.getBooleanExtra(EXTRA_OVERLAY, false);
            setOverlayEnabled(this, en);
            if (en) ensureOverlay();
            else removeOverlay();
        }

        if (ACTION_REFRESH_THEME.equals(act)) {
            removeOverlay();
            if (isOverlayEnabled(this) && Settings.canDrawOverlays(this)) ensureOverlay();
        }

        if (!running) {
            running = true;
            ShellBridge.sendHeartbeat(this);
            lastHeartbeat = System.currentTimeMillis();
            ShellBridge.StateData initial = ShellBridge.readState(this);
            trackGameStart(initial);
            startForeground(NOTIF_ID, buildNotification(initial));
            if (isOverlayEnabled(this) && Settings.canDrawOverlays(this)) ensureOverlay();
            if (tickFuture != null) tickFuture.cancel(false);
            tickFuture = scheduler.scheduleWithFixedDelay(() -> runTick(false), 1200L, 2000L, TimeUnit.MILLISECONDS);
        } else {
            lastNotifKey = "";
            ShellBridge.StateData d = ShellBridge.readState(this);
            trackGameStart(d);
            updateNotification(d, true);
            updateOverlay(d);
        }
        return START_STICKY;
    }

    @Override
    public void onDestroy() {
        running = false;
        if (sInstance == this) sInstance = null;
        if (tickFuture != null) { tickFuture.cancel(false); tickFuture = null; }
        removeOverlay();
        ShellBridge.clearHeartbeat(getApplicationContext());
        scheduler.shutdownNow();
        bg.shutdownNow();
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    public static boolean isOverlayEnabled(Context ctx) {
        return ctx.getSharedPreferences(PREF, MODE_PRIVATE).getBoolean(KEY_OVERLAY, false);
    }

    public static void setOverlayEnabled(Context ctx, boolean enabled) {
        ctx.getSharedPreferences(PREF, MODE_PRIVATE).edit().putBoolean(KEY_OVERLAY, enabled).apply();
    }

    public static String getNotifStyle(Context ctx) {
        return ctx.getSharedPreferences(PREF, MODE_PRIVATE).getString(KEY_NOTIF_STYLE, "FULL");
    }

    public static void setNotifStyle(Context ctx, String style) {
        ctx.getSharedPreferences(PREF, MODE_PRIVATE).edit().putString(KEY_NOTIF_STYLE, style).apply();
    }

    private static String nextModeCmd(ShellBridge.StateData d) {
        if ("AUTO".equals(d.controlMode)) return "set MANUAL ESPORTS";
        if ("ESPORTS".equals(d.activeMode)) return "set MANUAL BALANCED";
        if ("BALANCED".equals(d.activeMode)) return "set MANUAL THERMAL_SAFE";
        return "set AUTO BALANCED";
    }

    private static String nextModeLabel(ShellBridge.StateData d) {
        if ("AUTO".equals(d.controlMode)) return "→ ESPORTS";
        if ("ESPORTS".equals(d.activeMode)) return "→ BAL";
        if ("BALANCED".equals(d.activeMode)) return "→ T-SAFE";
        return "→ AUTO";
    }

    private void createSilentChannel() {
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel ch = new NotificationChannel(
                CHANNEL_ID,
                "Cyber Prime HUD",
                NotificationManager.IMPORTANCE_LOW
            );
            ch.setSound(null, null);
            ch.enableVibration(false);
            ch.enableLights(false);
            ch.setShowBadge(false);
            NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            if (nm != null) nm.createNotificationChannel(ch);
        }
    }

    private Notification buildNotification(ShellBridge.StateData d) {
        Intent open = new Intent(this, MainActivity.class);
        PendingIntent piOpen = PendingIntent.getActivity(
            this, 0, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        Intent cycleMode = new Intent(this, HudOverlayService.class);
        cycleMode.setAction(ACTION_CYCLE_MODE);
        PendingIntent piCycleMode = PendingIntent.getService(
            this, 10, cycleMode, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        Intent toggleBoost = new Intent(this, HudOverlayService.class);
        toggleBoost.setAction(ACTION_TOGGLE_BOOST);
        PendingIntent piToggleBoost = PendingIntent.getService(
            this, 11, toggleBoost, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        Intent stopOverlay = new Intent(this, HudOverlayService.class);
        stopOverlay.setAction(ACTION_STOP_OVERLAY);
        PendingIntent piStopOverlay = PendingIntent.getService(
            this, 1, stopOverlay, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        Intent stopAll = new Intent(this, HudOverlayService.class);
        stopAll.setAction(ACTION_STOP);
        PendingIntent piStopAll = PendingIntent.getService(
            this, 2, stopAll, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        String title;
        String body;
        String shortBody;
        String style = getNotifStyle(this);

        if (!d.online) {
            title = "Cyber Prime · Standby";
            body = d.rawError.isEmpty() ? "Motor Rust en espera" : d.rawError;
            shortBody = body;
        } else if ("game".equals(d.state)) {
            String boost = d.effCpuBoost ? " [BOOST]" : "";
            String xosCap = d.xosRrCap ? " [XOS-CAP]" : "";
            String trig = ("THERMAL_SAFE".equals(d.activeMode) && !"NONE".equals(d.lastTriggerLabel))
                ? " [Por:" + d.lastTriggerLabel + "]" : "";
            String hzStr = (d.rrOverride && !"off".equals(d.effRr))
                ? ("Hz:" + d.effRr + "(Set)")
                : ("Hz:" + d.liveHz);
            String fpsStr = d.liveFps > 0 ? (d.liveFps + " FPS") : "-- FPS";
            String p95Str = d.p95Ms > 0
                ? String.format(" (P95 %.1fms · Jank %.1f%%)", d.p95Ms, d.jankPct)
                : "";
            String tsStr = "GAME".equals(d.effTsSrc) ? " | TS:Juego" : (" | TS:" + d.effTsSens);
            String uncapStr = d.uncap60 ? " | Uncap" : "";
            String elStr = gameSessionStartMs > 0
                ? (" | " + ((System.currentTimeMillis() - gameSessionStartMs) / 60_000L) + "m")
                : "";

            title = d.gameLabel + " · " + d.activeMode + trig + xosCap + boost
                + " [" + d.controlMode + "/" + d.gameClass + "]";
            shortBody = fpsStr + (d.p95Ms > 0 ? String.format(" (%.1fms)", d.p95Ms) : "")
                + " · " + d.pwrW + " · SoC " + dc(d.socTempDc) + " · Skin " + dc(d.skinTempDc) + " · Bat " + dc(d.batTempDc);

            if ("COMPACT".equals(style)) {
                body = shortBody;
            } else {
                body = fpsStr + p95Str + " | " + hzStr + " | UI-CPU:" + d.hwuiPct + "%" + uncapStr
                    + "\nSoC " + dc(d.socTempDc) + " · GPU " + dc(d.gpuTempDc)
                    + " · Skin " + dc(d.skinTempDc) + " · Bat " + dc(d.batTempDc)
                    + " | HAL:" + d.thermalTag + " · Mali:" + d.maliThrottle
                    + "\nCPU L:" + d.cpuL + " B:" + d.cpuB + " P:" + d.cpuP + " MHz"
                    + " | " + d.pwrMode + " " + d.batLevel + "% " + d.pwrW + tsStr + elStr;
            }
        } else {
            String boostTag = !"OFF".equals(d.xosCpuBoost) ? (" · Boost:" + d.xosCpuBoost) : "";
            title = "Cyber Prime v" + d.version + " · " + d.activeMode + " [" + d.controlMode + "] · IDLE";
            shortBody = "Idle · " + d.pwrW + " · SoC " + dc(d.socTempDc) + " · Skin " + dc(d.skinTempDc) + " · Bat " + dc(d.batTempDc) + " (" + d.batLevel + "%)";
            if ("COMPACT".equals(style)) {
                body = shortBody;
            } else {
                body = "SoC " + dc(d.socTempDc) + " · GPU " + dc(d.gpuTempDc)
                    + " · Skin " + dc(d.skinTempDc) + " · Bat " + dc(d.batTempDc)
                    + " | HAL:" + d.thermalTag + " · Mali:" + d.maliThrottle
                    + "\nUI-CPU:" + d.hwuiPct + "% · Hz:" + d.liveHz
                    + " · CPU L:" + d.cpuL + " B:" + d.cpuB + " P:" + d.cpuP + " MHz"
                    + "\n" + d.pwrMode + " " + d.batLevel + "% " + d.pwrW
                    + (d.xosBypass ? " [BYPASS]" : "")
                    + " | T-SAFE:" + d.effTsSens + boostTag;
            }
        }

        Notification.Builder nb = new Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_cyber_notif)
            .setContentTitle(title)
            .setContentText(shortBody)
            .setStyle(new Notification.BigTextStyle().bigText(body))
            .setContentIntent(piOpen)
            .setOngoing(true)
            .setOnlyAlertOnce(true);

        // Android shows up to 3 crisp action buttons directly in the notification shade:
        // [1] Mode cycle  [2] Cerrar HUD (if overlay ON) OR Boost toggle  [3] Detener
        nb.addAction(new Notification.Action.Builder(null, nextModeLabel(d), piCycleMode).build());
        if (hudRoot != null || isOverlayEnabled(this)) {
            nb.addAction(new Notification.Action.Builder(null, "Cerrar HUD", piStopOverlay).build());
        } else {
            String boostLbl = "OFF".equals(d.xosCpuBoost) ? "Boost: ON" : "Boost: OFF";
            nb.addAction(new Notification.Action.Builder(null, boostLbl, piToggleBoost).build());
        }
        nb.addAction(new Notification.Action.Builder(null, "Detener", piStopAll).build());

        return nb.build();
    }

    private void updateNotification(ShellBridge.StateData d, boolean force) {
        boolean hasOverlay = hudRoot != null || isOverlayEnabled(this);
        String key = d.online + "|" + d.state + "|" + d.controlMode + "|" + d.gameLabel + "|" + d.activeMode
            + "|" + d.liveFps + "|" + d.liveHz + "|" + String.format("%.1f", d.p95Ms)
            + "|" + d.pwrW + "|" + d.socTempDc + "|" + d.gpuTempDc + "|" + d.skinTempDc + "|" + d.batTempDc
            + "|" + d.cpuL + "|" + d.cpuB + "|" + d.cpuP + "|" + d.hwuiPct
            + "|" + d.batLevel + "|" + d.xosCpuBoost + "|" + d.effCpuBoost + "|" + d.thermalTag
            + "|" + hasOverlay + "|" + getNotifStyle(this);
        if (!force && key.equals(lastNotifKey)) return;
        lastNotifKey = key;
        NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
        if (nm != null) nm.notify(NOTIF_ID, buildNotification(d));
    }

    private void ensureOverlay() {
        if (hudRoot != null) return;
        if (!Settings.canDrawOverlays(this)) return;

        CyberTheme th = CyberTheme.load(this);
        float dp = getResources().getDisplayMetrics().density;
        expanded = false;

        hudRoot = new LinearLayout(this);
        hudRoot.setOrientation(LinearLayout.VERTICAL);
        hudRoot.setPadding((int) (11 * dp), (int) (8 * dp), (int) (11 * dp), (int) (8 * dp));
        hudRoot.setBackground(th.glassCard(14 * dp, CyberTheme.withAlpha(th.accent2, 200), Math.max(1, (int) (1.3f * dp)), true));
        hudRoot.setElevation(12 * dp);

        // Top row: Title + crisp 1-tap close button (×)
        LinearLayout topRow = new LinearLayout(this);
        topRow.setOrientation(LinearLayout.HORIZONTAL);
        topRow.setGravity(Gravity.CENTER_VERTICAL);

        hudTitle = new TextView(this);
        hudTitle.setTextColor(th.accent);
        hudTitle.setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f);
        hudTitle.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
        hudTitle.setText("CYBER PRIME · --");
        hudTitle.setLayoutParams(new LinearLayout.LayoutParams(
            0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));

        TextView closeBtn = new TextView(this);
        closeBtn.setText("×");
        closeBtn.setGravity(Gravity.CENTER);
        closeBtn.setTextColor(th.warn);
        closeBtn.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f);
        closeBtn.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
        closeBtn.setPadding((int) (6 * dp), (int) (1 * dp), (int) (6 * dp), (int) (2 * dp));
        closeBtn.setBackground(th.pill(8 * dp, CyberTheme.withAlpha(th.warn, 38), CyberTheme.withAlpha(th.warn, 150), Math.max(1, (int) dp)));
        LinearLayout.LayoutParams closeLp = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        closeLp.setMarginStart((int) (8 * dp));
        closeBtn.setLayoutParams(closeLp);
        closeBtn.setOnClickListener(v -> {
            setOverlayEnabled(this, false);
            removeOverlay();
            lastNotifKey = "";
            if (running) {
                updateNotification(ShellBridge.readState(this), true);
            }
        });

        topRow.addView(hudTitle);
        topRow.addView(closeBtn);

        hudStats = new TextView(this);
        hudStats.setTextColor(th.text);
        hudStats.setTextSize(TypedValue.COMPLEX_UNIT_SP, 9.2f);
        hudStats.setTypeface(Typeface.MONOSPACE);
        hudStats.setPadding(0, (int) (2 * dp), 0, 0);
        hudStats.setText("W:-- | Skin:-- | L/B/P:--");

        hudActions = new LinearLayout(this);
        hudActions.setOrientation(LinearLayout.HORIZONTAL);
        hudActions.setPadding(0, (int) (6 * dp), 0, 0);
        hudActions.setVisibility(View.GONE);
        addMiniBtn(hudActions, "AUTO", th, true, () -> runAsync("set AUTO BALANCED"));
        addMiniBtn(hudActions, "ESP", th, true, () -> runAsync("set MANUAL ESPORTS"));
        addMiniBtn(hudActions, "BAL", th, true, () -> runAsync("set MANUAL BALANCED"));
        addMiniBtn(hudActions, "T-S", th, true, () -> runAsync("set MANUAL THERMAL_SAFE"));
        addMiniBtn(hudActions, "BST", th, false, this::toggleBoost);

        hudRoot.addView(topRow);
        hudRoot.addView(hudStats);
        hudRoot.addView(hudActions);

        DisplayMetrics dm = getResources().getDisplayMetrics();
        SharedPreferences sp = getSharedPreferences(PREF, MODE_PRIVATE);
        int savedX = clamp(sp.getInt(KEY_X, (int) (16 * dp)), 0, Math.max(0, dm.widthPixels - (int) (140 * dp)));
        int savedY = clamp(sp.getInt(KEY_Y, (int) (96 * dp)), (int) (24 * dp), Math.max((int) (24 * dp), dm.heightPixels - (int) (120 * dp)));

        // CRITICAL: Never use FLAG_BLUR_BEHIND on TYPE_APPLICATION_OVERLAY!
        // On Android 12–16, FLAG_BLUR_BEHIND blurs the ENTIRE screen behind the overlay.
        int flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
            | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN;

        hudLp = new WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            flags,
            PixelFormat.TRANSLUCENT
        );
        hudLp.gravity = Gravity.TOP | Gravity.START;
        hudLp.x = savedX;
        hudLp.y = savedY;

        hudRoot.setOnTouchListener(new View.OnTouchListener() {
            int initX, initY;
            float touchX, touchY;
            boolean moved;

            @Override
            public boolean onTouch(View v, MotionEvent e) {
                switch (e.getAction()) {
                    case MotionEvent.ACTION_DOWN:
                        initX = hudLp.x; initY = hudLp.y;
                        touchX = e.getRawX(); touchY = e.getRawY();
                        moved = false;
                        return true;
                    case MotionEvent.ACTION_MOVE:
                        float dx = e.getRawX() - touchX;
                        float dy = e.getRawY() - touchY;
                        if (Math.abs(dx) > 6 || Math.abs(dy) > 6) moved = true;
                        DisplayMetrics m = getResources().getDisplayMetrics();
                        int maxW = Math.max(0, m.widthPixels - v.getWidth());
                        int maxH = Math.max(0, m.heightPixels - v.getHeight());
                        hudLp.x = clamp(initX + (int) dx, 0, maxW);
                        hudLp.y = clamp(initY + (int) dy, 0, maxH);
                        try { wm.updateViewLayout(hudRoot, hudLp); } catch (Exception ignored) {}
                        return true;
                    case MotionEvent.ACTION_UP:
                        if (!moved) {
                            expanded = !expanded;
                            hudActions.setVisibility(expanded ? View.VISIBLE : View.GONE);
                            clampOverlayToScreen();
                        } else {
                            getSharedPreferences(PREF, MODE_PRIVATE).edit()
                                .putInt(KEY_X, hudLp.x).putInt(KEY_Y, hudLp.y).apply();
                        }
                        return true;
                }
                return false;
            }
        });

        try {
            wm.addView(hudRoot, hudLp);
            updateOverlay(ShellBridge.readState(this));
            clampOverlayToScreen();
        } catch (Exception ignored) {
            hudRoot = null;
        }
    }

    private void clampOverlayToScreen() {
        if (hudRoot == null || hudLp == null) return;
        hudRoot.post(() -> {
            if (hudRoot == null || hudLp == null) return;
            DisplayMetrics m = getResources().getDisplayMetrics();
            float dp = m.density;
            int margin = (int) (8 * dp);
            int w = hudRoot.getWidth();
            int h = hudRoot.getHeight();
            int maxX = Math.max(margin, m.widthPixels - w - margin);
            int maxY = Math.max((int) (28 * dp), m.heightPixels - h - margin);
            int nx = clamp(hudLp.x, margin, maxX);
            int ny = clamp(hudLp.y, (int) (28 * dp), maxY);
            if (nx != hudLp.x || ny != hudLp.y) {
                hudLp.x = nx;
                hudLp.y = ny;
                try { wm.updateViewLayout(hudRoot, hudLp); } catch (Exception ignored) {}
            }
        });
    }

    private void addMiniBtn(LinearLayout parent, String label, CyberTheme th, boolean endGap, Runnable onClick) {
        float dp = getResources().getDisplayMetrics().density;
        TextView tv = new TextView(this);
        tv.setText(label);
        tv.setTextColor(th.text);
        tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 9f);
        tv.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
        tv.setPadding((int) (7 * dp), (int) (4 * dp), (int) (7 * dp), (int) (4 * dp));
        tv.setBackground(th.pill(8 * dp, CyberTheme.withAlpha(th.accent2, 55), th.accent2, Math.max(1, (int) dp)));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        if (endGap) lp.setMarginEnd((int) (4 * dp));
        tv.setLayoutParams(lp);
        tv.setOnClickListener(v -> onClick.run());
        parent.addView(tv);
    }

    private void runAsync(String subCmd) {
        bg.execute(() -> {
            ShellBridge.runCtl(getApplicationContext(), subCmd);
            scheduler.schedule(() -> runTick(true), 1300L, TimeUnit.MILLISECONDS);
            scheduler.schedule(() -> runTick(true), 2700L, TimeUnit.MILLISECONDS);
        });
    }

    private void toggleBoost() {
        bg.execute(() -> {
            ShellBridge.StateData d = ShellBridge.readState(getApplicationContext());
            String next = "OFF".equals(d.xosCpuBoost) ? "GAME" : "OFF";
            ShellBridge.runCtl(getApplicationContext(), "set_cpuboost " + next);
            scheduler.schedule(() -> runTick(true), 1300L, TimeUnit.MILLISECONDS);
            scheduler.schedule(() -> runTick(true), 2700L, TimeUnit.MILLISECONDS);
        });
    }

    private void updateOverlay(ShellBridge.StateData d) {
        if (hudRoot == null) return;
        String fps = d.liveFps > 0 ? (d.liveFps + " FPS") : (d.liveHz > 0 ? d.liveHz + " Hz" : "--");
        String boost = d.effCpuBoost ? " ⚡" : "";
        hudTitle.setText(d.activeMode + boost + " · " + fps + (d.xosRrCap ? " [CAP]" : ""));
        hudStats.setText(d.pwrW + " | S:" + dc(d.skinTempDc) + " B:" + dc(d.batTempDc) + " | " + d.cpuL + "/" + d.cpuB + "/" + d.cpuP);
    }

    private void removeOverlay() {
        if (hudRoot != null) {
            try { wm.removeView(hudRoot); } catch (Exception ignored) {}
            hudRoot = null;
        }
    }

    private static int clamp(int v, int lo, int hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    private static String dc(int v) {
        return v > 0 ? (v / 10) + "." + Math.abs(v % 10) + "°" : "--";
    }
}
