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
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Lightweight Foreground Service providing:
 * 1) 100% silent native NotificationChannel HUD (no Termux:API needed)
 * 2) Heartbeat (app_alive.ts) so cyber_prime_d automatically silences shell_cmd duplicates
 * 3) Draggable translucent frosted-glass Floating HUD Overlay (Android 12+ FLAG_BLUR_BEHIND)
 */
public class HudOverlayService extends Service {
    public static final String CHANNEL_ID = "cyber_prime_silent_hud";
    public static final int NOTIF_ID = 2077;
    public static final String ACTION_START = "com.cyberxevo.cyberprime.START";
    public static final String ACTION_STOP = "com.cyberxevo.cyberprime.STOP";
    public static final String ACTION_REFRESH_THEME = "com.cyberxevo.cyberprime.THEME";
    public static final String ACTION_SET_OVERLAY = "com.cyberxevo.cyberprime.OVERLAY";
    public static final String EXTRA_OVERLAY = "overlay_enabled";

    private static final String PREF = "cyber_prime_prefs";
    private static final String KEY_OVERLAY = "overlay_enabled";
    private static final String KEY_X = "hud_x";
    private static final String KEY_Y = "hud_y";
    private static final String KEY_NOTIF_STYLE = "notif_style"; // COMPACT | FULL | EVENT

    private final Handler ui = new Handler(Looper.getMainLooper());
    private final ExecutorService bg = Executors.newSingleThreadExecutor();
    private WindowManager wm;
    private LinearLayout hudRoot;
    private TextView hudTitle, hudStats;
    private LinearLayout hudActions;
    private WindowManager.LayoutParams hudLp;
    private boolean expanded = false;
    private boolean running = false;
    private long lastHeartbeat = 0;

    private final Runnable tick = new Runnable() {
        @Override
        public void run() {
            if (!running) return;
            bg.execute(() -> {
                long now = System.currentTimeMillis();
                if (now - lastHeartbeat > 15_000L) {
                    lastHeartbeat = now;
                    ShellBridge.sendHeartbeat(HudOverlayService.this);
                }
                ShellBridge.StateData d = ShellBridge.readState();
                ui.post(() -> {
                    if (!running) return;
                    updateNotification(d);
                    updateOverlay(d);
                });
            });
            ui.postDelayed(this, 2000L);
        }
    };

    @Override
    public void onCreate() {
        super.onCreate();
        wm = (WindowManager) getSystemService(WINDOW_SERVICE);
        createSilentChannel();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        String act = intent != null ? intent.getAction() : ACTION_START;
        if (ACTION_STOP.equals(act)) {
            stopSelf();
            return START_NOT_STICKY;
        }
        if (ACTION_SET_OVERLAY.equals(act) && intent != null) {
            boolean en = intent.getBooleanExtra(EXTRA_OVERLAY, false);
            getSharedPreferences(PREF, MODE_PRIVATE).edit().putBoolean(KEY_OVERLAY, en).apply();
            if (en) ensureOverlay();
            else removeOverlay();
        }
        if (ACTION_REFRESH_THEME.equals(act)) {
            removeOverlay();
            if (isOverlayEnabled(this)) ensureOverlay();
        }

        if (!running) {
            running = true;
            ShellBridge.StateData initial = ShellBridge.readState();
            startForeground(NOTIF_ID, buildNotification(initial));
            if (isOverlayEnabled(this)) ensureOverlay();
            ui.removeCallbacks(tick);
            ui.post(tick);
        }
        return START_STICKY;
    }

