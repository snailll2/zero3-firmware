#!/bin/sh
# Zero3 3.0 one-click installer: fetch the current 3.0 installer and its
# matching release payload, verify SHA-256, install and reboot.
# Usage: sh installer.sh [--check]
# Env: Z3_GITHUB_PROXY / Z3_GITHUB_PROXIES (also NX5_GITHUB_PROXY for legacy),
#      Z3_BOOTSTRAP_DIR (default /data/$board/staging/installer).
set -eu
umask 077
board=zero3s
CHECK=0
case "${1:-}" in --check) CHECK=1;; '') ;; *) echo 'Usage: sh installer.sh [--check]'; exit 2;; esac
local_dir=
if [ "${0##*/}" = install.sh ]; then local_dir=$(cd "$(dirname "$0")" && pwd)/release; fi
DIR=${Z3_BOOTSTRAP_DIR:-/data/$board/staging/installer}
# install.sh streams the payload from the signed archive. Prefer the
# filesystem with more free space unless staging was explicitly configured.
if [ -z "${Z3_BOOTSTRAP_DIR:-}" ]; then
    data_free=$(df -k /data 2>/dev/null | awk 'END{print $4}')
    tmp_free=$(df -k /tmp 2>/dev/null | awk 'END{print $4}')
    if [ -n "${data_free:-}" ] && [ -n "${tmp_free:-}" ] && [ "$tmp_free" -gt "$data_free" ]; then
        DIR=/tmp/.z3-installer
    fi
fi
mkdir -p "$DIR"
DIR=$(mktemp -d "$DIR/run.XXXXXX")
DIR=$(cd "$DIR" && pwd)
mkdir -p "$DIR/devices/$board/release"
cd "$DIR"
PKG=''
cleanup_download() {
    rm -rf "$DIR"
}
trap cleanup_download EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
C=''
if [ "$board" = zero3s ]; then
    C=/usr/bin/curl
else
for p in /data/zero3/runtime/bin/curl /data/nx5/bin/curl /data/nx5_conf/intercom/curl /data/scripts/curl /tmp/curl /usr/bin/curl /bin/curl; do
    if [ -x "$p" ]; then C=$p; break; fi
done
fi
if [ -z "$C" ] && [ -z "$local_dir" ]; then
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
if [ "$board" = zero3s ]; then
    SOURCES="https://raw.githubusercontent.com/$G/$REF"
fi
SOURCES="$PREFIXES$SOURCES"
fetch_verified() {
    rel=$1; dest=$2; expected=${3:-}
    if [ -n "$local_dir" ]; then
        cp "$local_dir/${rel##*/}" "$dest.part"
        mv "$dest.part" "$dest"
        return
    fi
    for base in $SOURCES; do
        rm -f "$dest.part"
        echo "[*] Try $base/$rel"
        if [ -n "$C" ]; then
            rc=0
            "$C" -fL --connect-timeout 5 --max-time 300 "$base/$rel?t=$(date +%s)" -o "$dest.part" || rc=$?
            case "$rc" in
                60|77)
                    [ "$board" != zero3s ] || continue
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
        if [ "$expected" = manifest ] && valid_index "$dest.part"; then
            mv -f "$dest.part" "$dest"
            return 0
        elif [ "$expected" != manifest ] && [ -s "$dest.part" ] && printf '%s  %s\n' "$expected" "$dest.part" | sha256sum -c -; then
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
valid_index() {
    sha=$(sed -n 's/^[[:space:]]*"archive_sha256":[[:space:]]*"\([^"]*\)".*/\1/p' "$1")
    inner=$(sed -n 's/^[[:space:]]*"payload_sha256":[[:space:]]*"\([^"]*\)".*/\1/p' "$1")
    ver=$(sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' "$1")
    printf "%s\n" "$sha" | grep -Eq "^[0-9a-f]{64}$" && [ "${#sha}" = 64 ] &&
    printf "%s\n" "$inner" | grep -Eq "^[0-9a-f]{64}$" && [ "${#inner}" = 64 ] &&
    printf '%s\n' "$ver" | grep -Eq '^3[.][0-9]+[.][0-9]+[+][0-9]{8}$'
}
dir=devices/$board
fetch_verified "$dir/release/version.json" "$dir/version.json" manifest
valid_index "$dir/version.json" || exit 4
PKG=z3-$board.signed.tar.gz
archive="$dir/release/$PKG"
fetch_verified "$archive" "$archive" "$sha"
printf '%s  %s\n' "$sha" "$archive" | sha256sum -c -
[ "$(tar -xOzf "$archive" payload.tar.gz | sha256sum | cut -d' ' -f1)" = "$inner" ] || exit 4
# The CLI installer travels inside the verified package. Keep the original
# inner payload check even for local, offline installation.
tar -xOzf "$archive" payload.tar.gz | tar -xOzf - deploy_runtime.sh >"$dir/driver.tmp"
test -s "$dir/driver.tmp"
grep -Fxq "ver='$ver'" "$dir/driver.tmp"
grep -Fxq "expected='@SHA256@'" "$dir/driver.tmp"
sed "s/@SHA256@/$inner/g" "$dir/driver.tmp" >"$dir/install.sh"
sh -n "$dir/install.sh"
# The embedded offline driver expects the original build asset name.
mv "$archive" "$dir/release/z3-$board-$ver.signed.tar.gz"
if [ "$CHECK" = 1 ]; then
    sh "$dir/install.sh" --check
    echo '[+] Check complete; no installation or reboot performed.'
    exit 0
fi
sh "$dir/install.sh"
sync
[ -n "$local_dir" ] || reboot
