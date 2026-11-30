#!/usr/bin/env bash
# Builds an unsigned arm64 iPhone/iPad IPA for a release channel.
#
#   ./AniOS/tools/make_ipa.sh            # stable, Release configuration
#   ./AniOS/tools/make_ipa.sh beta       # pre-release, Release-Beta configuration
#
# Optional overrides for a release pipeline:
#   VERSION=2.1 BUILD=3 ./AniOS/tools/make_ipa.sh beta
#
# The IPA contains no signature. AltStore, SideStore and LiveContainer sign
# apps with the user's own Apple ID when installing; this artifact is the input
# to that process, not an installable package on its own.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHANNEL="${1:-${CHANNEL:-stable}}"
DIST="$ROOT/dist"

case "$CHANNEL" in
  stable)
    CONFIG="Release"
    BUILD_DIR="$ROOT/build-device"
    EXPECTED_BUNDLE="com.anipm.anios"
    ;;
  beta|prerelease)
    CHANNEL="beta"
    CONFIG="Release-Beta"
    BUILD_DIR="$ROOT/build-device-beta"
    EXPECTED_BUNDLE="com.anipm.anios.beta"
    ;;
  *)
    echo "Unknown channel '$CHANNEL' (expected stable or beta)" >&2
    exit 2
    ;;
esac

echo "==> Building AniOS ${CHANNEL} for iphoneos (unsigned, arm64, ${CONFIG})"
SETTINGS=()
[ -n "${VERSION:-}" ] && SETTINGS+=("MARKETING_VERSION=${VERSION}")
[ -n "${BUILD:-}" ] && SETTINGS+=("CURRENT_PROJECT_VERSION=${BUILD}")
mkdir -p "$BUILD_DIR"
run_build() {
  xcodebuild build \
    -project "$ROOT/AniOS.xcodeproj" \
    -scheme AniOS \
    -configuration "$CONFIG" \
    -sdk iphoneos \
    -derivedDataPath "$BUILD_DIR" \
    ARCHS=arm64 \
    ONLY_ACTIVE_ARCH=NO \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    EXPANDED_CODE_SIGN_IDENTITY="" "$@"
}
if [ ${#SETTINGS[@]} -gt 0 ]; then
  if ! run_build "${SETTINGS[@]}" >"$BUILD_DIR/build.log" 2>&1; then
    echo "Build failed; last lines of $BUILD_DIR/build.log:" >&2
    tail -40 "$BUILD_DIR/build.log" >&2
    exit 1
  fi
else
  if ! run_build >"$BUILD_DIR/build.log" 2>&1; then
    echo "Build failed; last lines of $BUILD_DIR/build.log:" >&2
    tail -40 "$BUILD_DIR/build.log" >&2
    exit 1
  fi
fi

APP="$BUILD_DIR/Build/Products/${CONFIG}-iphoneos/AniOS.app"
[ -d "$APP" ] || { echo "No app at $APP" >&2; exit 1; }

VERSION_FROM_APP="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Info.plist")"
BUILD_NUMBER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Info.plist")"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
MIN_OS="$(/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$APP/Info.plist")"
DISPLAY_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$APP/Info.plist" 2>/dev/null || echo AniOS)"

if [ "$BUNDLE_ID" != "$EXPECTED_BUNDLE" ]; then
  echo "Refusing to package: bundle is $BUNDLE_ID, expected $EXPECTED_BUNDLE" >&2
  exit 1
fi

if [ "$CHANNEL" = "beta" ]; then
  SUFFIX="-beta"
else
  SUFFIX=""
fi
STAGE="$BUILD_DIR/ipa-stage"
OUT="$DIST/AniOS-${VERSION_FROM_APP}${SUFFIX}-unsigned.ipa"
rm -rf "$STAGE" "$OUT"
mkdir -p "$STAGE/Payload" "$DIST"
cp -R "$APP" "$STAGE/Payload/AniOS.app"
# Strip any nested signature Xcode may have left in frameworks.
find "$STAGE/Payload/AniOS.app" -name "_CodeSignature" -type d -prune -exec rm -rf {} + 2>/dev/null || true
( cd "$STAGE" && zip -qry "$OUT" Payload )

SIZE="$(stat -f%z "$OUT")"
SHA="$(shasum -a 256 "$OUT" | awk '{print $1}')"

echo
echo "AniOS ${VERSION_FROM_APP} (${BUILD_NUMBER}) — ${BUNDLE_ID}"
echo "  Channel: ${CHANNEL}"
echo "  Name   : ${DISPLAY_NAME}"
echo "  IPA    : $OUT"
echo "  Size   : $SIZE bytes"
echo "  SHA-256: $SHA"
echo "  Min OS : $MIN_OS"
echo "  Signed : no (sideloader signs on install)"
