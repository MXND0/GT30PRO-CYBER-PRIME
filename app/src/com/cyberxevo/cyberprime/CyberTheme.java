package com.cyberxevo.cyberprime;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;

/**
 * Cyberpunk glassmorphism color tokens matching the module WebUI themes.
 */
public final class CyberTheme {
    private static final String PREF = "cyber_prime_prefs";
    private static final String KEY_THEME = "theme_id";

    public final String id;
    public final String name;
    public final int bg;
    public final int orb1;
    public final int orb2;
    public final int glassBg;
    public final int glassBgStrong;
    public final int accent;
    public final int accent2;
    public final int warn;
    public final int text;
    public final int muted;

    private CyberTheme(String id, String name, int bg, int orb1, int orb2,
                       int glassBg, int glassBgStrong, int accent, int accent2, int warn, int text, int muted) {
        this.id = id;
        this.name = name;
        this.bg = bg;
        this.orb1 = orb1;
        this.orb2 = orb2;
        this.glassBg = glassBg;
        this.glassBgStrong = glassBgStrong;
        this.accent = accent;
        this.accent2 = accent2;
        this.warn = warn;
        this.text = text;
        this.muted = muted;
    }

    public static final CyberTheme[] ALL = new CyberTheme[] {
        new CyberTheme("night_city", "NIGHT CITY",
            0xFF06070C, 0x44FCEE0A, 0x3800F0FF, 0xAA10131F, 0xCC131728,
            0xFFFCEE0A, 0xFF00F0FF, 0xFFFF2A6D, 0xFFF3F7FF, 0xFF8C93AD),
        new CyberTheme("cyber_prime", "CYBER PRIME",
            0xFF050608, 0x40FF1744, 0x3400FF66, 0xAA0C0F14, 0xCC10151C,
            0xFF00FF66, 0xFFFF1744, 0xFFFFB300, 0xFFE6FFE9, 0xFF7C8B82),
        new CyberTheme("netrunner", "NETRUNNER",
            0xFF040810, 0x4000E5FF, 0x3664FFDA, 0xAA091322, 0xCC0D1A2E,
            0xFF00E5FF, 0xFF64FFDA, 0xFF5B9DFF, 0xFFE4F8FF, 0xFF7595AD),
        new CyberTheme("edgerunner", "EDGERUNNER",
            0xFF08050D, 0x40FF2A85, 0x30C8FF00, 0xAA140D20, 0xCC1A112B,
            0xFFFF2A85, 0xFFC8FF00, 0xFFFFAE00, 0xFFFCEBFF, 0xFF9B84AB),
        new CyberTheme("arasaka", "ARASAKA",
            0xFF070406, 0x42FF1E38, 0x30FFC857, 0xAA140B0F, 0xCC1C0F15,
            0xFFFFC857, 0xFFFF1E38, 0xFFFF6B35, 0xFFFFF1F2, 0xFF9C8086)
    };

    public static CyberTheme load(Context ctx) {
        SharedPreferences sp = ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE);
        String id = sp.getString(KEY_THEME, "night_city");
        for (CyberTheme t : ALL) {
            if (t.id.equals(id)) return t;
        }
        return ALL[0];
    }

    public static void save(Context ctx, String id) {
        ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit().putString(KEY_THEME, id).apply();
    }

    public static int withAlpha(int color, int alpha) {
        return Color.argb(alpha, Color.red(color), Color.green(color), Color.blue(color));
    }

    public GradientDrawable glassCard(float radiusPx, int strokeColor, int strokePx, boolean strong) {
        int base = strong ? 0xD80D111D : glassBg;
        int top = strong ? 0xE6182038 : withAlpha(glassBg, Math.min(240, Color.alpha(glassBg) + 22));
        GradientDrawable d = new GradientDrawable(
            GradientDrawable.Orientation.TOP_BOTTOM,
            new int[] { top, base }
        );
        d.setShape(GradientDrawable.RECTANGLE);
        d.setCornerRadius(radiusPx);
        d.setStroke(strokePx, strokeColor);
        return d;
    }

    public GradientDrawable pill(float radiusPx, int fill, int stroke, int strokePx) {
        GradientDrawable d = new GradientDrawable();
        d.setShape(GradientDrawable.RECTANGLE);
        d.setCornerRadius(radiusPx);
        d.setColor(fill);
        if (strokePx > 0) d.setStroke(strokePx, stroke);
        return d;
    }
}
