#!/usr/bin/env bash
# Z6 panel (192.168.50.167) online upgrade: fetch the device's mtd4 update image
# from the GitHub Release, push it to the device and apply it there.
#
#   upgrade-167.sh --latest          upgrade to the newest release with a Z6 image
#   upgrade-167.sh --tag vX.Y.Z      upgrade to that release
#   upgrade-167.sh --image FILE      offline: use a local image (+ FILE.sha256)
#   upgrade-167.sh --check           compare the device with the newest release
#
# Env: Z6_ADB_SERIAL (192.168.50.167:5555), Z6_HOST (192.168.50.167),
#      Z3_REPO (snailll2/zero3-firmware), Z6_PORT (8430), Z6_BOOT_DIR (/data/zero3-z6/boot),
#      Z6_UPDATE_SCRIPT (default: z6-update.sh next to this script, then
#      products/z6/tools/boot/z6-update.sh)
#
# The device has no HTTPS client, so the download runs here (gh CLI, or curl
# with optional GH_TOKEN) and only verified bytes cross to the panel. The
# device-side apply script (z6-update.sh) checks the sha256, backs up the
# current /res image in RAM, flashes mtd4, remounts and restarts the session;
# a session that fails to come up rolls the previous image back.
set -euo pipefail

SERIAL="${Z6_ADB_SERIAL:-192.168.50.167:5555}"
HOST="${Z6_HOST:-192.168.50.167}"
REPO="${Z3_REPO:-snailll2/zero3-firmware}"
PORT="${Z6_PORT:-8430}"
BOOT_DIR="${Z6_BOOT_DIR:-/data/zero3-z6/boot}"
HERE="$(cd "$(dirname "$0")" && pwd)"
if [ -z "${Z6_UPDATE_SCRIPT:-}" ]; then
    if [ -f "$HERE/boot/z6-update.sh" ]; then
        UPDATE_SCRIPT="$HERE/boot/z6-update.sh"
    else
        UPDATE_SCRIPT="$HERE/z6-update.sh"
    fi
fi
DEVZ="$BOOT_DIR/bin/z3hex"
ASSET_PREFIX="zero3-z6-mtd4-"
ASSET_SUFFIX=".img"

die() { echo "upgrade-167: $*" >&2; exit 1; }

adb_shell() { adb -s "$SERIAL" shell "$@"; }

usage() {
    cat <<'USAGE'
usage: upgrade-167.sh --latest | --tag TAG | --image FILE | --check
  --latest         upgrade to the newest GitHub Release that has a Z6 image
  --tag TAG        upgrade to that release tag
  --image FILE     upgrade from a local image (FILE.sha256 or computed digest)
  --check          show the device version and the newest release asset
  --repo OWNER/REPO  override the GitHub repository (default snailll2/zero3-firmware)
USAGE
}

need_tools() {
    command -v adb >/dev/null 2>&1 || die "adb not found"
    command -v nc >/dev/null 2>&1 || die "nc not found"
    command -v shasum >/dev/null 2>&1 || command -v sha256sum >/dev/null 2>&1 || die "sha256 tool not found"
}

sha256_of() {
    if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{print $1}'
    else sha256sum "$1" | awk '{print $1}'; fi
}

device_online() {
    adb connect "$SERIAL" >/dev/null 2>&1 || true
    local out
    out=$(adb_shell '/bin/mksh -c "echo z3alive"' 2>/dev/null || true)
    case "$out" in *z3alive*) return 0 ;; esac
    return 1
}

device_file_sha() {  # device_file_sha PATH
    adb_shell "$DEVZ sha $1" 2>/dev/null | awk '{print $1}' | tr -d '\r'
}

# Push one file over TCP to z3hex rx (direct WiFi, falling back to adb forward).
push_file() {  # push_file SRC DST [PORT]
    local src="$1" dst="$2" port="${3:-$PORT}" want rxpid got ddir
    [ -f "$src" ] || die "missing file: $src"
    want=$(sha256_of "$src")
    ddir=$(dirname "$dst")
    adb_shell "mkdir -p $ddir; rm -f $dst" >/dev/null 2>&1 || true
    adb_shell "$DEVZ rx $port $dst 300" >/dev/null 2>&1 &
    rxpid=$!
    sleep 0.5
    if ! nc -w 3 "$HOST" "$port" < "$src" 2>/dev/null; then
        wait "$rxpid" 2>/dev/null || true
        adb -s "$SERIAL" forward "tcp:$port" "tcp:$port" >/dev/null
        adb_shell "$DEVZ rx $port $dst 300" >/dev/null 2>&1 &
        rxpid=$!
        sleep 0.5
        nc -w 3 127.0.0.1 "$port" < "$src" || die "transfer failed for $dst"
        adb -s "$SERIAL" forward --remove "tcp:$port" >/dev/null 2>&1 || true
    fi
    wait "$rxpid" 2>/dev/null || true
    got=$(device_file_sha "$dst")
    [ "$got" = "$want" ] || die "sha256 mismatch for $dst on the device (mac=$want device=$got)"
    echo "pushed $dst ($(wc -c < "$src" | tr -d ' ') bytes)"
}

