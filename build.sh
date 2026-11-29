#!/bin/bash
# Builds a universal (Apple silicon + Intel) "One Lock.app" into build/, for macOS 13 or later.
#   ./build.sh           build the app
#   ./build.sh install   also copy it to ~/Applications
#   ./build.sh dmg       also make build/One-Lock.dmg to install on other Macs
set -euo pipefail
cd "$(dirname "$0")"

MIN=13.0
for arch in arm64 x86_64; do
  swift build -c release --triple "$arch-apple-macosx$MIN" --scratch-path ".build/$arch"
done

APP="build/One Lock.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create -output "$APP/Contents/MacOS/OneLock" \
  .build/arm64/release/OneLock .build/x86_64/release/OneLock
strip -x "$APP/Contents/MacOS/OneLock"
cp Resources/Info.plist "$APP/Contents/"
[ -f Resources/AppIcon.icns ] || scripts/make-icon.sh
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --timestamp=none -s - "$APP"
echo "built $APP ($(lipo -archs "$APP/Contents/MacOS/OneLock"))"

case "${1:-}" in
  install)
    pkill -x OneLock 2>/dev/null && sleep 1 || true
    rm -rf "$HOME/Applications/One Lock.app"
    cp -R "$APP" "$HOME/Applications/"
    echo "installed ~/Applications/One Lock.app"
    ;;
  dmg)
    STAGE="build/dmg"
    rm -rf "$STAGE" build/One-Lock.dmg
    mkdir -p "$STAGE"
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Applications"
    cp Resources/HOW-TO-OPEN.txt "$STAGE/How to open.txt"
    hdiutil create -volname "One Lock" -srcfolder "$STAGE" -fs HFS+ -format UDZO \
      -imagekey zlib-level=9 -ov build/One-Lock.dmg >/dev/null
    rm -rf "$STAGE"
    echo "made build/One-Lock.dmg ($(du -h build/One-Lock.dmg | cut -f1))"
    ;;
esac
