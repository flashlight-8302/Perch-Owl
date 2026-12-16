#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
version=${1:-$(/usr/bin/plutil -extract CFBundleShortVersionString raw Info.plist)}
if [[ ! $version =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
    echo 'Expected a numeric version such as 1.2.3' >&2
    exit 2
fi
file="Perch-Owl-$version-universal.dmg"
out="$root/dist/$version"
mkdir -p "$root/.build" "$out"
if [[ -e "$out/$file" || -e "$out/$file.sha256" ]]; then
    echo "Existing build in $out. Move it aside before rebuilding." >&2
    exit 1
fi
work="$(mktemp -d "$root/.build/package.XXXXXXXX")"
cache="$root/.build/independent-downloads"
app="$work/standalone/Perch Owl.app"
echo "Staging in $work"
./build.sh "$work/standalone" --universal
cd "$work"
mkdir -p art/PerchOwl.iconset
xcrun swiftc -target "$(uname -m)-apple-macos14.0" -module-cache-path "$work/art-modules" \
    "$root/AppLanguage.swift" "$root/Status.swift" "$root/Owl.swift" "$root/Perch.swift" \
    "$root/packaging/PackageArt.swift" -o render
./render
iconutil -c icns -o "$PWD/art/PerchOwl.icns" "$PWD/art/PerchOwl.iconset"
cp art/PerchOwl.icns "$app/Contents/Resources/"
plutil -insert CFBundleIconFile -string PerchOwl.icns "$app/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "${GITHUB_RUN_NUMBER:-3}" "$app/Contents/Info.plist"
/usr/bin/python3 -IB "$root/packaging/runtime.py" "$cache" "$app/Contents/Resources/Runtime"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict --deep --all-architectures "$app"
"$app/Contents/Resources/Runtime/bin/python3.13" -IB -m unittest discover -s "$root/tests" -p 'test_*.py'
/usr/bin/python3 -m pip --isolated install --disable-pip-version-check --no-cache-dir \
    --only-binary=:all: --require-hashes --target "$work/tools" \
    --index-url https://pypi.org/simple -r "$root/packaging/requirements.txt"
/usr/bin/python3 -IB - "$work/tools" "$file" "$root/packaging/dmg-settings.py" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import dmgbuild
dmgbuild.build_dmg(sys.argv[2], "Perch Owl", settings_file=sys.argv[3])
PY
hdiutil verify "$file"
mkdir mounted installed home
hdiutil attach -nobrowse -readonly -mountpoint "$work/mounted" "$file"
trap 'hdiutil detach "$work/mounted"' EXIT
test "$(readlink mounted/Applications)" = /Applications
ditto 'mounted/Perch Owl.app' 'installed/Perch Owl.app'
hdiutil detach "$work/mounted"
trap - EXIT
installed="$work/installed/Perch Owl.app"
codesign --verify --deep --strict --all-architectures "$installed"
test "$(plutil -extract CFBundleShortVersionString raw "$installed/Contents/Info.plist")" = "$version"
binary="$installed/Contents/MacOS/PerchOwl"
lipo "$binary" -verify_arch arm64 x86_64
lipo "$installed/Contents/Resources/Runtime/bin/python3.13" -verify_arch arm64 x86_64
env -i HOME="$work/home" PATH=/nonexistent "$binary" --check-install
shasum -a 256 "$file" > "$file.sha256"
shasum -a 256 -c "$file.sha256"
mv "$file" "$file.sha256" "$out/"
echo "Verified $out/$file"
