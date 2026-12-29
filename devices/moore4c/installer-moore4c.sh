#!/bin/sh
# Zero3 Moore 4c one-click download + inactive install (runs on the device).
# Usage: sh installer-moore4c.sh [--check]
# The release boot switch is never changed here; activation stays manual.
set -eu
CHECK=0
case "${1:-}" in --check) CHECK=1;; '') ;; *) echo 'Usage: sh installer-moore4c.sh [--check]'; exit 2;; esac
G=snailll2/zero3-firmware
REF=3.0
BASE="${Z3_RELEASE_BASE:-https://github.com/$G/releases/download}"
CUR=''
for p in /usr/bin/curl /bin/curl /usr/local/bin/curl; do
    if [ -x "$p" ]; then CUR=$p; break; fi
done
if [ -z "$CUR" ]; then command -v wget >/dev/null 2>&1 || { echo 'No curl/wget available.'; exit 3; }; fi
command -v sha256sum >/dev/null 2>&1 || { echo 'Missing sha256sum.'; exit 3; }
TMP=$(mktemp -d /tmp/z3-moore4c.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
fetch() {
    url=$1; dest=$2
    if [ -n "$CUR" ]; then
        "$CUR" -fkL --connect-timeout 5 --max-time 300 "$url" -o "$dest"
    else
        wget -T 300 -O "$dest" "$url"
    fi
}
VERSION_JSON="$TMP/version.json"
fetch "https://raw.githubusercontent.com/$G/$REF/devices/moore4c/version.json?t=$(date +%s)" "$VERSION_JSON"
VER=$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$VERSION_JSON" | head -n 1)
[ -n "$VER" ] || { echo 'Cannot read version from version.json'; exit 4; }
FILE="zero3-moore4c-$VER.tar.gz"
TAG="v$(printf '%s' "$VER" | tr '+' '-')"
echo "[*] Zero3 Moore 4c $VER ($FILE)"
if [ "$CHECK" = 1 ]; then
    echo "[+] Check complete; no installation performed."
    exit 0
fi
# 固件包优先取分支 devices/moore4c/release/(不依赖 GitHub Release),失败再走 Release 资产。
RAW="https://raw.githubusercontent.com/$G/$REF/devices/moore4c/release"
fetch "$RAW/$FILE" "$TMP/$FILE" || fetch "$BASE/$TAG/$FILE" "$TMP/$FILE"
fetch "$RAW/$FILE.sha256" "$TMP/$FILE.sha256" || fetch "$BASE/$TAG/$FILE.sha256" "$TMP/$FILE.sha256"
WANT=$(awk '{print $1}' "$TMP/$FILE.sha256")
GOT=$(sha256sum "$TMP/$FILE" | awk '{print $1}')
[ "$GOT" = "$WANT" ] || { echo 'SHA256 mismatch; abort.'; exit 5; }
fetch "https://raw.githubusercontent.com/$G/$REF/devices/moore4c/install-inactive.sh?t=$(date +%s)" "$TMP/install-inactive.sh"
sh "$TMP/install-inactive.sh" "$WANT" < "$TMP/$FILE"
