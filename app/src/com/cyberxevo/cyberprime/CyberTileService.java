package com.cyberxevo.cyberprime;

import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Quick Settings Tile to cycle AUTO -> ESPORTS -> BALANCED -> THERMAL_SAFE from the shade.
 */
public class CyberTileService extends TileService {
    private final ExecutorService bg = Executors.newSingleThreadExecutor();

    @Override
    public void onStartListening() {
        super.onStartListening();
        updateTile(ShellBridge.readState(this));
    }

    @Override
    public void onClick() {
        super.onClick();
        bg.execute(() -> {
            ShellBridge.StateData d = ShellBridge.readState(getApplicationContext());
            String cmd;
            String nextLabel;
            if ("AUTO".equals(d.controlMode)) {
                cmd = "set MANUAL ESPORTS";
                nextLabel = "ESPORTS...";
            } else if ("ESPORTS".equals(d.activeMode)) {
                cmd = "set MANUAL BALANCED";
                nextLabel = "BALANCED...";
            } else if ("BALANCED".equals(d.activeMode)) {
                cmd = "set MANUAL THERMAL_SAFE";
                nextLabel = "THERMAL_SAFE...";
            } else {
                cmd = "set AUTO BALANCED";
                nextLabel = "AUTO...";
            }
            ShellBridge.runCtl(getApplicationContext(), cmd);
            getMainExecutor().execute(() -> {
                Tile t = getQsTile();
                if (t != null) {
                    t.setLabel("Cyber Prime");
                    t.setSubtitle(nextLabel);
                    t.setState(Tile.STATE_ACTIVE);
                    t.updateTile();
                }
            });
            try { Thread.sleep(1500L); } catch (InterruptedException ignored) {}
            ShellBridge.StateData after = ShellBridge.readState(getApplicationContext());
            getMainExecutor().execute(() -> updateTile(after));
        });
    }

    @Override
    public void onDestroy() {
        bg.shutdownNow();
        super.onDestroy();
    }

    private void updateTile(ShellBridge.StateData d) {
        Tile t = getQsTile();
        if (t == null) return;
        t.setLabel("Cyber Prime");
        t.setSubtitle(d.online ? d.activeMode : "OFFLINE");
        t.setState(d.online ? Tile.STATE_ACTIVE : Tile.STATE_INACTIVE);
        t.updateTile();
    }
}