    @Override
    public void onDestroy() {
        running = false;
        ui.removeCallbacks(tick);
        removeOverlay();
        bg.execute(() -> ShellBridge.clearHeartbeat(getApplicationContext()));
        bg.shutdown();
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    public static boolean isOverlayEnabled(Context ctx) {
        return ctx.getSharedPreferences(PREF, MODE_PRIVATE).getBoolean(KEY_OVERLAY, false);
    }

    public static String getNotifStyle(Context ctx) {
        return ctx.getSharedPreferences(PREF, MODE_PRIVATE).getString(KEY_NOTIF_STYLE, "FULL");
    }

    public static void setNotifStyle(Context ctx, String style) {
        ctx.getSharedPreferences(PREF, MODE_PRIVATE).edit().putString(KEY_NOTIF_STYLE, style).apply();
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
        PendingIntent pi = PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE);

        String title;
        String body;
        String style = getNotifStyle(this);

        if (!d.online) {
            title = "Cyber Prime · Standby";
            body = d.rawError.isEmpty() ? "Motor Rust en espera" : d.rawError;
        } else if ("game".equals(d.state)) {
            String boost = d.effCpuBoost ? " [BOOST]" : "";
            String trig = ("THERMAL_SAFE".equals(d.activeMode) && !"NONE".equals(d.lastTriggerLabel))
                ? " [Por:" + d.lastTriggerLabel + "]" : "";
            title = d.gameLabel + " · " + d.activeMode + trig + boost;
            if ("COMPACT".equals(style)) {
                body = (d.liveFps > 0 ? d.liveFps + " FPS · " : "") + d.pwrW + " · Skin " + dc(d.skinTempDc) + " · Bat " + dc(d.batTempDc);
            } else {
                body = (d.liveFps > 0 ? d.liveFps + " FPS" : "-- FPS")
                    + (d.p95Ms > 0 ? " (P95 " + (int) d.p95Ms + "ms)" : "")
                    + " | " + d.pwrW + " | Hz " + d.liveHz
                    + "\nSoC " + dc(d.socTempDc) + " · GPU " + dc(d.gpuTempDc) + " · Skin " + dc(d.skinTempDc) + " · Bat " + dc(d.batTempDc)
                    + "\nCPU L:" + d.cpuL + " B:" + d.cpuB + " P:" + d.cpuP + " MHz";
            }
        } else {
            title = "Cyber Prime · " + d.activeMode + " (Rust v" + d.version + ")";
            body = "Idle | " + d.pwrW + " | Skin " + dc(d.skinTempDc) + " · Bat " + dc(d.batTempDc) + " (" + d.batLevel + "%)";
        }

        return new Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_cyber)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(new Notification.BigTextStyle().bigText(body))
            .setContentIntent(pi)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build();
    }

    private void updateNotification(ShellBridge.StateData d) {
        NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
        if (nm != null) nm.notify(NOTIF_ID, buildNotification(d));
    }

    private void ensureOverlay() {
        if (hudRoot != null) return;
        if (!Settings.canDrawOverlays(this)) return;

        CyberTheme th = CyberTheme.load(this);
        float dp = getResources().getDisplayMetrics().density;

        hudRoot = new LinearLayout(this);
        hudRoot.setOrientation(LinearLayout.VERTICAL);
        hudRoot.setPadding((int) (10 * dp), (int) (7 * dp), (int) (10 * dp), (int) (7 * dp));
        hudRoot.setBackground(th.glassCard(14 * dp, CyberTheme.withAlpha(th.accent2, 180), Math.max(1, (int) (1.2f * dp)), true));

        hudTitle = new TextView(this);
        hudTitle.setTextColor(th.accent);
        hudTitle.setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f);
        hudTitle.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
        hudTitle.setText("CYBER PRIME · -- FPS");

        hudStats = new TextView(this);
        hudStats.setTextColor(th.text);
        hudStats.setTextSize(TypedValue.COMPLEX_UNIT_SP, 9.5f);
        hudStats.setTypeface(Typeface.MONOSPACE);
        hudStats.setText("W:-- | Skin:-- | L/B/P:--");

        hudActions = new LinearLayout(this);
        hudActions.setOrientation(LinearLayout.HORIZONTAL);
        hudActions.setPadding(0, (int) (6 * dp), 0, 0);
        hudActions.setVisibility(View.GONE);
        addMiniBtn(hudActions, "AUTO", th, () -> runAsync("set AUTO BALANCED"));
        addMiniBtn(hudActions, "ESP", th, () -> runAsync("set MANUAL ESPORTS"));
        addMiniBtn(hudActions, "BAL", th, () -> runAsync("set MANUAL BALANCED"));
        addMiniBtn(hudActions, "T-S", th, () -> runAsync("set MANUAL THERMAL_SAFE"));
        addMiniBtn(hudActions, "BST", th, () -> toggleBoost());

        hudRoot.addView(hudTitle);
        hudRoot.addView(hudStats);
        hudRoot.addView(hudActions);

        SharedPreferences sp = getSharedPreferences(PREF, MODE_PRIVATE);
        int savedX = sp.getInt(KEY_X, (int) (16 * dp));
        int savedY = sp.getInt(KEY_Y, (int) (96 * dp));

        int flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
            | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN;
        if (Build.VERSION.SDK_INT >= 31) {
            flags |= WindowManager.LayoutParams.FLAG_BLUR_BEHIND;
        }
        hudLp = new WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            flags,
            PixelFormat.TRANSLUCENT
        );
        if (Build.VERSION.SDK_INT >= 31) {
            hudLp.setBlurBehindRadius(22);
        }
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
                        hudLp.x = initX + (int) dx;
                        hudLp.y = initY + (int) dy;
                        try { wm.updateViewLayout(hudRoot, hudLp); } catch (Exception ignored) {}
                        return true;
                    case MotionEvent.ACTION_UP:
                        if (!moved) {
                            expanded = !expanded;
                            hudActions.setVisibility(expanded ? View.VISIBLE : View.GONE);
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
        } catch (Exception ignored) {
            hudRoot = null;
        }
    }

    private void addMiniBtn(LinearLayout parent, String label, CyberTheme th, Runnable onClick) {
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
        lp.setMarginEnd((int) (4 * dp));
        tv.setLayoutParams(lp);
        tv.setOnClickListener(v -> onClick.run());
        parent.addView(tv);
    }

    private void runAsync(String subCmd) {
        bg.execute(() -> ShellBridge.runCtl(getApplicationContext(), subCmd));
    }

    private void toggleBoost() {
        bg.execute(() -> {
            ShellBridge.StateData d = ShellBridge.readState();
            String next = "OFF".equals(d.xosCpuBoost) ? "GAME" : "OFF";
            ShellBridge.runCtl(getApplicationContext(), "set_cpuboost " + next);
        });
    }

    private void updateOverlay(ShellBridge.StateData d) {
        if (hudRoot == null) return;
        String fps = d.liveFps > 0 ? (d.liveFps + " FPS") : (d.liveHz + " Hz");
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

    private static String dc(int v) {
        return v > 0 ? (v / 10) + "." + Math.abs(v % 10) + "°" : "--";
    }
}
