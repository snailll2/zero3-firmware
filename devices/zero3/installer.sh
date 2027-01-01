#!/bin/sh
# Zero3 3.0 one-click NX5 installer: fetch the current 3.0 installer and its
# matching release payload, verify SHA-256, install and reboot.
# Usage: sh installer.sh [--check]
# Env: Z3_GITHUB_PROXY / Z3_GITHUB_PROXIES (also NX5_GITHUB_PROXY for legacy),
#      Z3_BOOTSTRAP_DIR (default /data/zero3/staging/installer).
set -eu
CHECK=0
case "${1:-}" in --check) CHECK=1;; '') ;; *) echo 'Usage: sh installer.sh [--check]'; exit 2;; esac
DIR=${Z3_BOOTSTRAP_DIR:-/data/zero3/staging/installer}
# Staging must hold the envelope AND its unwrapped payload at once (~2x the
# package size). /tmp is tmpfs on NX5 (~44MB) and keeps that pressure off
# /data, which on fully provisioned panels only has ~16MB free; prefer it
# whenever it has more room than /data. Z3_BOOTSTRAP_DIR still overrides.
if [ -z "${Z3_BOOTSTRAP_DIR:-}" ]; then
    data_free=$(df -k /data 2>/dev/null | awk 'END{print $4}')
    tmp_free=$(df -k /tmp 2>/dev/null | awk 'END{print $4}')
    if [ -n "${data_free:-}" ] && [ -n "${tmp_free:-}" ] && [ "$tmp_free" -gt "$data_free" ]; then
        DIR=/tmp/.z3-installer
    fi
fi
mkdir -p "$DIR/devices/zero3/release"
cd "$DIR"
PKG=''
cleanup_download() {
    rm -f devices/zero3/install.sh.part devices/zero3/release/*.part
    [ -z "$PKG" ] || rm -f "devices/zero3/release/$PKG"
}
trap cleanup_download EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
C=''
for p in /data/zero3/runtime/bin/curl /data/nx5/bin/curl /data/nx5_conf/intercom/curl /data/scripts/curl /tmp/curl /usr/bin/curl /bin/curl; do
    if [ -x "$p" ]; then C=$p; break; fi
done
if [ -z "$C" ]; then
    command -v wget >/dev/null 2>&1 || { echo 'No curl/wget; use PC offline transfer.'; exit 3; }
fi
command -v sha256sum >/dev/null 2>&1 || { echo 'Missing sha256sum; stop.'; exit 3; }
G=snailll2/zero3-firmware
REF=3.0
SOURCES="https://ghfast.top/https://raw.githubusercontent.com/$G/$REF
https://gh-proxy.org/https://raw.githubusercontent.com/$G/$REF
https://cdn.jsdelivr.net/gh/$G@$REF
https://raw.githubusercontent.com/$G/$REF"
# Optional space/newline-separated reverse-proxy prefixes, in priority order.
CUSTOM="${Z3_GITHUB_PROXIES:-} ${Z3_GITHUB_PROXY:-} ${NX5_GITHUB_PROXIES:-} ${NX5_GITHUB_PROXY:-}"
PREFIXES=''
set -f
for proxy in $CUSTOM; do
    case "$proxy" in
        https://?*|http://?*) ;;
        *) echo 'GitHub proxies must start with http:// or https://'; exit 2;;
    esac
    PREFIXES="$PREFIXES${proxy%/}/https://raw.githubusercontent.com/$G/$REF
"
done
set +f
SOURCES="$PREFIXES$SOURCES"
fetch_verified() {
    rel=$1; dest=$2; expected=${3:-}
    for base in $SOURCES; do
        rm -f "$dest.part"
        echo "[*] Try $base/$rel"
        if [ -n "$C" ]; then
            rc=0
            "$C" -fL --connect-timeout 5 --max-time 300 "$base/$rel?t=$(date +%s)" -o "$dest.part" || rc=$?
            case "$rc" in
                60|77)
                    echo '[!] Device CA unavailable; retrying compatible download.'
                    rc=0
                    "$C" -fkL --connect-timeout 5 --max-time 300 "$base/$rel?t=$(date +%s)" -o "$dest.part" || rc=$?
                    ;;
            esac
            if [ "$rc" != 0 ]; then
                echo '[!] Download failed; trying next source.'; continue
            fi
        else
            if ! wget -T 300 -O "$dest.part" "$base/$rel?t=$(date +%s)"; then
                echo '[!] Download failed; trying next source.'; continue
            fi
        fi
        if [ -z "$expected" ]; then
            digest=$(sed -n "s/^expected='\([0-9a-f]*\)'$/\1/p" "$dest.part")
            if [ "${#digest}" = 64 ] && sh -n "$dest.part"; then
                mv -f "$dest.part" "$dest"
                echo "[+] Current installer downloaded"
                return 0
            fi
        elif [ "$expected" = skip ] && [ -s "$dest.part" ]; then
            # 信封负载的 sha256 在 install.sh 解包后按内置摘要校验;这里只要求非空
            mv -f "$dest.part" "$dest"
            echo "[+] Downloaded $rel"
            return 0
        elif [ -s "$dest.part" ] && printf '%s  %s\n' "$expected" "$dest.part" | sha256sum -c -; then
            mv -f "$dest.part" "$dest"
            echo "[+] Verified $rel"
            return 0
        fi
        echo '[!] SHA256 mismatch or empty response; trying next source.'
    done
    rm -f "$dest.part"
    echo "[!] All sources failed: $rel. Use PC offline transfer."
    return 4
}
fetch_verified devices/zero3/install.sh devices/zero3/install.sh
EXPECTED=$(sed -n "s/^expected='\([0-9a-f]*\)'$/\1/p" devices/zero3/install.sh)
VER=$(sed -n "s/^ver='\([^']*\)'$/\1/p" devices/zero3/install.sh)
echo "[*] Zero3 NX5 ${VER:-release}"
PKG="z3-zero3-${VER:-}.signed.tar.gz"
fetch_verified "devices/zero3/release/$PKG" "devices/zero3/release/$PKG" skip
if [ "$CHECK" = 1 ]; then
    sh devices/zero3/install.sh --check
    echo '[+] Check complete; no installation or reboot performed.'
    exit 0
fi
sh devices/zero3/install.sh
rm -f "devices/zero3/release/$PKG"
sync
reboot
