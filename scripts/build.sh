#!/bin/sh
# Builds build/Grub.app, sandboxed and signed. Set GRUB_IDENTITY to a signing identity to share it.
set -eu
cd "$(dirname "$0")/.."
swift build -c release --product Grub
app=build/Grub.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/Grub "$app/Contents/MacOS/Grub"
cp Support/Info.plist "$app/Contents/Info.plist"
codesign --force --options runtime --entitlements Support/Grub.entitlements --sign "${GRUB_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
du -sh "$app"
