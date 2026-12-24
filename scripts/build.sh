#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=13.0
arch=$(uname -m)
app=build/ToDoAnything.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" dist
cargo build --locked --release
xcrun swiftc -Osize -whole-module-optimization -swift-version 5 -import-objc-header mac/Bridge.h mac/*.swift \
  target/release/libtodoanything.a -lsqlite3 -framework AppKit -framework CoreText -framework AudioToolbox \
  -o "$app/Contents/MacOS/ToDoAnything"
python3 scripts/chimes.py "$app/Contents/Resources"
cp mac/Info.plist "$app/Contents/Info.plist"
xcrun swift scripts/Icon.swift
iconutil --convert icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
mkdir -p build/image
ditto "$app" build/image/ToDoAnything.app
ln -sfn /Applications build/image/Applications
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
image="dist/ToDoAnything-$version-preview-$arch.dmg"
hdiutil create -ov -volname ToDoAnything -srcfolder build/image -format UDZO "$image"
shasum -a 256 "$image"
