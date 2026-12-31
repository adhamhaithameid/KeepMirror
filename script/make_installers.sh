#!/usr/bin/env bash
set -euo pipefail

APP_NAME="KeepMirror"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/KeepMirror.xcodeproj"
DERIVED_DATA="$ROOT_DIR/.derived-data-release"
RELEASE_DIR="$ROOT_DIR/release"
DMG_ROOT="$RELEASE_DIR/.dmg-root"
DMG_MOUNT="/private/tmp/KeepMirror-dmg-mount"
DMG_BACKGROUND="$DMG_ROOT/.background/installer-background.png"
TEMP_DMG="$RELEASE_DIR/$APP_NAME-temp.dmg"
BUILD_LOG="$RELEASE_DIR/release-build.log"
DMG_DEVICE=""

version_from_project() {
  awk '/MARKETING_VERSION:/ { print $2; exit }' "$ROOT_DIR/project.yml"
}

VERSION="$(version_from_project)"
BUILD_APP="$DERIVED_DATA/Build/Products/Release/$APP_NAME.app"
RELEASE_APP="$RELEASE_DIR/$APP_NAME.app"
ZIP_PATH="$RELEASE_DIR/$APP_NAME-$VERSION-universal.zip"
DMG_PATH="$RELEASE_DIR/$APP_NAME-$VERSION-universal.dmg"
PKG_PATH="$RELEASE_DIR/$APP_NAME-$VERSION-universal.pkg"
CHECKSUM_PATH="$RELEASE_DIR/SHA256SUMS.txt"

generate_project_if_needed() {
  if [[ ! -d "$PROJECT_PATH" || "$ROOT_DIR/project.yml" -nt "$PROJECT_PATH" ]]; then
    xcodegen generate --spec "$ROOT_DIR/project.yml" >/dev/null
  fi
}

build_release_app() {
  rm -rf "$BUILD_APP"
  xcodebuild \
    -project "$PROJECT_PATH" \
    -scheme "$APP_NAME" \
    -configuration Release \
    -derivedDataPath "$DERIVED_DATA" \
    -destination 'generic/platform=macOS' \
    ONLY_ACTIVE_ARCH=NO \
    build >"$BUILD_LOG" 2>&1 || {
      tail -n 200 "$BUILD_LOG" >&2
      return 1
    }
}

verify_bundle_contents() {
  [[ -x "$RELEASE_APP/Contents/MacOS/$APP_NAME" ]]
  lipo "$RELEASE_APP/Contents/MacOS/$APP_NAME" -verify_arch arm64
  lipo "$RELEASE_APP/Contents/MacOS/$APP_NAME" -verify_arch x86_64
  [[ -d "$RELEASE_APP/Contents/Frameworks/Sparkle.framework" ]]
  [[ -f "$RELEASE_APP/Contents/Resources/profile.png" ]]
  [[ -f "$RELEASE_APP/Contents/Resources/KeepMirror.icns" ]]
}

create_dmg_background() {
  /usr/bin/env swift "$ROOT_DIR/script/create_dmg_background.swift" "$DMG_BACKGROUND"
}

detach_dmg_mount() {
  local attempt

  for attempt in 1 2 3 4 5; do
    if [[ -z "$DMG_DEVICE" ]] && ! mount | grep -F "on $DMG_MOUNT " >/dev/null 2>&1; then
      return 0
    fi

    if [[ -n "$DMG_DEVICE" ]]; then
      if hdiutil detach "$DMG_DEVICE" -quiet >/dev/null 2>&1; then
        DMG_DEVICE=""
        return 0
      fi
    elif hdiutil detach "$DMG_MOUNT" -quiet >/dev/null 2>&1; then
      return 0
    fi

    sleep 1
  done

  if [[ -n "$DMG_DEVICE" ]]; then
    hdiutil detach "$DMG_DEVICE" -force -quiet >/dev/null 2>&1 || true
    DMG_DEVICE=""
  elif mount | grep -F "on $DMG_MOUNT " >/dev/null 2>&1; then
    hdiutil detach "$DMG_MOUNT" -force -quiet >/dev/null 2>&1 || true
  fi
}

customize_dmg_window() {
  detach_dmg_mount
  rm -rf "$DMG_MOUNT" >/dev/null 2>&1 || true
  mkdir -p "$DMG_MOUNT"

  DMG_DEVICE="$(
    hdiutil attach "$TEMP_DMG" -mountpoint "$DMG_MOUNT" -readwrite -noverify -noautoopen |
      awk '/^\/dev\// { device = $1 } END { print device }'
  )"

  # Window layout is cosmetic; headless CI runners may refuse to script Finder.
  osascript <<EOF >/dev/null || echo "warning: could not style the DMG window" >&2
