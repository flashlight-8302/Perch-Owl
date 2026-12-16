#!/bin/bash
# Read-only discovery first. Only --install may invoke the upstream installer.
set -euo pipefail
umask 077
user_path=$PATH
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
fail() { printf 'Claude-Mem: %s\n' "$*" >&2; exit 1; }
[[ $# == 1 && ( $1 == --check || $1 == --install ) ]] || fail 'Choose --check or --install.'
[[ $(uname -s) == Darwin && "$HOME" == /* && "$HOME" != / && -d "$HOME" ]] || fail 'Run on the target Mac as its user.'

# Match the port the released Perch Owl app actually uses. Extract this field
# only. Neither the settings document nor the health payload is printed.
data="$HOME/.claude-mem"
worker_port() {
    local override
    port=$((37700 + $(id -u) % 100))
    if [[ -f "$data/settings.json" ]]; then
        override=$(plutil -extract CLAUDE_MEM_WORKER_PORT raw -o - "$data/settings.json" 2>/dev/null || :)
        if [[ "$override" =~ ^[0-9]{1,5}$ ]] && (( 10#$override > 0 && 10#$override <= 65535 )); then
            port=$((10#$override))
        fi
    fi
}

has_runtime() {
    local f root
    if PATH="$user_path" type -P claude-mem >/dev/null 2>&1; then return 0; fi
    for f in "$HOME/.local/bin/claude-mem" "$HOME/.bun/bin/claude-mem" \
             /opt/homebrew/bin/claude-mem /usr/local/bin/claude-mem; do
        if [[ -e "$f" || -L "$f" ]]; then return 0; fi
    done
    for root in "$HOME/.codex" "${CODEX_HOME:-$HOME/.codex}" "$HOME/.claude" "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"; do
        for f in "$root"/plugins/cache/*/claude-mem/*/scripts/worker-service.cjs \
                 "$root"/plugins/cache/*/claude-mem/*/.codex-plugin/plugin.json \
                 "$root"/plugins/cache/*/claude-mem/*/.claude-plugin/plugin.json \
                 "$root"/plugins/marketplaces/*/plugin/scripts/worker-service.cjs \
                 "$root"/plugins/claude-mem/scripts/worker-service.cjs; do
            if [[ -f "$f" ]]; then return 0; fi
        done
    done
    return 1
}

get_local() {
    local response
    response=$(curl -q --silent --noproxy '*' --proto '=http' --max-time 2 --max-filesize 65536 \
        --write-out '%{http_code}' "http://127.0.0.1:$port/api/$1") || return "$?"
    [[ "$response" == *200 ]] || return 22
    printf '%s' "${response%200}"
}
field() {
    printf '%s' "$1" | plutil -extract "$2" raw -expect "$3" -o - - 2>/dev/null || :
}

detect() {
    local health rc sync backup
    worker_port
    state=unknown
    if health=$(get_local health); then
        # A random HTTP server or a login page is not a memory worker.
        if [[ "$(field "$health" status string)" != ok ||
              ! "$(field "$health" version string)" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ||
              "$(field "$health" mcpReady bool)" == "" ]]; then return; fi
        state=starting
        [[ "$(field "$health" initialized bool)" == true ]] || return 0
        state=running
        sync=$(get_local sync/status) || sync=''
        backup=$(get_local backup/status) || backup=''
        case "$(field "$sync" configured bool)" in
            true) echo 'Cloud sync configured. Perch Owl pauses memory writes.' ;;
            false) echo 'Sync status available. Cloud sync is off.' ;;
            *) echo 'Sync status unavailable. Memory writes unverified.' ;;
        esac
        case "$(field "$backup" configured bool)" in
            true) echo 'Backup service configured.' ;;
            false) echo 'Backups not configured.' ;;
            *) echo 'Backup status unavailable.' ;;
        esac
    else
        rc=$?
        if has_runtime; then
            state=installed
        elif [[ -e "$data" || -L "$data" || -n "${CLAUDE_MEM_DATA_DIR:-}" ||
                -n "${CLAUDE_MEM_WORKER_PORT:-}" ]]; then
            state=existing-data
        elif [[ $rc == 7 ]]; then
            # Only a refused local connection plus no install or data markers
            # permits a first install. Timeouts and unexpected replies stop it.
            state=missing
        fi
    fi
}

report() {
    case "$state" in
        running) echo 'Claude-Mem: running. Reuse the existing worker.' ;;
        starting) echo 'Claude-Mem: starting. Wait and check again.' ;;
        installed) echo 'Claude-Mem: installed or launcher present. Worker not confirmed. Do not reinstall.' ;;
        existing-data) echo 'Claude-Mem: existing data or custom settings. Resolve the installation path first.' ;;
        unknown) echo 'Claude-Mem: unrecognized or unavailable local service. Check the port before installing.' ;;
        missing) echo 'Claude-Mem: not detected.' ;;
    esac
}

detect
report
if [[ $1 == --check || $state == running ]]; then exit 0; fi
[[ $state == missing ]] || exit 2
[[ $EUID -ne 0 ]] || fail 'Do not use sudo.'
lock="$HOME/.perch-owl-claude-mem-install.lock"
mkdir "$lock" 2>/dev/null || fail 'Another setup may be in progress. Check before retrying.'
trap 'rmdir "$lock" 2>/dev/null || true' EXIT
detect
if [[ $state != missing ]]; then
    report
    [[ $state == running ]] && exit 0
    exit 2
fi

# Use the published CLI, not the similarly named hook launcher. Run outside
# the user's project so its npm scripts and local packages do not participate.
(
    cd "$lock"
    export PATH="$user_path"
    command -v node >/dev/null && command -v npx >/dev/null || fail 'Node.js and npx are required. Install a supported Node LTS first.'
    node -e 'const [m,n]=process.versions.node.split(".").map(Number); process.exit((m===20 && n>=19)||(m===22 && n>=12)||m>22 ? 0 : 1)' ||
        fail 'Use Node 20.19+ (20.x) or 22.12+.'
    echo 'Starting the official installer. Complete personal choices in the local setup window.'
    npx --yes --legacy-peer-deps --registry=https://registry.npmjs.org claude-mem@17.11.0 install --runtime worker --setup browser
)
for delay in 0 1 2 3; do
    sleep "$delay"
    detect
    if [[ $state == running ]]; then break; fi
done
report
[[ $state == running ]] || fail 'Worker not verified. Check setup before retrying. Do not automatically reinstall.'
