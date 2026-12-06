#!/usr/bin/env sh
# Build a clean, lightweight AxManager/KSU/Magisk installable ZIP (only the 9 module files)
set -eu

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$ROOT_DIR"

VER="$(awk -F= '/^version=/{print $2; exit}' module.prop | tr -d '\r\n ')"
OUT_DIR="$ROOT_DIR/dist"
OUT_ZIP="$OUT_DIR/GT30PRO-CYBER-PRIME-v${VER}.zip"

mkdir -p "$OUT_DIR"
rm -f "$OUT_ZIP"

FILES="module.prop customize.sh service.sh action.sh uninstall.sh cyber_lib.sh cyber_ctl.sh games_extra.txt webroot/index.html"

if command -v zip >/dev/null 2>&1; then
    # shellcheck disable=SC2086
    zip -9 "$OUT_ZIP" $FILES
elif command -v python3 >/dev/null 2>&1; then
    python3 - "$OUT_ZIP" $FILES <<'PY'
import sys, zipfile
out_zip = sys.argv[1]
files = sys.argv[2:]
with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
    for f in files:
        zf.write(f, arcname=f)
print(f"Built {out_zip} ({len(files)} files)")
PY
else
    echo "Error: neither 'zip' nor 'python3' found." >&2
    exit 1
fi

ls -lh "$OUT_ZIP"
