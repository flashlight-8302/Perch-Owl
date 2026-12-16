#!/bin/bash
# The Perch Owl path uses stock macOS tools. Claude-Mem is a separate opt-in.
set -euo pipefail
user_path=$PATH
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

version=0.1.1
sha256=1f58228f6f9cfe7c2a76c34a8313ca0a3cbe36b9ff105cad4237dcec446109bf
file="Perch-Owl-$version-universal.dmg"
url="https://github.com/flashlight-8302/Perch-Owl/releases/download/v$version/$file"
name="Perch Owl.app"
bundle_id=io.github.baijia-yu.perchowl
fail() { printf 'Perch Owl: %s\n' "$*" >&2; exit 1; }
present() { [[ -e "$1" || -L "$1" ]]; }

[[ $# == 1 ]] || fail 'Choose --check, --install, --install-with-memory or --integrations.'
case "$1" in
    --check|--install|--install-with-memory|--integrations) ;;
    *) fail 'Choose --check, --install, --install-with-memory or --integrations.' ;;
esac
[[ "$(uname -s)" == Darwin ]] || fail 'Run this on the target Mac, not a remote Linux host.'
[[ "$HOME" == /* && "$HOME" != / && -d "$HOME" ]] || fail 'A local user home is required.'
os=$(sw_vers -productVersion)
cpu=$(uname -m)
printf 'macOS %s (%s)\n' "$os" "$cpu"
[[ "${os%%.*}" -ge 14 ]] || fail 'macOS 14 or later is required.'
[[ "$cpu" == arm64 || "$cpu" == x86_64 ]] || fail 'Unsupported CPU.'

scripts=$(cd "$(dirname "$0")" && pwd)
if [[ $1 == --check || $1 == --integrations || $1 == --install-with-memory ]]; then
    PATH="$user_path" /bin/bash "$scripts/claude-mem.sh" --check
fi
if [[ $1 == --install-with-memory ]]; then
    # Keep going to the memory check even when the owl was already installed.
    /bin/bash "$scripts/setup.sh" --install
    PATH="$user_path" exec /bin/bash "$scripts/claude-mem.sh" --install
fi

if [[ $1 == --integrations ]]; then
    # Existence checks only. Presence does not establish login or service health.
    indicator() {
        if [[ -e "$2" ]]; then echo "$1: present"; else echo "$1: not found"; fi
    }
    indicator 'Codex chat index' "$HOME/.codex/state_5.sqlite"
    indicator 'Codex CLI in ChatGPT.app' '/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex'
    exit 0
fi

apps="$HOME/Applications"
check_bundle() {
    local app="$1" plist="$1/Contents/Info.plist"
    [[ -d "$app" && ! -L "$app" && -f "$plist" ]] || fail 'Unexpected app path. Nothing overwritten.'
    [[ "$(plutil -extract CFBundleIdentifier raw "$plist")" == "$bundle_id" ]] || fail 'Unexpected bundle ID.'
    [[ "$(plutil -extract CFBundleExecutable raw "$plist")" == PerchOwl ]] || fail 'Unexpected executable.'
    [[ -x "$app/Contents/MacOS/PerchOwl" && -x "$app/Contents/Resources/Runtime/bin/python3.13" ]] ||
        fail 'Missing app or bundled runtime. Kept existing files.'
    codesign --verify --strict --deep --all-architectures "$app" || fail 'Bundle signature check failed.'
    plutil -extract CFBundleShortVersionString raw "$plist"
}

# Look in both standard locations before any write or network request.
found=0
for app in "$apps/$name" "/Applications/$name"; do
    if present "$app"; then
        installed=$(check_bundle "$app") || fail 'Could not verify existing app. Left it in place.'
        printf 'Existing app: %s (version %s). Left unchanged.\n' "$app" "$installed"
        found=1
    fi
done
if [[ $found == 1 ]]; then exit 0; fi
echo 'Perch Owl not found in the two standard Applications folders.'
if [[ $1 == --check ]]; then exit 0; fi
[[ $EUID -ne 0 ]] || fail 'Install as the current Mac user without sudo.'
[[ ! -L "$apps" ]] || fail 'Applications is a symlink. Choose a local folder manually.'
mkdir -p "$apps"
[[ -O "$apps" && -w "$apps" ]] || fail 'User Applications folder is not writable by its owner.'

work=$(mktemp -d "$apps/.perch-owl.XXXXXXXX")
mount="$work/volume"
attached=0
cleanup() {
    # Only remove this run's private staging directory after a successful detach.
    if [[ $attached == 1 ]] && ! hdiutil detach "$mount" >/dev/null; then
        echo "Could not eject $mount. Left staging files in place." >&2
        return 1
    fi
    rm -rf -- "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

echo "Downloading Perch Owl $version from flashlight-8302/Perch-Owl."
curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --retry 2 --connect-timeout 15 --max-time 180 --output "$work/$file" "$url"
actual=$(shasum -a 256 < "$work/$file")
[[ "${actual%% *}" == "$sha256" ]] || fail 'SHA-256 mismatch. The image was not mounted.'
echo "Verified DMG SHA-256: $sha256"
mkdir "$mount"
hdiutil attach -nobrowse -readonly -mountpoint "$mount" "$work/$file" >/dev/null
attached=1
[[ -d "$mount/$name" && ! -L "$mount/$name" ]] || fail 'Unexpected disk layout.'
ditto "$mount/$name" "$work/$name"
hdiutil detach "$mount" >/dev/null
attached=0
installed=$(check_bundle "$work/$name") || fail 'Staged app failed verification.'
[[ "$installed" == "$version" ]] || fail 'Unexpected app version.'
if present "$apps/$name" || present "/Applications/$name"; then fail 'Another installation appeared. Stopped.'; fi
mv -n "$work/$name" "$apps/"
if present "$work/$name"; then fail 'Destination exists. Nothing overwritten.'; fi
printf 'Installed Perch Owl %s at %s/%s\n' "$version" "$apps" "$name"
echo 'Launch not tested. This build is ad hoc signed and not notarized.'
