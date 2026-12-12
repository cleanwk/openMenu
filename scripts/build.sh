#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${1:-}" == "--formula" ]]; then
  bin=.build
  mkdir -p "$bin"
  xcrun swiftc -O -whole-module-optimization -swift-version 5 -parse-as-library \
    -target arm64-apple-macos15.0 Sources/OpenMenu/*.swift -o "$bin/OpenMenu"
else
  swift build -c release
  bin=$(swift build -c release --show-bin-path)
fi
app=dist/OpenMenu.app
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
mkdir -p "$app/Contents/"{MacOS,Resources}
install -m 755 "$bin/OpenMenu" "$app/Contents/MacOS/"
ln -sf OpenMenu "$app/Contents/MacOS/om"
cp Resources/Info.plist "$app/Contents/"
cp -R Sources/OpenMenu/Locales/*.lproj "$app/Contents/Resources/"
swift scripts/icon.swift
iconutil -c icns .build/OpenMenu.iconset -o "$app/Contents/Resources/OpenMenu.icns"
codesign -f --sign "${SIGN_IDENTITY:--}" --options runtime "$app"
codesign --verify --strict --verbose "$app"
if [[ "${1:-}" == "--formula" ]]; then exit 0; fi
archive="dist/OpenMenu-$version-$(uname -m).zip"
ditto -c -k --keepParent --norsrc "$app" "$archive"
shasum -a 256 "$archive"