# --- release lookup ---------------------------------------------------------
have_gh() { command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; }

# latest_release_asset -> prints "<tag> <asset>" (newest non-prerelease with a Z6 image)
latest_release_asset() {
    local tags tag assets name
    if have_gh; then
        tags=$(gh release list -R "$REPO" --limit 40 --json tagName,isPrerelease,createdAt \
            --jq '.[] | select(.isPrerelease|not) | .tagName')
        [ -n "$tags" ] || return 1
        while IFS= read -r tag; do
            [ -n "$tag" ] || continue
            assets=$(gh release view "$tag" -R "$REPO" --json assets --jq '.assets[].name' 2>/dev/null || true)
            name=$(printf '%s\n' "$assets" | grep -E "^${ASSET_PREFIX}.*${ASSET_SUFFIX}\$" | head -1 || true)
            if [ -n "$name" ]; then
                printf '%s %s\n' "$tag" "$name"
                return 0
            fi
        done <<< "$tags"
        return 1
    fi
    curl_gh -H "Accept: application/vnd.github+json" \
        "https://api.github.com/repos/$REPO/releases?per_page=40" | python3 -c '
import json, sys
pre, suf = sys.argv[1], sys.argv[2]
for r in json.load(sys.stdin):
    if r.get("prerelease") or r.get("draft"): continue
    for a in r.get("assets", []):
        n = a["name"]
        if n.startswith(pre) and n.endswith(suf):
            print(r["tag_name"], n); sys.exit(0)
sys.exit(1)
' "$ASSET_PREFIX" "$ASSET_SUFFIX"
}

curl_gh() {
    if [ -n "${GH_TOKEN:-}" ]; then
        curl -fsSL -H "Authorization: Bearer $GH_TOKEN" "$@"
    else
        curl -fsSL "$@"
    fi
}

release_asset_name() {  # release_asset_name TAG -> asset name
    local tag="$1" assets name
    if have_gh; then
        assets=$(gh release view "$tag" -R "$REPO" --json assets --jq '.assets[].name' 2>/dev/null || true)
    else
        assets=$(curl_gh -H "Accept: application/vnd.github+json" \
            "https://api.github.com/repos/$REPO/releases/tags/$tag" | python3 -c '
import json, sys
for a in json.load(sys.stdin).get("assets", []):
    print(a["name"])
' 2>/dev/null || true)
    fi
    name=$(printf '%s\n' "$assets" | grep -E "^${ASSET_PREFIX}.*${ASSET_SUFFIX}\$" | head -1 || true)
    if [ -z "$name" ]; then
        # Release 不可用时的回退: 读 3.0 分支 devices/z6/version.json 的 file 字段。
        name=$(curl_gh -fsSL --connect-timeout 10 \
            "https://raw.githubusercontent.com/$REPO/3.0/devices/z6/version.json" 2>/dev/null \
            | python3 -c 'import json,sys; print(json.load(sys.stdin).get("file",""))' 2>/dev/null || true)
    fi
    [ -n "$name" ] || return 1
    printf '%s\n' "$name"
}

download_asset() {  # download_asset TAG NAME DIR
    local tag="$1" name="$2" dir="$3"
    # 分支 devices/z6/release/ 优先(不依赖 GitHub Release),失败再走 Release 资产。
    if curl_gh -fL --connect-timeout 10 --max-time 900 \
        -o "$dir/$name" "https://raw.githubusercontent.com/$REPO/3.0/devices/z6/release/$name" 2>/dev/null \
        && [ -s "$dir/$name" ]; then
        curl_gh -fL --max-time 60 -o "$dir/$name.sha256" \
            "https://raw.githubusercontent.com/$REPO/3.0/devices/z6/release/$name.sha256" 2>/dev/null || true
        return 0
    fi
    rm -f "$dir/$name"
    if have_gh; then
        gh release download "$tag" -R "$REPO" -p "$name" -p "$name.sha256" -D "$dir" --clobber 2>/dev/null \
            || gh release download "$tag" -R "$REPO" -p "$name" -D "$dir" --clobber
    else
        curl_gh -L -o "$dir/$name" "https://github.com/$REPO/releases/download/$tag/$name"
        curl_gh -L -o "$dir/$name.sha256" "https://github.com/$REPO/releases/download/$tag/$name.sha256" 2>/dev/null || true
    fi
}

# --- device operations ------------------------------------------------------
require_device() {
    device_online || die "device $SERIAL is not reachable over adb"
    local have
    have=$(adb_shell "[ -x $DEVZ ] && echo z3hex-ok" 2>/dev/null || true)
    case "$have" in *z3hex-ok*) ;; *) die "device helper $DEVZ is missing" ;; esac
}

