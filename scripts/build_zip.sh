#!/usr/bin/env sh
# Build a clean, lightweight AxManager/KSU/Magisk installable ZIP (only the 9 module files, LF-safe)
set -eu

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$ROOT_DIR"

VER="$(awk -F= '/^version=/{print $2; exit}' module.prop | tr -d '\r\n ')"
OUT_DIR="$ROOT_DIR/dist"
OUT_ZIP="$OUT_DIR/GT30PRO-CYBER-PRIME-v${VER}.zip"
STAGE_DIR="$OUT_DIR/.stage_$$"

mkdir -p "$OUT_DIR"
rm -rf "$STAGE_DIR" "$OUT_ZIP"
mkdir -p "$STAGE_DIR/webroot"

FILES="module.prop customize.sh service.sh action.sh uninstall.sh cyber_lib.sh cyber_ctl.sh games_extra.txt webroot/index.html"

for f in $FILES; do
    tr -d '\r' < "$f" > "$STAGE_DIR/$f"
    case "$f" in
        *.sh) chmod 755 "$STAGE_DIR/$f" 2>/dev/null || true ;;
        *)    chmod 644 "$STAGE_DIR/$f" 2>/dev/null || true ;;
    esac
done

if command -v zip >/dev/null 2>&1; then
    (
        cd "$STAGE_DIR"
        # shellcheck disable=SC2086
        zip -9 "$OUT_ZIP" $FILES
    )
elif command -v python3 >/dev/null 2>&1; then
    python3 - "$STAGE_DIR" "$OUT_ZIP" $FILES <<'PY'
import sys, zipfile
stage, out_zip = sys.argv[1], sys.argv[2]
files = sys.argv[3:]
with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
    for f in files:
        zf.write(f"{stage}/{f}", arcname=f)
print(f"Built {out_zip} ({len(files)} files)")
PY
else
    rm -rf "$STAGE_DIR"
    echo "Error: neither 'zip' nor 'python3' found." >&2
    exit 1
fi

rm -rf "$STAGE_DIR"
ls -lh "$OUT_ZIP"
