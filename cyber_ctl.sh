#!/system/bin/sh
# GT 30 PRO CYBER PRIME — cyber_ctl.sh (v2.0.0)
# Author: CYBERxEVO
# Thin POSIX wrapper delegating all CLI commands to native Rust engine cyber_prime_d.

STATE_DIR="/data/local/tmp/cyber_prime"
MODDIR=$(cat "$STATE_DIR/moddir.txt" 2>/dev/null)
BIN="$STATE_DIR/cyber_prime_d"
[ -x "$BIN" ] || BIN="${0%/*}/bin/cyber_prime_d"
if [ ! -x "$BIN" ] && [ -n "$MODDIR" ] && [ -x "$MODDIR/bin/cyber_prime_d" ]; then
    BIN="$MODDIR/bin/cyber_prime_d"
fi

if [ -x "$BIN" ]; then
    exec "$BIN" ctl "$@"
fi

printf 'ERR:CYBER_PRIME_D_MISSING\n'
exit 1