tell application "Finder"
  set mountedFolder to POSIX file "$DMG_MOUNT" as alias
  open mountedFolder
  delay 1
  set dmgWindow to container window of mountedFolder
  set current view of dmgWindow to icon view
  set toolbar visible of dmgWindow to false
  set statusbar visible of dmgWindow to false
  set bounds of dmgWindow to {120, 120, 820, 540}
  set theViewOptions to the icon view options of dmgWindow
  set arrangement of theViewOptions to not arranged
  set icon size of theViewOptions to 112
  set text size of theViewOptions to 14
  set background picture of theViewOptions to POSIX file "$DMG_MOUNT/.background/installer-background.png" as alias
  set position of item "$APP_NAME.app" of mountedFolder to {180, 232}
  set position of item "Applications" of mountedFolder to {500, 232}
  close dmgWindow
  open mountedFolder
  delay 1
  set dmgWindow to container window of mountedFolder
  close dmgWindow
end tell
EOF

  /usr/bin/SetFile -a V "$DMG_MOUNT/.background" >/dev/null 2>&1 || true
  sync
  sleep 1
  detach_dmg_mount
}

# Component installer for people who prefer a wizard (or MDM) over drag-and-drop.
build_pkg() {
  local root="$RELEASE_DIR/.pkg-root"
  local components="$RELEASE_DIR/.components.plist"
  mkdir -p "$root"
  ditto "$RELEASE_APP" "$root/$APP_NAME.app"
  pkgbuild --analyze --root "$root" "$components" >/dev/null
  # Always install into /Applications, even if another copy exists elsewhere.
  plutil -replace 0.BundleIsRelocatable -bool NO "$components"
  pkgbuild --root "$root" --component-plist "$components" \
    --install-location /Applications --identifier com.adhamhaithameid.keepmirror \
    --version "$VERSION" "$PKG_PATH" >/dev/null
  rm -rf "$root" "$components"
}

# Smaller single-architecture downloads.
build_thin_zips() {
  local arch thin
  for arch in arm64 x86_64; do
    thin="$RELEASE_DIR/.thin-$arch/$APP_NAME.app"
    ditto --arch "$arch" "$RELEASE_APP" "$thin"
    /usr/bin/codesign --force --deep --sign - --timestamp=none "$thin" 2>/dev/null
    ditto -c -k --sequesterRsrc --keepParent "$thin" "$RELEASE_DIR/$APP_NAME-$VERSION-$arch.zip"
    rm -rf "$RELEASE_DIR/.thin-$arch"
  done
}

verify_dmg_contents() {
  detach_dmg_mount
  rm -rf "$DMG_MOUNT" >/dev/null 2>&1 || true
  mkdir -p "$DMG_MOUNT"

  hdiutil attach "$DMG_PATH" -mountpoint "$DMG_MOUNT" -readonly -noverify -noautoopen -quiet
  [[ -d "$DMG_MOUNT/$APP_NAME.app" ]]
  [[ -L "$DMG_MOUNT/Applications" ]]
  [[ -f "$DMG_MOUNT/.background/installer-background.png" ]]
  detach_dmg_mount
}

cleanup() {
  detach_dmg_mount
  rm -f "$TEMP_DMG"
  rm -rf "$DMG_MOUNT" >/dev/null 2>&1 || true
}

rm -rf "$RELEASE_DIR"
mkdir -p "$RELEASE_DIR"
trap cleanup EXIT

generate_project_if_needed
build_release_app

ditto "$BUILD_APP" "$RELEASE_APP"
/usr/bin/codesign --force --sign - --deep --timestamp=none "$RELEASE_APP" 2>/dev/null
/usr/bin/codesign --verify --deep --strict "$RELEASE_APP"
verify_bundle_contents

ditto -c -k --sequesterRsrc --keepParent "$RELEASE_APP" "$ZIP_PATH"

rm -rf "$DMG_ROOT"
mkdir -p "$DMG_ROOT/.background"
ditto "$RELEASE_APP" "$DMG_ROOT/$APP_NAME.app"
ln -s /Applications "$DMG_ROOT/Applications"
create_dmg_background

hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DMG_ROOT" \
  -ov \
  -format UDRW \
  "$TEMP_DMG" >/dev/null
customize_dmg_window
hdiutil convert "$TEMP_DMG" -format UDZO -o "$DMG_PATH" >/dev/null
verify_dmg_contents

build_pkg
build_thin_zips

(cd "$RELEASE_DIR" && shasum -a 256 "$APP_NAME-$VERSION"-* >"$CHECKSUM_PATH")

echo "Created local installable artifacts (ad hoc signed):"
echo "  $RELEASE_APP"
echo "  $ZIP_PATH"
echo "  $DMG_PATH"
echo "  $PKG_PATH"
echo "  $RELEASE_DIR/$APP_NAME-$VERSION-{arm64,x86_64}.zip"
echo "  $CHECKSUM_PATH"
echo "For public notarized builds, run ./script/notarize_release.sh with Developer ID credentials configured."
