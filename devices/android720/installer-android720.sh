#!/bin/sh
# Zero3 Android720 one-click APK install from the 3.0 release repo (host side).
# Usage: sh installer-android720.sh [--check]
# Env: Z3_RELEASE_BASE (default https://github.com/snailll2/zero3-firmware/releases/download),
#      Z3_GITHUB_PROXIES / Z3_GITHUB_PROXY (optional raw GitHub proxies).
set -eu
CHECK=0
case "${1:-}" in --check) CHECK=1;; '') ;; *) echo 'Usage: sh installer-android720.sh [--check]'; exit 2;; esac
G=snailll2/zero3-firmware
REF=3.0
command -v curl >/dev/null 2>&1 || { echo 'curl is required.'; exit 3; }
command -v sha256sum >/dev/null 2>&1 || { echo 'sha256sum is required.'; exit 3; }
if [ "$CHECK" != 1 ]; then
    command -v adb >/dev/null 2>&1 || { echo 'adb is required for installing the APK.'; exit 3; }
fi
TMP=$(mktemp -d "${TMPDIR:-/tmp}/z3-android.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
SOURCES='https://raw.githubusercontent.com/'"$G/$REF"
CUSTOM="${Z3_GITHUB_PROXIES:-} ${Z3_GITHUB_PROXY:-}"
set -f
for proxy in $CUSTOM; do
    case "$proxy" in
        https://?*|http://?*) SOURCES="${proxy%/}/https://raw.githubusercontent.com/$G/$REF
$SOURCES" ;;
        *) echo 'GitHub proxies must start with http:// or https://' >&2; exit 2;;
    esac
done
set +f
fetch_raw() {
    rel=$1; dest=$2
    for base in $SOURCES; do
        if curl -fsSL --connect-timeout 5 --max-time 60 "$base/$rel?t=$(date +%s)" -o "$dest.part"; then
            mv -f "$dest.part" "$dest"
            return 0
        fi
        rm -f "$dest.part"
    done
    return 1
}
fetch_raw devices/android720/version.json "$TMP/version.json" || { echo 'Cannot fetch version.json' >&2; exit 4; }
VER=$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$TMP/version.json" | head -n 1)
[ -n "$VER" ] || { echo 'Cannot read version from version.json' >&2; exit 4; }
FILE="zero3-android720-$VER.apk"
TAG="v$(printf '%s' "$VER" | tr '+' '-')"
echo "[*] Zero3 Android720 $VER ($FILE)"
[ "$CHECK" = 1 ] && { echo '[+] Check complete; no installation performed.'; exit 0; }
BASE="${Z3_RELEASE_BASE:-https://github.com/$G/releases/download}"
# APK 优先取分支 devices/android720/release/(不依赖 GitHub Release),失败再走 Release 资产。
RAW="https://raw.githubusercontent.com/$G/$REF/devices/android720/release"
curl -fsSL --connect-timeout 5 --max-time 300 "$RAW/$FILE" -o "$TMP/$FILE" \
    || curl -fsSL --connect-timeout 5 --max-time 300 "$BASE/$TAG/$FILE" -o "$TMP/$FILE" \
    || { echo 'APK download failed' >&2; exit 5; }
curl -fsSL --connect-timeout 5 --max-time 60 "$RAW/$FILE.sha256" -o "$TMP/$FILE.sha256" \
    || curl -fsSL --connect-timeout 5 --max-time 60 "$BASE/$TAG/$FILE.sha256" -o "$TMP/$FILE.sha256" \
    || { echo 'APK checksum download failed' >&2; exit 5; }
WANT=$(awk '{print $1}' "$TMP/$FILE.sha256")
GOT=$(sha256sum "$TMP/$FILE" | awk '{print $1}')
[ "$GOT" = "$WANT" ] || { echo 'SHA256 mismatch; abort.' >&2; exit 5; }
adb install -r "$TMP/$FILE"
