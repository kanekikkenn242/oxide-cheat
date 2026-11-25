#!/usr/bin/env bash
# language: bash, file: scripts/build.sh
# builds the dylib with Theos and stages it in dist/.
set -euo pipefail

cd "$(dirname "$0")/.."

if [ -z "${THEOS:-}" ]; then
    echo "[!] THEOS is not set. export THEOS=$HOME/theos (or wherever it lives)."
    exit 1
fi
if [ ! -f vendor/lib/libdobby.a ] && grep -q 'DOCD_HAVE_DOBBY=1' Makefile; then
    echo "[!] vendor/lib/libdobby.a missing -- see vendor/README.md (or drop OCD_HAVE_DOBBY from Makefile)"
    exit 1
fi

make clean >/dev/null 2>&1 || true
make -j"$(sysctl -n hw.ncpu 2>/dev/null || nproc)"

DYLIB="$(find .theos/obj -name 'OxideCheat.dylib' -type f | head -n 1)"
if [ -z "$DYLIB" ]; then
    echo "[!] dylib not found under .theos/obj"
    exit 1
fi

mkdir -p dist
cp "$DYLIB" dist/OxideCheat.dylib
echo "[+] dist/OxideCheat.dylib"
