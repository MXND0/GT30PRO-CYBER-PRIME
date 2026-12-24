#!/system/bin/sh
# GT 30 PRO CYBER PRIME — service.sh (v2.0.0)
# Author: CYBERxEVO
# Launches the native ARM64 Rust daemon (cyber_prime_d).

MODDIR="${0%/*}"
STATE_DIR="/data/local/tmp/cyber_prime"
mkdir -p "$STATE_DIR" "$STATE_DIR/markers"
printf '%s\n' "$MODDIR" > "$STATE_DIR/moddir.txt" 2>/dev/null

if [ -f "$MODDIR/bin/cyber_prime_d" ]; then
    cp -f "$MODDIR/bin/cyber_prime_d" "$STATE_DIR/cyber_prime_d" 2>/dev/null
    chmod 755 "$STATE_DIR/cyber_prime_d" 2>/dev/null
fi
if [ -f "$MODDIR/cyber_ctl.sh" ]; then
    cp -f "$MODDIR/cyber_ctl.sh" "$STATE_DIR/cyber_ctl.sh" 2>/dev/null
    chmod 755 "$STATE_DIR/cyber_ctl.sh" 2>/dev/null
fi
if [ -f "$MODDIR/cyber_lib.sh" ]; then
    cp -f "$MODDIR/cyber_lib.sh" "$STATE_DIR/cyber_lib.sh" 2>/dev/null
    chmod 755 "$STATE_DIR/cyber_lib.sh" 2>/dev/null
fi
[ -s "$MODDIR/games_extra.txt" ] && cp -f "$MODDIR/games_extra.txt" "$STATE_DIR/games_extra.txt" 2>/dev/null

BIN="$STATE_DIR/cyber_prime_d"
[ -x "$BIN" ] || BIN="$MODDIR/bin/cyber_prime_d"

if [ -x "$BIN" ]; then
    exec "$BIN" daemon
fi

# Emergency fallback if native binary is missing
printf 'WARN: cyber_prime_d missing at %s\n' "$BIN" > "$STATE_DIR/engine_err.txt" 2>/dev/null
exit 1
