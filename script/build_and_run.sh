#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="NotchFlow"
BUNDLE_ID="com.dasheng.NotchFlow.v2"
APP_VERSION="1.0.0"
APP_BUILD="100"
MIN_SYSTEM_VERSION="13.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
# Any other .app under the repo that carries the SAME bundle id must be
# unregistered and removed: LaunchServices resolving two paths to one bundle id
# corrupts the app's menu-bar identity and the status item never draws (the icon
# is created but pinned off-screen). dist/staging/ is produced by the dmg
# packaging step and previously leaked a second com.dasheng.NotchFlow bundle.
LEGACY_APP_BUNDLES=(
  "$ROOT_DIR/dist/$APP_NAME.app"
  "$ROOT_DIR/dist/staging/$APP_NAME.app"
)

pkill -x "$APP_NAME" >/dev/null 2>&1 || true

# Unregister the bundle currently occupying the development path before it is
# replaced. This also retires the old com.dasheng.NotchFlow identity during the
# v2 menu-bar migration instead of leaving a stale LaunchServices record.
if [[ -d "$APP_BUNDLE" && -x "$LSREGISTER" ]]; then
  "$LSREGISTER" -u "$APP_BUNDLE" >/dev/null 2>&1 || true
fi

swift build --product "$APP_NAME"
BUILD_BINARY="$(swift build --show-bin-path)/$APP_NAME"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS"
# Copy (not symlink) the binary into the bundle: the executable must live inside
# the .app with a stable code identity. Symlinking it out to .build/ makes macOS
# run the app from a TCC-protected path (~/Desktop) and re-prompt for folder
# access on every rebuild, which blocks the notch panel from showing.
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$APP_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$APP_BUILD</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key>
      <string>$BUNDLE_ID.url</string>
      <key>CFBundleURLSchemes</key>
      <array>
        <string>notchflow</string>
      </array>
    </dict>
  </array>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

/usr/bin/codesign --force --deep --sign - "$APP_BUNDLE"
/usr/bin/codesign --verify --deep --strict "$APP_BUNDLE"

unregister_legacy_apps() {
  for legacy_bundle in "${LEGACY_APP_BUNDLES[@]}"; do
    if [[ -d "$legacy_bundle" ]]; then
      if [[ -x "$LSREGISTER" ]]; then
        "$LSREGISTER" -u "$legacy_bundle" >/dev/null 2>&1 || true
      fi
      rm -rf "$legacy_bundle"
    fi
  done
}

register_app() {
  unregister_legacy_apps
  if [[ -x "$LSREGISTER" ]]; then
    "$LSREGISTER" -f "$APP_BUNDLE" >/dev/null 2>&1 || true
  fi
}

open_app() {
  /usr/bin/open "$APP_BUNDLE"
}

register_app

case "$MODE" in
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    sleep 1
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify]" >&2
    exit 2
    ;;
esac
