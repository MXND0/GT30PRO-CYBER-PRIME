package com.cyberxevo.cyberprime;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

/**
 * Lightweight sync trigger invoked by cyber_prime_d (uid=2000) so the Cyber Prime
 * silent notification & heartbeat stay fresh even when XOS Game Mode pauses app timers.
 */
public class StateReceiver extends BroadcastReceiver {
    public static final String ACTION_SYNC = "com.cyberxevo.cyberprime.SYNC";

    @Override
    public void onReceive(Context context, Intent intent) {
        if (intent == null || !ACTION_SYNC.equals(intent.getAction())) return;
        Log.i("CyberPrime", "StateReceiver onReceive SYNC");
        HudOverlayService.syncFromReceiver(context.getApplicationContext());
    }
}
