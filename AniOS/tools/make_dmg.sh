#!/usr/bin/env bash
#
# Builds the Universal 2 app and packages Ani.dmg.
#
#   ./AniOS/tools/make_dmg.sh
#
# The disk image is laid out with Finder: Ani.app on the left, a symlink to
# /Applications on the right, a branded background and a single instruction.
# The Finder layout is applied through AppleScript, which needs Automation
# permission for the terminal; if that is refused the script still produces a
# working image (app + Applications symlink) and says so.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build-mac"
APP="$BUILD/Build/Products/Release/AniOS.app"
DIST="$ROOT/dist"
STAGE="$BUILD/dmg-stage"
VOLNAME="Ani"
OUT="$DIST/Ani.dmg"
RW="$BUILD/Ani-rw.dmg"

echo "==> Building Universal 2 (arm64 + x86_64)"
xcodebuild build \
  -project "$ROOT/AniOS.xcodeproj" \
  -scheme AniOS \
  -configuration Release \
  -sdk macosx \
  -derivedDataPath "$BUILD" \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO \
  | grep -E "error:|BUILD (SUCCEEDED|FAILED)" || true

[ -d "$APP" ] || { echo "No app at $APP"; exit 1; }
echo "    architectures: $(lipo -archs "$APP/Contents/MacOS/AniOS")"

echo "==> Staging"
rm -rf "$STAGE" "$RW" "$OUT"
mkdir -p "$STAGE/.background" "$DIST"
cp -R "$APP" "$STAGE/Ani.app"
ln -s /Applications "$STAGE/Applications"

# Ad-hoc signature: enough for the app to launch locally without a developer
# identity. It is NOT notarised; a downloaded copy still needs Gatekeeper's
# "Open" confirmation.
codesign --force --deep --sign - "$STAGE/Ani.app" >/dev/null 2>&1 && echo "    ad-hoc signed" || echo "    signing skipped"
cp "$ROOT/Branding/dmg/dmg-background.png" "$STAGE/.background/dmg-background.png"
if command -v tiffutil >/dev/null 2>&1; then
  tiffutil -cathidpicheck \
    "$ROOT/Branding/dmg/dmg-background.png" \
    "$ROOT/Branding/dmg/dmg-background@2x.png" \
    -out "$STAGE/.background/dmg-background.tiff" >/dev/null 2>&1 || true
fi
BACKGROUND="dmg-background.png"
[ -f "$STAGE/.background/dmg-background.tiff" ] && BACKGROUND="dmg-background.tiff"

echo "==> Creating read-write image"
hdiutil create -srcfolder "$STAGE" -volname "$VOLNAME" -fs HFS+ \
  -format UDRW -ov "$RW" >/dev/null

MOUNT_POINT="$(hdiutil attach "$RW" -readwrite -noverify -noautoopen | tail -1 | awk -F'\t' '{print $NF}')"
echo "    mounted at $MOUNT_POINT"

cat > "$BUILD/dmg-layout.applescript" <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOLNAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 160, 860, 560}
        set theViewOptions to the icon view options of container window
        set arrangement of theViewOptions to not arranged
        set icon size of theViewOptions to 120
        set text size of theViewOptions to 12
        try
            set background picture of theViewOptions to file ".background:$BACKGROUND"
        end try
        set position of item "Ani.app" of container window to {165, 200}
        set position of item "Applications" of container window to {495, 200}
        close
        open
        update without registering applications
        delay 2
        close
    end tell
end tell
APPLESCRIPT

echo "==> Applying Finder layout"
osascript "$BUILD/dmg-layout.applescript" 2>"$BUILD/dmg-layout.log" &
LAYOUT_PID=$!
for _ in $(seq 1 45); do
  kill -0 "$LAYOUT_PID" 2>/dev/null || break
  sleep 1
done
kill "$LAYOUT_PID" 2>/dev/null || true

if [ -f "$MOUNT_POINT/.DS_Store" ]; then
  echo "    Finder layout written"
  LAYOUT="custom background, icon positions and Applications shortcut"
else
  echo "    Finder layout could not be scripted here (see build-mac/dmg-layout.log);"
  echo "    the image still contains Ani.app and the Applications shortcut."
  LAYOUT="Applications shortcut only (Finder layout not scripted)"
fi

sync
hdiutil detach "$MOUNT_POINT" >/dev/null

echo "==> Compressing"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$OUT" -ov >/dev/null
rm -f "$RW"

echo "==> Verifying image"
hdiutil detach "/Volumes/$VOLNAME" >/dev/null 2>&1 || true
hdiutil attach "$OUT" -nobrowse -noautoopen -readonly >/dev/null
VERIFY_DIR="/Volumes/$VOLNAME"
ARCHS="$(lipo -archs "$VERIFY_DIR/Ani.app/Contents/MacOS/AniOS")"
[ -L "$VERIFY_DIR/Applications" ] && LINKS="yes" || LINKS="no"
SIZE="$(du -sh "$OUT" | awk '{print $1}')"
hdiutil detach "$VERIFY_DIR" >/dev/null

echo
echo "Ani.dmg  $OUT  ($SIZE)"
echo "  executable architectures : $ARCHS"
echo "  Applications symlink     : $LINKS"
echo "  Finder layout            : $LAYOUT"
