#!/bin/sh
# Zero3 ZERO3 release image on-device installer.
#
# Installs a CI release image (zero3-<ver>.tar.gz: runtime/ +
# native-candidate.json) over /data/zero3/runtime without touching
# settings, packages, credentials or device-specific runtime extras
# (zero3-audio, mijia-account-service, zero3-network, z3-backlight-pub, ...).
#
# The running stack is stopped, runtime files are replaced in place with
# per-file sha256 verification against native-candidate.json, then the
# device start script is relaunched and the workbench health endpoints are
# polled. Any failure restores the previous runtime from a compressed backup
# (default /tmp/zero3-runtime-backup.tar.gz) and restarts it.
set -eu

VERSION=1.0.0
TAB=$(printf '\t')

usage() {
    cat <<'EOF'
usage: install-zero3-release.sh --image IMAGE.tar.gz [options]
       install-zero3-release.sh --rollback [--backup PATH]

On-device installation of an ZERO3 release image (zero3-<ver>.tar.gz).
Must run as root on the ZERO3 panel. The current runtime/ is backed up, replaced
file-by-file (sha256 verified against native-candidate.json), then the stack
is restarted and checked through http://127.0.0.1:PORT/api/v3/panel/layout-status
and /api/snap. On failure the previous runtime is restored and restarted.

Options:
  --image PATH         release image tarball (required for install)
  --sha256 HEX         expected sha256 of the image tarball (optional)
  --base DIR           install root (default: /data/zero3)
  --start-script PATH  start script to relaunch (default: auto-detect
                       BASE/test/start-a89.sh, BASE/test/start-a89-native.sh)
  --backup PATH        rollback archive path (default:
                       /tmp/zero3-runtime-backup.tar.gz)
  --keep-backup        keep the rollback archive after a healthy install
  --replace-board      overwrite an existing runtime/config/board.json
                       (default: preserve the device's board profile)
  --no-start           do not restart the stack after install/rollback
  --dry-run            validate image, manifest and archive only; no changes
  --rollback           restore runtime/ from --backup and restart it
  --port PORT          workbench port for the health check (default: 8080)
  --stop-timeout SEC   seconds to wait for the old stack to stop (default: 30)
  --health-timeout SEC seconds to wait for the new stack health (default: 240)
  --start-log PATH     start script log (default: BASE/native-run/install-start.log)
  -h, --help           show this help
  --version            show script version
EOF
}

log() { printf '[install-zero3] %s\n' "$*"; }
warn() { printf '[install-zero3] WARNING: %s\n' "$*" >&2; }
die() { printf '[install-zero3] ERROR: %s\n' "$*" >&2; exit 1; }

image=
expected_sha=
base=/data/zero3
start_script=
backup_archive=/tmp/zero3-runtime-backup.tar.gz
keep_backup=0
no_backup=0
replace_board=0
no_start=0
dry_run=0
do_rollback=0
port=8080
stop_timeout=30
health_timeout=240
start_log=

while [ "$#" -gt 0 ]; do
    case "$1" in
        --image) [ "$#" -ge 2 ] || die "--image needs a value"; image=$2; shift 2 ;;
        --sha256) [ "$#" -ge 2 ] || die "--sha256 needs a value"; expected_sha=$2; shift 2 ;;
        --base) [ "$#" -ge 2 ] || die "--base needs a value"; base=$2; shift 2 ;;
        --start-script) [ "$#" -ge 2 ] || die "--start-script needs a value"; start_script=$2; shift 2 ;;
        --backup) [ "$#" -ge 2 ] || die "--backup needs a value"; backup_archive=$2; shift 2 ;;
        --keep-backup) keep_backup=1; shift ;;
        --no-backup) no_backup=1; shift ;;
        --replace-board) replace_board=1; shift ;;
        --no-start) no_start=1; shift ;;
        --dry-run) dry_run=1; shift ;;
        --rollback) do_rollback=1; shift ;;
        --port) [ "$#" -ge 2 ] || die "--port needs a value"; port=$2; shift 2 ;;
        --stop-timeout) [ "$#" -ge 2 ] || die "--stop-timeout needs a value"; stop_timeout=$2; shift 2 ;;
        --health-timeout) [ "$#" -ge 2 ] || die "--health-timeout needs a value"; health_timeout=$2; shift 2 ;;
        --start-log) [ "$#" -ge 2 ] || die "--start-log needs a value"; start_log=$2; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        --version) printf 'install-zero3-release.sh %s\n' "$VERSION"; exit 0 ;;
        *) die "unknown argument: $1 (try --help)" ;;
    esac
