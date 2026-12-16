#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
p="$(mktemp -d "${TMPDIR:-/tmp}/perch-tests.XXXXXXXX")"
compile() {
    xcrun swiftc -target "$(uname -m)-apple-macos14.0" -module-cache-path "$p/cache" "$@"
}
compile AppLanguage.swift SummaryDigest.swift tests/LanguageTests.swift -o "$p/language-check"
"$p/language-check"
"$p/language-check" --labels -interfaceLanguage en
compile SessionFolds.swift tests/SessionFoldsTests.swift -o "$p/fold-check"
"$p/fold-check"
for t in Backplate Usage SummaryAndBackup; do
    echo "Running Swift suite: $t"
    compile AppLanguage.swift Status.swift Glass.swift Owl.swift Perch.swift Usage.swift Backup.swift SummaryDigest.swift "tests/${t}Tests.swift" -o "$p/$t-check"
    "$p/$t-check" -interfaceLanguage zh-Hans
done
/usr/bin/python3 -IB -m unittest discover -s tests -p 'test_*.py'
