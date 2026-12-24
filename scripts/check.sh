#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/ToDoAnything.app/Contents/MacOS/ToDoAnything
"$app" --measure | tee dist/ToDoAnything-memory.txt
awk '/peak_bytes/ {split($3,p,"="); if(p[2]>peak) peak=p[2]} END {
 if(!peak) exit 1
 printf "Peak %.2f MiB (%d bytes)\n",peak/1048576,peak
 if(peak>10000000) print "::warning::Above the requested 10 MB budget"
}' dist/ToDoAnything-memory.txt
python3 tests/import_fixtures.py
"$app" --measure --snapshot
python3 tests/import_fixtures.py --english
"$app" --measure --snapshot --english
"$app" --measure --long-notes | tee -a dist/ToDoAnything-memory.txt
awk '/^long_/ {split($3,p,"="); if(p[2]>peak) peak=p[2]} END {
 if(!peak) exit 1
 printf "Long notes peak %.2f MiB (%d bytes)\n",peak/1048576,peak
}' dist/ToDoAnything-memory.txt
# Exercise an isolated install from the real image. Never address /Applications or user task data.
sandbox="build/upgrade test"
mkdir -p "$sandbox"
installed="$sandbox/ToDoAnything.app"
ditto build/ToDoAnything.app "$installed"
plutil -replace CFBundleShortVersionString -string 0.4.0 "$installed/Contents/Info.plist"
plutil -replace CFBundleVersion -string 5 "$installed/Contents/Info.plist"
codesign --force --sign - "$installed"
xcrun swiftc -D UPDATE_TESTS -swift-version 5 -import-objc-header mac/Bridge.h mac/Language.swift mac/UpdateEngine.swift mac/UpdateInstall.swift tests/update/main.swift -o build/test-updates
version=$(plutil -extract CFBundleShortVersionString raw mac/Info.plist)
build/test-updates "dist/ToDoAnything-$version-preview-$(uname -m).dmg"

if [[ "${STRICT_MEMORY:-0}" == 1 ]]; then
  awk '/peak_bytes/ {split($3,p,"="); if(p[2]>10000000) exit 1}' dist/ToDoAnything-memory.txt
fi
