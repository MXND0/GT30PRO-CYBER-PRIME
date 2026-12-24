package com.cyberxevo.cyberprime;

import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;
import java.util.concurrent.Executors;

/**
 * Quick Settings Tile to cycle AUTO -> ESPORTS -> BALANCED -> THERMAL_SAFE from the shade.
 */
public class CyberTileService extends TileService {
    @Override
    public void onStartListening() {
        super.onStartListening();
        updateTile(ShellBridge.readState());
    }

    @Override
    public void onClick() {
        super.onClick();
        Executors.newSingleThreadExecutor().execute(() -> {
            ShellBridge.StateData d = ShellBridge.readState();
            String cmd;
            if ("AUTO".equals(d.controlMode)) {
                cmd = "set MANUAL ESPORTS";
            } else if ("ESPORTS".equals(d.activeMode)) {
                cmd = "set MANUAL BALANCED";
            } else if ("BALANCED".equals(d.activeMode)) {
                cmd = "set MANUAL THERMAL_SAFE";
            } else {
                cmd = "set AUTO BALANCED";
            }
            ShellBridge.runCtl(getApplicationContext(), cmd);
            ShellBridge.StateData after = ShellBridge.readState();
            getMainExecutor().execute(() -> updateTile(after));
        });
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
