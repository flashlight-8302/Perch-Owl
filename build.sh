#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
output=${1:?Specify an output directory}
app="$output/Perch Owl.app"
cache="${TMPDIR:-/tmp}/cm-companion-swift-cache"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp projects.py sessions.py custom_api.py codex_catalog.py summary_usage.py \
   examples/status.json LICENSE THIRD_PARTY_NOTICES.md "$app/Contents/Resources/"
cp Info.plist "$app/Contents/Info.plist"

compile() {
    local arch="$1" dest="$2"
    shift 2
    xcrun swiftc -target "$arch-apple-macos14.0" -O -module-name PerchOwl \
        -module-cache-path "$cache" -file-prefix-map "$PWD=." -debug-prefix-map "$PWD=." \
        "$@" ./*.swift -o "$dest"
}
binary="$app/Contents/MacOS/PerchOwl"
if [[ "${2:-}" == --universal ]]; then
    # The caller supplies a fresh staging directory and signs after packaging.
    for arch in arm64 x86_64; do
        compile "$arch" "$output/PerchOwl-$arch" -D BUNDLED_PYTHON
    done
    xcrun lipo -create "$output/PerchOwl-arm64" "$output/PerchOwl-x86_64" -output "$binary"
else
    compile "$(uname -m)" "$binary"
    codesign --force --sign - "$app"
fi