device_version_json() {
    adb_shell "$DEVZ cat /res/zero3/version.json" 2>/dev/null | tr -d '\r' || true
}

apply_image() {  # apply_image LOCAL_IMG EXPECT_SHA
    local img="$1" sha="$2" n=0 st=''
    require_device
    echo "pushing the image to the device..."
    push_file "$img" /tmp/z6-update.img "$PORT"
    push_file "$UPDATE_SCRIPT" /tmp/z3/z6-update.sh "$((PORT + 1))"
    echo "applying on the device (flash + restart + health check)..."
    adb_shell "/bin/mksh -c 'rm -f /tmp/z6-update.status /tmp/z6-update.log /tmp/z6-update.stdout; trap \"\" HUP; mksh /tmp/z3/z6-update.sh apply /tmp/z6-update.img $sha > /tmp/z6-update.stdout 2>&1 &'" >/dev/null 2>&1 || true
    while [ "$n" -lt 420 ]; do
        sleep 2
        st=$(adb_shell "/bin/mksh -c 'if [ -r /tmp/z6-update.status ]; then while IFS= read -r l; do echo \"\$l\"; break; done < /tmp/z6-update.status; fi'" 2>/dev/null | tr -d '\r' | head -1 || true)
        n=$((n + 1))
        case "$st" in
            OK|FAIL*) break ;;
        esac
    done
    adb_shell "/bin/mksh -c 'while IFS= read -r l; do echo \"\$l\"; done < /tmp/z6-update.log 2>/dev/null'" 2>/dev/null | tail -40 || true
    case "$st" in
        OK)
            echo "upgrade applied"
            device_version_json
            return 0 ;;
        FAIL*)
            echo "upgrade failed on the device: $st" >&2
            return 1 ;;
        *)
            echo "upgrade status unknown (timeout waiting for /tmp/z6-update.status)" >&2
            return 1 ;;
    esac
}

# --- main -------------------------------------------------------------------
MODE=''
TAG=''
IMAGE=''
while [ $# -gt 0 ]; do
    case "$1" in
        --latest) MODE=latest ;;
        --tag) shift; TAG="${1:-}"; MODE=tag ;;
        --image) shift; IMAGE="${1:-}"; MODE=image ;;
        --check) MODE=check ;;
        --repo) shift; REPO="${1:-}" ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done
[ -n "$MODE" ] || { usage >&2; exit 2; }
need_tools

case "$MODE" in
    image)
        [ -f "$IMAGE" ] || die "missing image: $IMAGE"
        if [ -f "$IMAGE.sha256" ]; then want=$(awk '{print $1}' "$IMAGE.sha256"); else want=$(sha256_of "$IMAGE"); fi
        got=$(sha256_of "$IMAGE")
        [ "$got" = "$want" ] || die "local image sha256 does not match $IMAGE.sha256"
        apply_image "$IMAGE" "$want"
        ;;
    latest|tag|check)
        if [ "$MODE" = tag ]; then
            [ -n "$TAG" ] || die "--tag needs a value"
            name=$(release_asset_name "$TAG") || die "release $TAG has no ${ASSET_PREFIX}*${ASSET_SUFFIX} asset"
        else
            latest=$(latest_release_asset) || die "no release with a Z6 image found in $REPO"
            read -r TAG name <<< "$latest"
            [ -n "$TAG" ] && [ -n "$name" ] || die "no release with a Z6 image found in $REPO"
        fi
        want_version="${name#$ASSET_PREFIX}"; want_version="${want_version%$ASSET_SUFFIX}"
        if [ "$MODE" = check ]; then
            echo "newest release: $TAG  asset: $name  version: $want_version"
            require_device
            echo "device version.json: $(device_version_json)"
            exit 0
        fi
        tmp=$(mktemp -d "${TMPDIR:-/tmp}/z6-upgrade.XXXXXX")
        trap 'rm -rf "$tmp"' EXIT
        echo "downloading $name from $REPO@$TAG ..."
        download_asset "$TAG" "$name" "$tmp"
        img="$tmp/$name"
        [ -f "$img" ] || die "download failed: $img"
        if [ -f "$img.sha256" ]; then want=$(awk '{print $1}' "$img.sha256")
        else
            want=$(sha256_of "$img"); echo "warning: asset has no .sha256 file; using the downloaded digest" >&2
        fi
        got=$(sha256_of "$img")
        [ "$got" = "$want" ] || die "downloaded image sha256 mismatch (asset=$want got=$got)"
        apply_image "$img" "$want"
        ;;
esac
