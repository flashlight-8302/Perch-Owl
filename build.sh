#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
output=${1:?Specify an output directory}
app="$output/Perch Owl.app"
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
cp projects.py sessions.py custom_api.py codex_catalog.py summary_usage.py "$app/Contents/Resources/"
cp Info.plist "$app/Contents/Info.plist"
xcrun swiftc -target "$(uname -m)-apple-macos14.0" -O -module-cache-path "${TMPDIR:-/tmp}/cm-companion-swift-cache" Status.swift Glass.swift GlassPreferences.swift SessionFolds.swift Usage.swift SummaryDigest.swift Summary.swift Backup.swift Experiments.swift Picker.swift PickerPanel.swift Preferences.swift Owl.swift Perch.swift Docking.swift main.swift -o "$app/Contents/MacOS/PerchOwl"
codesign --force --sign - "$app"
