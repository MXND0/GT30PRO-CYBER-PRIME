package com.cyberxevo.cyberprime;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RadialGradient;
import android.graphics.RenderEffect;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Cyber Prime — Lightweight Glassmorphism Companion App for GT 30 PRO CYBER PRIME v2.0.0.
 * Provides silent native Notification HUD, draggable blurred Floating Overlay,
 * Quick Settings Tile, Mode Switcher, XOS CPU Boost, and Notification Handoff control.
 */
public class MainActivity extends Activity {
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final ExecutorService bg = Executors.newSingleThreadExecutor();
    private CyberTheme theme;
    private float dp;

    private TextView badgeStatus, txtMode, txtFps, txtPower, txtTemps, txtClocks, txtGame;
    private TextView txtBridgeInfo;
    private TextView btnAuto, btnEsp, btnBal, btnTs;
    private TextView btnBOff, btnBEsp, btnBGame;
    private TextView btnNsAuto, btnNsApp, btnNsShell, btnNsBoth, btnNsOff;
    private TextView btnStyleFull, btnStyleCompact;
    private TextView btnHudService, btnOverlay;
    private FrameLayout rootFrame;
    private ScrollView scrollView;

    private final Runnable refresher = new Runnable() {
        @Override
        public void run() {
            bg.execute(() -> {
                ShellBridge.StateData d = ShellBridge.readState(MainActivity.this);
                ui.post(() -> renderState(d));
            });
            ui.postDelayed(this, 2200L);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        dp = getResources().getDisplayMetrics().density;
        theme = CyberTheme.load(this);

        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[] { Manifest.permission.POST_NOTIFICATIONS }, 101);
        }
        buildUi();
        bg.execute(() -> ShellBridge.sendHeartbeat(getApplicationContext()));
        startHudService(false);
    }

    @Override
    protected void onResume() {
        super.onResume();
        ui.removeCallbacks(refresher);
        ui.post(refresher);
    }

    @Override
    protected void onPause() {
        ui.removeCallbacks(refresher);
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        bg.shutdown();
        super.onDestroy();
    }

    private void buildUi() {
        rootFrame = new FrameLayout(this);
        rootFrame.setBackgroundColor(theme.bg);

        // Glowing neon orb backdrop blurred with RenderEffect on Android 12+ for real glassmorphism depth
        OrbBackdropView orbs = new OrbBackdropView(this, theme);
        if (Build.VERSION.SDK_INT >= 31) {
            orbs.setRenderEffect(RenderEffect.createBlurEffect(90f, 90f, Shader.TileMode.CLAMP));
        }
        rootFrame.addView(orbs, new FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        scrollView = new ScrollView(this);
        scrollView.setVerticalScrollBarEnabled(false);

        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        int pad = (int) (16 * dp);
        content.setPadding(pad, (int) (42 * dp), pad, (int) (36 * dp));

        // Header
        LinearLayout header = new LinearLayout(this);
        header.setOrientation(LinearLayout.HORIZONTAL);
        header.setGravity(Gravity.CENTER_VERTICAL);
        header.setPadding(0, 0, 0, (int) (12 * dp));

        LinearLayout titleCol = new LinearLayout(this);
        titleCol.setOrientation(LinearLayout.VERTICAL);
        titleCol.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));

        TextView title = label("CYBER PRIME", 22, theme.accent, true);
        TextView sub = label("GT 30 PRO · Companion HUD v2.0.1", 10.5f, theme.muted, false);
        titleCol.addView(title);
        titleCol.addView(sub);

        badgeStatus = pillBtn("CHECKING", theme.warn, false, null);
        header.addView(titleCol);
        header.addView(badgeStatus);
        content.addView(header);

        // Card 1: Live Glass Telemetry
        LinearLayout telCard = glassSection("TELEMETRÍA EN VIVO (RUST ENGINE)", theme.accent2);
        txtMode = label("MODO: --", 14, theme.accent, true);
        txtGame = label("Juego: --", 11, theme.text, false);
        txtFps = label("FPS: --  |  Hz: --", 12, theme.accent2, true);
        txtPower = label("Consumo: --", 11, theme.text, false);
        txtTemps = label("SoC: -- · GPU: -- · Skin: -- · Bat: --", 10.5f, theme.muted, false);
        txtClocks = label("CPU L:-- · B:-- · P:-- MHz", 10.5f, theme.muted, false);
        telCard.addView(txtMode);
        telCard.addView(spacer(3));
        telCard.addView(txtGame);
        telCard.addView(spacer(6));
        telCard.addView(txtFps);
        telCard.addView(spacer(3));
        telCard.addView(txtPower);
        telCard.addView(spacer(3));
        telCard.addView(txtTemps);
        telCard.addView(spacer(2));
        telCard.addView(txtClocks);
        content.addView(telCard);

        // Card 2: Mode Switcher
        LinearLayout modeCard = glassSection("PERFIL DE RENDIMIENTO", theme.accent);
        LinearLayout row1 = row();
        btnAuto = eqBtn("AUTO-PILOT", () -> sendCtl("set AUTO BALANCED"));
        btnEsp = eqBtn("ESPORTS", () -> sendCtl("set MANUAL ESPORTS"));
        row1.addView(btnAuto); row1.addView(hSpace(8)); row1.addView(btnEsp);
        LinearLayout row2 = row();
        btnBal = eqBtn("BALANCED", () -> sendCtl("set MANUAL BALANCED"));
        btnTs = eqBtn("T-SAFE", () -> sendCtl("set MANUAL THERMAL_SAFE"));
        row2.addView(btnBal); row2.addView(hSpace(8)); row2.addView(btnTs);
        modeCard.addView(row1); modeCard.addView(spacer(8)); modeCard.addView(row2);
        content.addView(modeCard);

        // Card 3: XOS CPU Boost (verified on Blood Strike)
        LinearLayout boostCard = glassSection("XOS CPU BOOST (tran_cpupower_mode)", theme.warn);
        boostCard.addView(label("Verificado en Blood Strike: clava Little en 2.2 GHz (+0.4W). Auto-OFF en T-SAFE.", 9.8f, theme.muted, false));
        boostCard.addView(spacer(6));
        LinearLayout bRow = row();
        btnBOff = eqBtn("OFF", () -> sendCtl("set_cpuboost OFF"));
        btnBEsp = eqBtn("ESPORTS", () -> sendCtl("set_cpuboost ESPORTS"));
        btnBGame = eqBtn("PARTIDA", () -> sendCtl("set_cpuboost GAME"));
        bRow.addView(btnBOff); bRow.addView(hSpace(6)); bRow.addView(btnBEsp); bRow.addView(hSpace(6)); bRow.addView(btnBGame);
        boostCard.addView(bRow);
        content.addView(boostCard);

        // Card 4: Floating HUD & Silent Notifications
        LinearLayout hudCard = glassSection("HUD FLOTANTE Y NOTIFICACIONES", theme.accent2);
        LinearLayout hRow = row();
        btnHudService = eqBtn("NOTIF SILENC.: ON", () -> {
            startHudService(false);
            toast("Servicio de notificación activo");
        });
        btnOverlay = eqBtn("HUD FLOTANTE", this::toggleOverlay);
        hRow.addView(btnHudService); hRow.addView(hSpace(8)); hRow.addView(btnOverlay);
        hudCard.addView(hRow);
        hudCard.addView(spacer(8));
        hudCard.addView(label("Estilo de notificación nativa:", 10, theme.muted, false));
        hudCard.addView(spacer(4));
        LinearLayout stRow = row();
        btnStyleFull = eqBtn("DETALLADA", () -> {
            HudOverlayService.setNotifStyle(this, "FULL");
            renderStyleBtns();
            toast("Notificación detallada");
        });
        btnStyleCompact = eqBtn("COMPACTA", () -> {
            HudOverlayService.setNotifStyle(this, "COMPACT");
            renderStyleBtns();
            toast("Notificación compacta");
        });
        stRow.addView(btnStyleFull); stRow.addView(hSpace(8)); stRow.addView(btnStyleCompact);
        hudCard.addView(stRow);

        hudCard.addView(spacer(10));
        hudCard.addView(label("Fuente de notificación (handoff App ↔ Shell):", 10, theme.muted, false));
        hudCard.addView(spacer(4));
        LinearLayout ns1 = row();
        btnNsAuto = eqBtn("AUTO", () -> sendCtl("notif_src AUTO"));
        btnNsApp = eqBtn("SOLO APP", () -> sendCtl("notif_src APP"));
        btnNsShell = eqBtn("SOLO SHELL", () -> sendCtl("notif_src SHELL"));
        ns1.addView(btnNsAuto); ns1.addView(hSpace(6)); ns1.addView(btnNsApp); ns1.addView(hSpace(6)); ns1.addView(btnNsShell);
        LinearLayout ns2 = row();
        btnNsBoth = eqBtn("AMBAS", () -> sendCtl("notif_src BOTH"));
        btnNsOff = eqBtn("OFF", () -> sendCtl("notif_src OFF"));
        ns2.addView(btnNsBoth); ns2.addView(hSpace(6)); ns2.addView(btnNsOff);
        hudCard.addView(ns1); hudCard.addView(spacer(6)); hudCard.addView(ns2);
        content.addView(hudCard);

        // Card 5: Theme selector
        LinearLayout thCard = glassSection("TEMA GLASSMORPHISM", theme.accent);
        LinearLayout thRow = new LinearLayout(this);
        thRow.setOrientation(LinearLayout.HORIZONTAL);
        for (CyberTheme t : CyberTheme.ALL) {
            TextView chip = new TextView(this);
            chip.setText(t.name.split(" ")[0]);
            chip.setTextColor(t.accent);
            chip.setTextSize(TypedValue.COMPLEX_UNIT_SP, 9.2f);
            chip.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
            chip.setPadding((int) (8 * dp), (int) (7 * dp), (int) (8 * dp), (int) (7 * dp));
            boolean sel = t.id.equals(theme.id);
            chip.setBackground(t.pill(10 * dp, CyberTheme.withAlpha(t.accent, sel ? 70 : 22), t.accent, Math.max(1, (int) ((sel ? 1.8f : 1f) * dp))));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lp.setMarginEnd((int) (6 * dp));
            chip.setLayoutParams(lp);
            chip.setOnClickListener(v -> {
                CyberTheme.save(this, t.id);
                theme = t;
                Intent refresh = new Intent(this, HudOverlayService.class);
                refresh.setAction(HudOverlayService.ACTION_REFRESH_THEME);
                startForegroundService(refresh);
                buildUi();
                bg.execute(() -> {
                    ShellBridge.StateData d = ShellBridge.readState(MainActivity.this);
                    ui.post(() -> renderState(d));
                });
            });
            thRow.addView(chip);
        }
        android.widget.HorizontalScrollView hsv = new android.widget.HorizontalScrollView(this);
        hsv.setHorizontalScrollBarEnabled(false);
        hsv.addView(thRow);
        thCard.addView(hsv);
        content.addView(thCard);

        // Card 6: IPC bridge status
        LinearLayout infoCard = glassSection("ENLACE IPC (APP ↔ MOTOR RUST)", theme.muted);
        txtBridgeInfo = label("● Comprobando enlace IPC...", 10, theme.warn, false);
        infoCard.addView(txtBridgeInfo);
        infoCard.addView(spacer(6));
        TextView stopBtn = pillBtn("DETENER HUD Y NOTIFICACIÓN", theme.warn, false, v -> {
            HudOverlayService.setOverlayEnabled(this, false);
            Intent stop = new Intent(this, HudOverlayService.class);
            stop.setAction(HudOverlayService.ACTION_STOP);
            startService(stop);
            renderOverlayBtn();
            toast("Cyber Prime HUD detenido");
        });
        infoCard.addView(stopBtn);
        content.addView(infoCard);

        scrollView.addView(content);
        rootFrame.addView(scrollView);
        setContentView(rootFrame);
        renderStyleBtns();
        renderOverlayBtn();
    }

    private void startHudService(boolean forceOverlay) {
        Intent i = new Intent(this, HudOverlayService.class);
        i.setAction(forceOverlay ? HudOverlayService.ACTION_SET_OVERLAY : HudOverlayService.ACTION_START);
        if (forceOverlay) i.putExtra(HudOverlayService.EXTRA_OVERLAY, true);
        startForegroundService(i);
    }

    private void toggleOverlay() {
        if (!Settings.canDrawOverlays(this)) {
            Intent perm = new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:" + getPackageName()));
            startActivity(perm);
            toast("Activa 'Mostrar sobre otras apps' para el HUD flotante");
            return;
        }
        boolean next = !HudOverlayService.isOverlayEnabled(this);
        HudOverlayService.setOverlayEnabled(this, next);
        Intent i = new Intent(this, HudOverlayService.class);
        i.setAction(HudOverlayService.ACTION_SET_OVERLAY);
        i.putExtra(HudOverlayService.EXTRA_OVERLAY, next);
        startForegroundService(i);
        toast(next ? "HUD flotante ACTIVADO (arrastra, toca o cierra con ×)" : "HUD flotante desactivado");
        renderOverlayBtn();
        ui.postDelayed(this::renderOverlayBtn, 250);
    }

    private void sendCtl(String args) {
        bg.execute(() -> {
            String res = ShellBridge.runCtl(getApplicationContext(), args);
            ui.post(() -> toast("OK:QUEUED".equals(res) ? "Aplicando: " + args + "..." : res));
        });
        for (long delay : new long[] { 1300L, 2700L }) {
            ui.postDelayed(() -> {
                if (isFinishing() || isDestroyed() || bg.isShutdown()) return;
                bg.execute(() -> {
                    ShellBridge.StateData d = ShellBridge.readState(MainActivity.this);
                    ui.post(() -> {
                        if (!isFinishing() && !isDestroyed()) renderState(d);
                    });
                });
            }, delay);
        }
    }

    private void renderState(ShellBridge.StateData d) {
        if (badgeStatus == null) return;
        badgeStatus.setText(d.online ? "● ONLINE" : "● OFFLINE");
        int bCol = d.online ? theme.accent : theme.warn;
        badgeStatus.setTextColor(bCol);
        badgeStatus.setBackground(theme.pill(12 * dp, CyberTheme.withAlpha(bCol, 38), bCol, Math.max(1, (int) dp)));

        String trig = ("THERMAL_SAFE".equals(d.activeMode) && !"NONE".equals(d.lastTriggerLabel))
            ? " [Por:" + d.lastTriggerLabel + "]" : "";
        txtMode.setText("MODO: " + d.activeMode + trig + " [" + d.controlMode + "]");
        txtGame.setText("game".equals(d.state)
            ? ("Juego: " + d.gameLabel + " [" + d.gameClass + "]" + (d.effCpuBoost ? " · ⚡BOOST" : ""))
            : "Estado: IDLE (en espera de juego)");
        txtFps.setText("FPS: " + (d.liveFps > 0 ? d.liveFps : "--")
            + "  |  Hz: " + (d.liveHz > 0 ? d.liveHz : "--")
            + (d.p95Ms > 0 ? "  |  P95: " + (int) d.p95Ms + "ms" : ""));
        txtPower.setText("Potencia: " + d.pwrW + " (" + d.pwrMa + " mA) · " + d.pwrMode + " " + d.batLevel + "%"
            + (d.xosBypass ? " [BYPASS]" : "") + (d.xosRrCap ? " [XOS-CAP]" : ""));
        txtTemps.setText("SoC " + dc(d.socTempDc) + " · GPU " + dc(d.gpuTempDc) + " · Skin " + dc(d.skinTempDc) + " · Bat " + dc(d.batTempDc));
        txtClocks.setText("CPU L:" + d.cpuL + " · B:" + d.cpuB + " · P:" + d.cpuP + " MHz  |  HAL: " + d.thermalTag);

        styleEq(btnAuto, "AUTO".equals(d.controlMode), theme.accent);
        styleEq(btnEsp, "MANUAL".equals(d.controlMode) && "ESPORTS".equals(d.activeMode), theme.accent);
        styleEq(btnBal, "MANUAL".equals(d.controlMode) && "BALANCED".equals(d.activeMode), theme.accent);
        styleEq(btnTs, "MANUAL".equals(d.controlMode) && "THERMAL_SAFE".equals(d.activeMode), theme.warn);

        styleEq(btnBOff, "OFF".equals(d.xosCpuBoost), theme.accent2);
        styleEq(btnBEsp, "ESPORTS".equals(d.xosCpuBoost), theme.warn);
        styleEq(btnBGame, "GAME".equals(d.xosCpuBoost), theme.warn);

        styleEq(btnNsAuto, "AUTO".equals(d.notifSrc), theme.accent2);
        styleEq(btnNsApp, "APP".equals(d.notifSrc), theme.accent2);
        styleEq(btnNsShell, "SHELL".equals(d.notifSrc), theme.accent2);
        styleEq(btnNsBoth, "BOTH".equals(d.notifSrc), theme.accent2);
        styleEq(btnNsOff, "OFF".equals(d.notifSrc), theme.warn);

        if (txtBridgeInfo != null) {
            if (d.online && d.ipcLinked) {
                String age = d.stateAgeSec >= 0 ? (" · hace " + d.stateAgeSec + "s") : "";
                txtBridgeInfo.setText("● Puente IPC activo (Cyber Prime ↔ Rust v" + d.version + ")" + age
                    + (d.appAlive ? "\n● Heartbeat recibido por el demonio (shell silenciado en AUTO)." : "\n● Enviando heartbeat al demonio..."));
                txtBridgeInfo.setTextColor(d.stateAgeSec <= 25 ? theme.accent : theme.warn);
            } else {
                txtBridgeInfo.setText("● Sin enlace IPC todavía. Instala o reinicia el módulo v2.0.0-fix en AxManager para activar el espejo seguro de state.json.");
                txtBridgeInfo.setTextColor(theme.warn);
            }
        }

        renderStyleBtns();
        renderOverlayBtn();
    }

    private void renderStyleBtns() {
        String s = HudOverlayService.getNotifStyle(this);
        styleEq(btnStyleFull, "FULL".equals(s), theme.accent2);
        styleEq(btnStyleCompact, "COMPACT".equals(s), theme.accent2);
    }

    private void renderOverlayBtn() {
        boolean on = HudOverlayService.isOverlayEnabled(this) && Settings.canDrawOverlays(this);
        btnOverlay.setText(on ? "HUD FLOTANTE: ON" : "HUD FLOTANTE: OFF");
        styleEq(btnOverlay, on, theme.accent);
    }

    private void styleEq(TextView tv, boolean active, int col) {
        tv.setTextColor(active ? col : theme.text);
        tv.setBackground(theme.pill(11 * dp,
            active ? CyberTheme.withAlpha(col, 62) : CyberTheme.withAlpha(theme.text, 14),
            active ? col : CyberTheme.withAlpha(theme.text, 48),
            Math.max(1, (int) ((active ? 1.5f : 1f) * dp))));
    }

    private LinearLayout glassSection(String heading, int strokeAccent) {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        int p = (int) (14 * dp);
        box.setPadding(p, p, p, p);
        box.setBackground(theme.glassCard(18 * dp, CyberTheme.withAlpha(strokeAccent, 95), Math.max(1, (int) dp), false));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.bottomMargin = (int) (12 * dp);
        box.setLayoutParams(lp);
        TextView h = label(heading, 10, strokeAccent, true);
        h.setPadding(0, 0, 0, (int) (8 * dp));
        box.addView(h);
        return box;
    }

    private TextView label(String text, float sp, int color, boolean bold) {
        TextView tv = new TextView(this);
        tv.setText(text);
        tv.setTextColor(color);
        tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        tv.setTypeface(Typeface.MONOSPACE, bold ? Typeface.BOLD : Typeface.NORMAL);
        return tv;
    }

    private TextView eqBtn(String text, Runnable onClick) {
        TextView tv = new TextView(this);
        tv.setText(text);
        tv.setGravity(Gravity.CENTER);
        tv.setTextColor(theme.text);
        tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f);
        tv.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
        tv.setPadding((int) (8 * dp), (int) (11 * dp), (int) (8 * dp), (int) (11 * dp));
        tv.setBackground(theme.pill(11 * dp, CyberTheme.withAlpha(theme.text, 14), CyberTheme.withAlpha(theme.text, 48), Math.max(1, (int) dp)));
        tv.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        tv.setOnClickListener(v -> onClick.run());
        return tv;
    }

    private TextView pillBtn(String text, int col, boolean filled, View.OnClickListener onClick) {
        TextView tv = new TextView(this);
        tv.setText(text);
        tv.setGravity(Gravity.CENTER);
        tv.setTextColor(col);
        tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 10);
        tv.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
        tv.setPadding((int) (10 * dp), (int) (6 * dp), (int) (10 * dp), (int) (6 * dp));
        tv.setBackground(theme.pill(12 * dp, CyberTheme.withAlpha(col, filled ? 70 : 30), col, Math.max(1, (int) dp)));
        if (onClick != null) tv.setOnClickListener(onClick);
        return tv;
    }

    private LinearLayout row() {
        LinearLayout r = new LinearLayout(this);
        r.setOrientation(LinearLayout.HORIZONTAL);
        return r;
    }

    private View spacer(int heightDp) {
        View v = new View(this);
        v.setLayoutParams(new LinearLayout.LayoutParams(1, (int) (heightDp * dp)));
        return v;
    }

    private View hSpace(int widthDp) {
        View v = new View(this);
        v.setLayoutParams(new LinearLayout.LayoutParams((int) (widthDp * dp), 1));
        return v;
    }

    private void toast(String msg) {
        Toast.makeText(this, msg, Toast.LENGTH_SHORT).show();
    }

    private static String dc(int v) {
        return v > 0 ? (v / 10) + "." + Math.abs(v % 10) + "°" : "--";
    }

    private static final class OrbBackdropView extends View {
        private final CyberTheme th;
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);

        OrbBackdropView(Activity ctx, CyberTheme th) {
            super(ctx);
            this.th = th;
        }

        @Override
        protected void onDraw(Canvas canvas) {
            int w = getWidth(), h = getHeight();
            if (w <= 0 || h <= 0) return;
            paint.setShader(new RadialGradient(w * 0.15f, h * 0.14f, w * 0.65f, th.orb1, 0x00000000, Shader.TileMode.CLAMP));
            canvas.drawCircle(w * 0.15f, h * 0.14f, w * 0.65f, paint);

            paint.setShader(new RadialGradient(w * 0.88f, h * 0.42f, w * 0.7f, th.orb2, 0x00000000, Shader.TileMode.CLAMP));
            canvas.drawCircle(w * 0.88f, h * 0.42f, w * 0.7f, paint);

            paint.setShader(new RadialGradient(w * 0.3f, h * 0.85f, w * 0.6f, CyberTheme.withAlpha(th.warn, 48), 0x00000000, Shader.TileMode.CLAMP));
            canvas.drawCircle(w * 0.3f, h * 0.85f, w * 0.6f, paint);
        }
    }
}
