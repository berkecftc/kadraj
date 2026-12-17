#!/bin/bash
# Builds Kadraj.app into ./build
#   ./scripts/build.sh            release build for this Mac
#   UNIVERSAL=1 ./scripts/build.sh  universal (arm64 + x86_64) build
#   ./scripts/build.sh --install  also copies the app to /Applications
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Kadraj"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"

ARCH_FLAGS=()
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

echo "▸ Compiling…"
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"

echo "▸ Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

echo "▸ Signing (ad-hoc)"
# Sign with a stable local certificate when one exists (see scripts/create-signing-cert.sh),
# so macOS keeps the Screen Recording permission across rebuilds. Falls back to ad-hoc.
SIGN_IDENTITY="${SIGN_IDENTITY:-Kadraj Local Signing}"
if security find-certificate -c "$SIGN_IDENTITY" >/dev/null 2>&1; then
  codesign --force --deep --sign "$SIGN_IDENTITY" "$APP" >/dev/null
  echo "✓ Signed with \"$SIGN_IDENTITY\""
else
  codesign --force --deep --sign - "$APP" >/dev/null
  echo "• Ad-hoc signed (run ./scripts/create-signing-cert.sh to keep permissions across builds)"
fi

echo "✓ Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  echo "▸ Installing to /Applications"
  pkill -x "$APP_NAME" 2>/dev/null || true
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" /Applications/
  echo "✓ Installed /Applications/$APP_NAME.app"
fi