done

case "$base" in /*) ;; *) die "--base must be an absolute path" ;; esac
[ "$base" != "/" ] || die "--base must not be /"
case "$backup_archive" in /*) ;; *) die "--backup must be an absolute path" ;; esac
case "$backup_archive" in "$base/runtime"/*) die "--backup must not be inside $base/runtime" ;; esac
for num in "$port" "$stop_timeout" "$health_timeout"; do
    case "$num" in ''|*[!0-9]*) die "invalid numeric option value: $num" ;; esac
done
[ "$port" -ge 1 ] && [ "$port" -le 65535 ] || die "invalid --port: $port"

tmp=
cleanup_workdir() {
    if [ -n "$tmp" ] && [ -d "$tmp" ]; then rm -rf "$tmp"; fi
}
trap cleanup_workdir EXIT

if [ "$dry_run" -eq 0 ] && [ "$(id -u)" != 0 ]; then
    die "must run as root (or use --dry-run)"
fi

for tool in tar gzip sha256sum awk sed grep tr head wc df du mkdir rm mv ln chmod cat sleep id readlink basename dirname nohup; do
    command -v "$tool" >/dev/null 2>&1 || die "missing required command: $tool"
done
have_curl=0
have_wget=0
command -v curl >/dev/null 2>&1 && have_curl=1
command -v wget >/dev/null 2>&1 && have_wget=1

tmp=$(mktemp -d "${TMPDIR:-/tmp}/zero3-install.XXXXXX" 2>/dev/null || true)
if [ -z "$tmp" ]; then
    tmp="${TMPDIR:-/tmp}/zero3-install.$$"
    mkdir -m 700 "$tmp" || die "cannot create temporary directory"
fi

proc_cmdline() {
    if [ -r "/proc/$1/cmdline" ]; then
        tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null || :
    fi
}

proc_exe() {
    if [ -e "/proc/$1/exe" ]; then
        readlink "/proc/$1/exe" 2>/dev/null || :
    fi
}

launcher_pid() {
    [ -r "$base/display-handoff/pid" ] || return 0
    p=$(tr -d ' \r\n' < "$base/display-handoff/pid" 2>/dev/null || :)
    case "$p" in ''|*[!0-9]*) return 0 ;; esac
    if kill -0 "$p" 2>/dev/null; then
        c=$(proc_cmdline "$p")
        want=start-a89
        if [ -n "$start_script" ]; then want=$(basename "$start_script"); fi
        case "$c" in *start-a89*|*"$want"*) printf '%s\n' "$p" ;; esac
    fi
}

collect_runtime_pids() {
    for p in /proc/[0-9]*; do
        [ -d "$p" ] || continue
        pid=${p#/proc/}
        [ "$pid" = "$$" ] && continue
        exe=$(proc_exe "$pid")
        case "$exe" in
            "$base/runtime/"*) printf '%s\n' "$pid"; continue ;;
        esac
        cmd=$(proc_cmdline "$pid")
        case "$cmd" in
            *"$base/runtime/launch-zero3-native.sh"*) printf '%s\n' "$pid"; continue ;;
        esac
    done
}

resolve_start_script() {
    if [ -n "$start_script" ]; then
        [ -f "$start_script" ] || die "start script not found: $start_script"
        return 0
    fi
    for cand in "$base/test/start-a89.sh" "$base/test/start-a89-native.sh"; do
        if [ -f "$cand" ]; then
            start_script=$cand
            return 0
        fi
    done
    die "no start script found under $base/test (pass --start-script)"
}

extract_member() {
    # extract_member LOGICAL_MEMBER OUTPUT: stream one archive member to a file
    if tar -xzOf "$image" "${tar_prefix}$1" > "$2" 2>/dev/null; then
        return 0
    fi
    if [ -n "$tar_prefix" ]; then
        tar -xzOf "$image" "$1" > "$2" 2>/dev/null || return 1
    else
        tar -xzOf "$image" "./$1" > "$2" 2>/dev/null || return 1
    fi
}

extract_member_size() {
    # extract_member_size LOGICAL_MEMBER: print uncompressed size from tar -tvf
    awk -v want="$1" '$1 !~ /^[dl]/ && NF >= 6 {
        n=$NF; sub(/^\.\//, "", n)
        if (n == want && $3 ~ /^[0-9]+$/) { print $3; exit }
    }' "$tmp/tar.verbose"
}

validate_manifest() {
    # $tmp/native-candidate.json -> $tmp/entries.clean (kind<TAB>path<TAB>value)
    awk '
    BEGIN { path="" }
    {
        line=$0
        if (match(line, /"path"[[:space:]]*:[[:space:]]*"[^"]*"/)) {
            s=substr(line, RSTART, RLENGTH)
            sub(/^"path"[[:space:]]*:[[:space:]]*"/, "", s)
            sub(/"$/, "", s)
            path=s
            next
        }
        if (path != "" && match(line, /"sha256"[[:space:]]*:[[:space:]]*"[^"]*"/)) {
            s=substr(line, RSTART, RLENGTH)
            sub(/^"sha256"[[:space:]]*:[[:space:]]*"/, "", s)
            sub(/"$/, "", s)
            printf "F\t%s\t%s\n", path, s
            path=""
            next
        }
        if (path != "" && match(line, /"link"[[:space:]]*:[[:space:]]*"[^"]*"/)) {
            s=substr(line, RSTART, RLENGTH)
            sub(/^"link"[[:space:]]*:[[:space:]]*"/, "", s)
            sub(/"$/, "", s)
            printf "L\t%s\t%s\n", path, s
            path=""
            next
        }
    }' "$tmp/native-candidate.json" > "$tmp/entries.raw"

    [ -s "$tmp/entries.raw" ] || die "native-candidate.json has no file entries"
    : > "$tmp/entries.clean"
    while IFS=$TAB read -r kind path value; do
        [ -n "$kind" ] || continue
        case "$kind" in
            F|L) ;;
            *) die "invalid manifest entry kind: $kind" ;;
        esac
        case "$path" in
            ''|/*|*/|*[!A-Za-z0-9._/-]*) die "unsafe manifest path: $path" ;;
        esac
        case "/$path/" in
            */../*|*/./*) die "unsafe manifest path: $path" ;;
        esac
        case "$kind" in
            F)
                value=$(printf '%s' "$value" | tr 'A-F' 'a-f')
                case "$value" in ''|*[!0-9a-f]*) die "invalid sha256 for $path" ;; esac
                [ "${#value}" -eq 64 ] || die "invalid sha256 for $path"
                ;;
            L)
                case "$value" in
                    ''|/*|*[!A-Za-z0-9._/-]*) die "unsafe symlink target for $path: $value" ;;
                esac
                case "/$value/" in
                    */../*|*/./*) die "unsafe symlink target for $path: $value" ;;
                esac
                ;;
        esac
        printf '%s\t%s\t%s\n' "$kind" "$path" "$value" >> "$tmp/entries.clean"
    done < "$tmp/entries.raw"

    if ! awk -v FS="$TAB" 'seen[$2]++ { exit 1 }' "$tmp/entries.clean"; then
        die "native-candidate.json contains duplicate paths"
    fi

    require_entry() {
        if ! awk -v FS="$TAB" -v k="$1" -v p="$2" '$1==k && $2==p { f=1 } END { exit !f }' \
                "$tmp/entries.clean"; then
            die "native-candidate.json is missing required $1 entry: $2"
        fi
    }
    require_entry F bin/zero3-core
    require_entry F bin/zero3-ui
    require_entry F bin/zero3-web
    require_entry F bin/zero3-supervisor
    require_entry F launch-zero3-native.sh
    require_entry F config/board.json

    awk -v FS="$TAB" '{ print "runtime/" $2 }' "$tmp/entries.clean" > "$tmp/listed.txt"
    while IFS= read -r want; do
        if ! awk -v w="$want" '$0 == w { f=1 } END { exit !f }' "$tmp/members.norm"; then
            die "archive is missing manifest member: $want"
        fi
    done < "$tmp/listed.txt"
    if ! awk 'NR==FNR { listed[$0]=1; next }
        {
            n=$0
            if (n !~ /^runtime\// || n ~ /\/$/) next
            if (!(n in listed)) { print "archive member not listed in manifest: " n > "/dev/stderr"; bad=1 }
        }
        END { exit bad }' "$tmp/listed.txt" "$tmp/members.norm"; then
        die "archive contains runtime files not listed in native-candidate.json"
    fi
}

load_image() {
    [ -n "$image" ] || die "--image is required (or use --rollback)"
    [ -f "$image" ] || die "image not found: $image"
    [ -r "$image" ] || die "image not readable: $image"
    if [ -n "$expected_sha" ]; then
        expected_sha=$(printf '%s' "$expected_sha" | tr 'A-F' 'a-f')
        case "$expected_sha" in ''|*[!0-9a-f]*) die "invalid --sha256 value" ;; esac
        [ "${#expected_sha}" -eq 64 ] || die "invalid --sha256 value"
        got=$(sha256sum "$image" | awk '{print $1}')
        [ "$got" = "$expected_sha" ] || die "image sha256 mismatch: got $got expected $expected_sha"
        log "image sha256 ok ($got)"
    fi
    if ! tar -tzf "$image" > "$tmp/members.raw" 2>"$tmp/tar.err"; then
        die "not a readable tar.gz image: $(cat "$tmp/tar.err" 2>/dev/null || :)"
    fi
    if grep -q '^\./runtime/' "$tmp/members.raw"; then
        tar_prefix=./
    else
        tar_prefix=
    fi
    : > "$tmp/members.norm"
    while IFS= read -r member; do
        m=$member
        while :; do
            case "$m" in ./*) m=${m#./} ;; *) break ;; esac
        done
        case "$m" in
            ''|.|runtime|runtime/|native-candidate.json|size-report.json) continue ;;
            runtime/*) ;;
            *) die "unexpected archive member: $member" ;;
        esac
        case "/$m/" in
            */../*|*/./*) die "unsafe archive member: $member" ;;
        esac
        printf '%s\n' "$m" >> "$tmp/members.norm"
    done < "$tmp/members.raw"

    if ! extract_member native-candidate.json "$tmp/native-candidate.json"; then
        die "archive has no native-candidate.json"
    fi
    [ -s "$tmp/native-candidate.json" ] || die "native-candidate.json is empty"
    validate_manifest

    tar -tvzf "$image" > "$tmp/tar.verbose" 2>/dev/null || :
    file_count=$(awk -v FS="$TAB" '$1=="F"{n++} END{print n+0}' "$tmp/entries.clean")
    link_count=$(awk -v FS="$TAB" '$1=="L"{n++} END{print n+0}' "$tmp/entries.clean")
    log "image $(basename "$image"): $file_count files, $link_count symlinks, manifest verified"
}

space_preflight() {
    [ -d "$base" ] || return 0
    free_kb=$(df -Pk "$base" | awk 'NR==2 { print $4 }')
    case "$free_kb" in ''|*[!0-9]*) warn "cannot determine free space on $base; skipping space pre-check"; return 0 ;; esac
    free_b=$((free_kb * 1024))
    worst=0
    while IFS=$TAB read -r kind path value; do
        [ "$kind" = "F" ] || continue
        new_size=$(extract_member_size "runtime/$path")
        case "$new_size" in ''|*[!0-9]*) continue ;; esac
        old_size=0
        if [ -f "$base/runtime/$path" ] && [ ! -L "$base/runtime/$path" ]; then
            old_size=$(wc -c < "$base/runtime/$path" | tr -d ' ')
            case "$old_size" in ''|*[!0-9]*) old_size=0 ;; esac
        fi
        delta=$((new_size - old_size))
        [ "$delta" -gt "$worst" ] && worst=$delta
    done < "$tmp/entries.clean"
    need=$((worst + 262144))
    if [ "$free_b" -lt "$need" ]; then
        die "insufficient free space on $base: available=$((free_b / 1024))KiB, need>=$((need / 1024))KiB for in-place file replacement"
    fi
    log "space pre-check ok: available=$((free_b / 1024))KiB, required>=$((need / 1024))KiB"
}

backup_space_preflight() {
    [ "$no_backup" -eq 1 ] && return 0
    [ -d "$base/runtime" ] || return 0
    bdir=$(dirname "$backup_archive")
    mkdir -p "$bdir" || die "cannot create backup directory: $bdir"
    free_kb=$(df -Pk "$bdir" | awk 'NR==2 { print $4 }')
    rt_kb=$(du -sk "$base/runtime" | awk '{ print $1 }')
    case "$free_kb" in ''|*[!0-9]*) die "cannot determine free space on $bdir" ;; esac
    case "$rt_kb" in ''|*[!0-9]*) die "cannot determine runtime size" ;; esac
    need_kb=$((rt_kb / 2 + 2048))
    if [ "$free_kb" -lt "$need_kb" ]; then
        die "insufficient space for rollback archive at $bdir: available=${free_kb}KiB, need>=${need_kb}KiB (use --backup on another filesystem)"
    fi
    log "rollback archive space ok: $bdir available=${free_kb}KiB"
}

rollback_mode=none
launched_pid=

restart_old_stack() {
    if [ "$no_start" -eq 0 ] && [ -n "$start_script" ] && [ -f "$start_script" ]; then
        start_stack
        if health_check; then
            log "previous runtime is running again"
        else
            log "WARNING: previous runtime restart health check failed (log: $start_log)"
        fi
    else
        log "runtime left stopped (--no-start)"
    fi
}

soft_stop_stack() {
    # Best-effort stop used by the failure path; never exits on its own.
    p=$(launcher_pid)
    [ -z "$p" ] || kill -TERM "$p" 2>/dev/null || :
    elapsed=0
    while :; do
        lp=$(launcher_pid)
        pids=$(collect_runtime_pids)
        [ -z "$lp" ] && [ -z "$pids" ] && break
        if [ "$elapsed" -ge 15 ]; then
            [ -z "$lp" ] || kill -KILL "$lp" 2>/dev/null || :
            for q in $pids; do kill -KILL "$q" 2>/dev/null || :; done
            sleep 1
            break
        fi
        sleep 1
        elapsed=$((elapsed + 1))
    done
    if [ -d "$base/display-handoff" ]; then
        lp=$(tr -d ' \r\n' < "$base/display-handoff/pid" 2>/dev/null || :)
        case "$lp" in ''|*[!0-9]*) lp= ;; esac
        if [ -z "$lp" ] || ! kill -0 "$lp" 2>/dev/null; then
            rm -f "$base/display-handoff/pid" 2>/dev/null || :
            rmdir "$base/display-handoff" 2>/dev/null || :
        fi
    fi
}

stop_stack() {
    log "stopping running ZERO3 runtime"
    p=$(launcher_pid)
    if [ -n "$p" ]; then
        log "  TERM start launcher pid $p"
        kill -TERM "$p" 2>/dev/null || :
    fi
    for pf in "$base/native-run/supervisor.pid" "$base/native-run/package-maintenance/service.pid"; do
        [ -r "$pf" ] || continue
        q=$(tr -d ' \r\n' < "$pf" 2>/dev/null || :)
        case "$q" in ''|*[!0-9]*) continue ;; esac
        if kill -0 "$q" 2>/dev/null; then
            exe=$(proc_exe "$q")
            case "$exe" in
                "$base/runtime/"*) log "  TERM pid $q ($exe)"; kill -TERM "$q" 2>/dev/null || : ;;
            esac
        fi
    done
    elapsed=0
    while :; do
        launcher=$(launcher_pid)
        pids=$(collect_runtime_pids)
        if [ -z "$launcher" ] && [ -z "$pids" ]; then break; fi
        if [ "$elapsed" -ge "$stop_timeout" ]; then
            if [ -n "$launcher" ]; then
                die "start launcher pid $launcher did not exit after ${stop_timeout}s; aborting without changes"
            fi
            log "  processes still alive after ${stop_timeout}s: $(printf '%s' "$pids" | tr '\n' ' '); sending SIGKILL"
            for q in $pids; do kill -KILL "$q" 2>/dev/null || :; done
            sleep 2
            break
        fi
        sleep 1
        elapsed=$((elapsed + 1))
    done
    pids=$(collect_runtime_pids)
    if [ -n "$pids" ]; then
        die "runtime processes still alive: $(printf '%s' "$pids" | tr '\n' ' ')"
    fi
    # The old launcher removes its display-handoff lock on exit; clean a stale lock if needed.
    if [ -d "$base/display-handoff" ]; then
        lp=$(tr -d ' \r\n' < "$base/display-handoff/pid" 2>/dev/null || :)
        case "$lp" in ''|*[!0-9]*) lp= ;; esac
        if [ -z "$lp" ] || ! kill -0 "$lp" 2>/dev/null; then
            rm -f "$base/display-handoff/pid" 2>/dev/null || :
            rmdir "$base/display-handoff" 2>/dev/null || :
        fi
    fi
    log "runtime stopped"
}

create_backup() {
    if [ "$no_backup" -eq 1 ]; then
        log "rollback archive skipped (--no-backup); keep the pre-install image or tree available elsewhere"
        return 0
    fi
    bdir=$(dirname "$backup_archive")
    mkdir -p "$bdir" || die "cannot create backup directory: $bdir"
    rm -f "$backup_archive" 2>/dev/null || :
    log "backing up current runtime to $backup_archive"
    if ! tar -C "$base" -czf "$backup_archive" runtime; then
        rm -f "$backup_archive" 2>/dev/null || :
        die "failed to create rollback archive"
    fi
    if ! tar -tzf "$backup_archive" 2>/dev/null | awk '
        $0 == "runtime/bin/zero3-core" || $0 == "./runtime/bin/zero3-core" { f=1 }
        END { exit !f }'; then
        die "rollback archive verification failed: $backup_archive"
    fi
    log "rollback archive ready ($(wc -c < "$backup_archive" | tr -d ' ') bytes)"
}

restore_runtime() {
    [ -f "$backup_archive" ] || { log "ERROR: rollback archive missing: $backup_archive"; return 1; }
    if ! tar -tzf "$backup_archive" >/dev/null 2>&1; then
        log "ERROR: rollback archive unreadable: $backup_archive"
        return 1
    fi
    rm -rf "$base/runtime" || return 1
    if ! tar -xzf "$backup_archive" -C "$base"; then
        log "ERROR: extracting rollback archive failed"
        return 1
    fi
    [ -x "$base/runtime/bin/zero3-core" ] || chmod 755 "$base/runtime/bin/zero3-core" 2>/dev/null || :
    return 0
}

start_stack() {
    resolve_start_script
    mkdir -p "$base/native-run" || die "cannot create $base/native-run"
    [ -n "$start_log" ] || start_log="$base/native-run/install-start.log"
    log "starting runtime: sh $start_script (log: $start_log)"
    : > "$start_log" 2>/dev/null || :
    ( cd "$base" && exec nohup sh "$start_script" >> "$start_log" 2>&1 </dev/null ) &
    launched_pid=$!
}

http_body() {
    if [ "$have_curl" -eq 1 ]; then
        curl -fsS --max-time 3 "$1" 2>/dev/null
    elif [ "$have_wget" -eq 1 ]; then
        wget -q -T 3 -O - "$1" 2>/dev/null
    else
        return 1
    fi
}

health_check() {
    if [ "$have_curl" -eq 0 ] && [ "$have_wget" -eq 0 ]; then
        log "WARNING: neither curl nor wget available; cannot verify stack health"
        return 1
    fi
    url="http://127.0.0.1:$port"
    log "waiting for runtime health at $url (timeout ${health_timeout}s)"
    elapsed=0
    while [ "$elapsed" -lt "$health_timeout" ]; do
        if http_body "$url/api/v3/panel/layout-status" 2>/dev/null | grep -q '"matches"[[:space:]]*:[[:space:]]*true'; then
            if http_body "$url/api/snap" >/dev/null 2>&1; then
                log "health check passed after ${elapsed}s"
                return 0
            fi
        fi
        if [ -n "$launched_pid" ] && ! kill -0 "$launched_pid" 2>/dev/null; then
            log "start launcher (pid $launched_pid) exited before health check passed"
            return 1
        fi
        sleep 1
        elapsed=$((elapsed + 1))
    done
    log "health check timed out after ${health_timeout}s"
    return 1
}

fail_install() {
    reason=$1
    trap - INT HUP TERM 2>/dev/null || :
    log "ERROR: $reason"
    if [ "$rollback_mode" = restore ] && [ -f "$backup_archive" ]; then
        soft_stop_stack
        log "rolling back to previous runtime from $backup_archive"
        if restore_runtime; then
            if [ "$no_start" -eq 0 ]; then
                start_stack
                if health_check; then
                    log "rollback complete: previous runtime is running again"
                else
                    log "WARNING: previous runtime files restored but health check failed (log: $start_log)"
                fi
            else
                log "rollback complete: previous runtime files restored (not started)"
            fi
            log "rollback archive kept at $backup_archive"
        else
            log "CRITICAL: rollback failed; archive kept at $backup_archive"
        fi
    elif [ "$rollback_mode" = remove_new ]; then
        soft_stop_stack
        rm -rf "$base/runtime"
        log "fresh install failed; removed partial runtime"
    fi
    exit 1
}

ensure_parent() {
    d=$(dirname "$1")
    [ -d "$d" ] || mkdir -p "$d" || return 1
}

install_runtime() {
    installed_files=0
    installed_links=0
    while IFS=$TAB read -r kind path value; do
        [ -n "$kind" ] || continue
        dest="$base/runtime/$path"
        if [ "$kind" = "F" ]; then
            if [ "$path" = "config/board.json" ] && [ "$replace_board" -eq 0 ] && [ -f "$dest" ]; then
                log "  keep existing runtime/config/board.json (use --replace-board to update)"
                continue
            fi
            ensure_parent "$dest" || fail_install "cannot create directory for runtime/$path"
            rm -f "$dest" 2>/dev/null || :
            new="$dest.z3new.$$"
            rm -f "$new" 2>/dev/null || :
            if ! extract_member "runtime/$path" "$new"; then
                rm -f "$new" 2>/dev/null || :
                fail_install "failed to extract runtime/$path"
            fi
            got=$(sha256sum "$new" | awk '{print $1}')
            if [ "$got" != "$value" ]; then
                rm -f "$new" 2>/dev/null || :
                fail_install "sha256 mismatch for runtime/$path (got $got expected $value)"
            fi
            case "$path" in
                bin/*|launch-zero3-native.sh|lib/*) chmod 0755 "$new" || fail_install "chmod failed: runtime/$path" ;;
                config/*) chmod 0600 "$new" || fail_install "chmod failed: runtime/$path" ;;
                share/*) chmod 0444 "$new" || fail_install "chmod failed: runtime/$path" ;;
                *) chmod 0644 "$new" || fail_install "chmod failed: runtime/$path" ;;
            esac
            mv -f "$new" "$dest" || fail_install "failed to install runtime/$path"
            installed_files=$((installed_files + 1))
            log "  ok runtime/$path"
        else
            ensure_parent "$dest" || fail_install "cannot create directory for runtime/$path"
            rm -f "$dest" 2>/dev/null || :
            ln -s "$value" "$dest" || fail_install "failed to create symlink runtime/$path -> $value"
            installed_links=$((installed_links + 1))
            log "  link runtime/$path -> $value"
        fi
    done < "$tmp/entries.clean"
    for d in "$base/runtime" "$base/runtime/bin" "$base/runtime/lib" "$base/runtime/config" \
             "$base/runtime/share" "$base/runtime/share/zero3" "$base/runtime/share/zero3/fonts"; do
        [ -d "$d" ] && chmod 0755 "$d" 2>/dev/null || :
    done
    log "installed $installed_files files, $installed_links symlinks"
}

main_install() {
    load_image
    if [ "$dry_run" -eq 1 ]; then
        log "dry-run ok: no changes made"
        if [ -d "$base" ]; then
            if [ -d "$base/runtime" ]; then
                log "dry-run: existing runtime present at $base/runtime; install would stop it, back it up to $backup_archive and replace manifest files"
            else
                log "dry-run: no existing runtime at $base/runtime; fresh install would create it"
            fi
        fi
        exit 0
    fi
    [ -d "$base" ] || die "base directory not found: $base"
    if [ "$no_start" -eq 0 ]; then
        resolve_start_script
    fi
    space_preflight
    backup_space_preflight
    stop_stack
    if [ -d "$base/runtime" ]; then
        create_backup || {
            log "ERROR: backup failed before runtime files were changed"
            restart_old_stack
            exit 1
        }
        rollback_mode=restore
    else
        log "no existing runtime at $base/runtime; performing fresh install"
        rollback_mode=remove_new
    fi
    trap 'fail_install "interrupted by signal"' INT HUP TERM
    install_runtime
    if [ "$no_start" -eq 1 ]; then
        trap - INT HUP TERM 2>/dev/null || :
        if [ -f "$backup_archive" ]; then
            log "install complete (stack left stopped); rollback archive kept at $backup_archive"
        else
            log "install complete (stack left stopped)"
        fi
        exit 0
    fi
    start_stack
    if ! health_check; then
        fail_install "new runtime health check failed"
    fi
    trap - INT HUP TERM 2>/dev/null || :
    if [ "$rollback_mode" = restore ] && [ "$keep_backup" -eq 0 ]; then
        rm -f "$backup_archive" 2>/dev/null || warn "could not remove rollback archive: $backup_archive"
        log "removed rollback archive $backup_archive"
    elif [ "$rollback_mode" = restore ]; then
        log "rollback archive kept at $backup_archive"
    fi
    log "SUCCESS: $(basename "$image") installed and running"
}

main_rollback() {
    [ -d "$base" ] || die "base directory not found: $base"
    [ -f "$backup_archive" ] || die "rollback archive not found: $backup_archive (pass --backup PATH)"
    if ! tar -tzf "$backup_archive" > "$tmp/backup.members" 2>"$tmp/tar.err"; then
        die "rollback archive is not readable: $(cat "$tmp/tar.err" 2>/dev/null || :)"
    fi
    for need in runtime/bin/zero3-core runtime/bin/zero3-ui runtime/bin/zero3-web runtime/bin/zero3-supervisor; do
        if ! awk -v w="$need" -v wd="./$need" '$0 == w || $0 == wd { f=1 } END { exit !f }' "$tmp/backup.members"; then
            die "rollback archive is missing $need"
        fi
    done
    if [ "$no_start" -eq 0 ]; then
        resolve_start_script
    fi
    stop_stack
    log "restoring runtime from $backup_archive"
    restore_runtime || die "failed to restore runtime from $backup_archive"
    log "runtime files restored"
    if [ "$no_start" -eq 1 ]; then
        log "rollback complete (stack left stopped)"
        exit 0
    fi
    start_stack
    if ! health_check; then
        die "stack health check failed after rollback (log: $start_log)"
    fi
    log "SUCCESS: previous runtime restored and running"
}

if [ "$do_rollback" -eq 1 ]; then
    main_rollback
else
    main_install
fi