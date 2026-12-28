#!/bin/sh
# Runs the probe with the app's real entitlements, using two throwaway folders.
set -eu
cd "$(dirname "$0")/.."
swift build -c release --product GrubProbe
app=build/GrubProbe.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/GrubProbe "$app/Contents/MacOS/Grub"
sed 's/nl.kaapworks.grub/nl.kaapworks.grub.probe/' Support/Info.plist > "$app/Contents/Info.plist"
codesign --force --options runtime --entitlements Support/Grub.entitlements --sign - "$app"
for way in trash permanent; do
  mkdir -p "$HOME/Library/Caches/node-gyp/grub-probe-$way"
  echo test > "$HOME/Library/Caches/node-gyp/grub-probe-$way/file"
done
"$app/Contents/MacOS/Grub"
ls "$HOME/Library/Caches/node-gyp"
