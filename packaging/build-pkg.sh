#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(/usr/bin/plutil -extract CFBundleShortVersionString raw -o - "$ROOT/macos/GDriveBackupTiger/Info.plist")"
IDENTIFIER="com.commcats.gdrivebackup"
PKG_NAME="GDrive-Backup-Tiger-${VERSION}.pkg"
APP_SIGN_IDENTITY="${APP_SIGN_IDENTITY:-}"
INSTALLER_SIGN_IDENTITY="${INSTALLER_SIGN_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
NOTARY_API_KEY_PATH="${NOTARY_API_KEY_PATH:-}"
NOTARY_API_KEY_ID="${NOTARY_API_KEY_ID:-}"
NOTARY_API_ISSUER_ID="${NOTARY_API_ISSUER_ID:-}"
export COPYFILE_DISABLE=1

if [[ ( -n "$APP_SIGN_IDENTITY" && -z "$INSTALLER_SIGN_IDENTITY" ) ||
      ( -z "$APP_SIGN_IDENTITY" && -n "$INSTALLER_SIGN_IDENTITY" ) ]]; then
  printf '%s\n' \
    'APP_SIGN_IDENTITY and INSTALLER_SIGN_IDENTITY must be provided together.' >&2
  exit 64
fi

has_notary_api=0
if [[ -n "$NOTARY_API_KEY_PATH" || -n "$NOTARY_API_KEY_ID" || -n "$NOTARY_API_ISSUER_ID" ]]; then
  if [[ -z "$NOTARY_API_KEY_PATH" || -z "$NOTARY_API_KEY_ID" || -z "$NOTARY_API_ISSUER_ID" ]]; then
    printf '%s\n' \
      'NOTARY_API_KEY_PATH, NOTARY_API_KEY_ID, and NOTARY_API_ISSUER_ID must be provided together.' >&2
    exit 64
  fi
  if [[ ! -f "$NOTARY_API_KEY_PATH" ]]; then
    printf 'NOTARY_API_KEY_PATH does not exist: %s\n' "$NOTARY_API_KEY_PATH" >&2
    exit 64
  fi
  has_notary_api=1
fi

if [[ ( -n "$NOTARY_PROFILE" || "$has_notary_api" == "1" ) &&
      ( -z "$APP_SIGN_IDENTITY" || -z "$INSTALLER_SIGN_IDENTITY" ) ]]; then
  printf '%s\n' \
    'Notarization requires both APP_SIGN_IDENTITY and INSTALLER_SIGN_IDENTITY.' >&2
  exit 64
fi

BUILD_DIR="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/gdrive-pkg-build.XXXXXX")"
PKG_ROOT="$BUILD_DIR/root"
DIST_DIR="${DIST_DIR:-$ROOT/dist}"
COMPONENT_PKG="$BUILD_DIR/${PKG_NAME}"
FINAL_PKG="$DIST_DIR/${PKG_NAME}"
APP_PATH="$PKG_ROOT/Applications/GDrive Backup Tiger.app"

cleanup() {
  "$ROOT/scripts/trash-path.sh" "$BUILD_DIR" >/dev/null 2>&1 || true
}
trap cleanup EXIT

mkdir -p "$PKG_ROOT/usr/local/bin" \
  "$PKG_ROOT/usr/local/share/gdrive-tiger-backup/launchd" \
  "$DIST_DIR"

/usr/bin/make -C "$ROOT" build APP_DIR="$APP_PATH" >&2

if [[ -n "$APP_SIGN_IDENTITY" ]]; then
  # A Developer ID signature alone does not authorize protected notification
  # capabilities. Keep this build launchable until a verified provisioning
  # profile flow exists.
  /usr/bin/codesign \
    --force \
    --options runtime \
    --timestamp \
    --sign "$APP_SIGN_IDENTITY" \
    "$APP_PATH/Contents/MacOS/GDriveBackupTiger" >&2
  /usr/bin/codesign \
    --force \
    --options runtime \
    --timestamp \
    --sign "$APP_SIGN_IDENTITY" \
    "$APP_PATH" >&2
fi

/usr/bin/codesign --verify --deep --strict "$APP_PATH"

# The engine sources its platform layer from libexec (see the engine header).
install -d -m 755 "$PKG_ROOT/usr/local/libexec/gdrive-tiger-backup/lib"
install -m 644 "$ROOT/lib/platform-macos.sh" \
  "$PKG_ROOT/usr/local/libexec/gdrive-tiger-backup/lib/platform-macos.sh"
install -m 755 "$ROOT/bin/backup-google-drive.sh" "$PKG_ROOT/usr/local/bin/backup-google-drive.sh"

# Bundled helper tools: the engine and the app use them only when no Homebrew
# copy exists, so existing Homebrew setups keep their own updates.
"$ROOT/scripts/fetch-bundled-tools.sh" \
  "$PKG_ROOT/usr/local/libexec/gdrive-tiger-backup" >/dev/null
if [[ -n "$APP_SIGN_IDENTITY" ]]; then
  for bundled_tool in rclone jq; do
    tool_path="$PKG_ROOT/usr/local/libexec/gdrive-tiger-backup/bin/$bundled_tool"
    /usr/bin/codesign \
      --force \
      --options runtime \
      --timestamp \
      --sign "$APP_SIGN_IDENTITY" \
      "$tool_path" >&2
    /usr/bin/codesign --verify --strict "$tool_path"
  done
fi
install -m 644 "$ROOT/launchd/com.commcats.gdrivebackup.plist" \
  "$PKG_ROOT/usr/local/share/gdrive-tiger-backup/launchd/com.commcats.gdrivebackup.plist"

/usr/bin/xattr -rc "$PKG_ROOT" >/dev/null 2>&1 || true

pkgbuild_args=(
  --root "$PKG_ROOT"
  --scripts "$ROOT/packaging/scripts"
  --identifier "$IDENTIFIER"
  --version "$VERSION"
  --install-location "/"
)

if [[ -n "$INSTALLER_SIGN_IDENTITY" ]]; then
  pkgbuild_args+=(--sign "$INSTALLER_SIGN_IDENTITY" --timestamp)
fi

/usr/bin/pkgbuild "${pkgbuild_args[@]}" "$COMPONENT_PKG" >&2

if [[ -e "$FINAL_PKG" ]]; then
  "$ROOT/scripts/trash-path.sh" "$FINAL_PKG"
fi
/bin/cp "$COMPONENT_PKG" "$FINAL_PKG"

if [[ "$has_notary_api" == "1" ]]; then
  /usr/bin/xcrun notarytool submit \
    "$FINAL_PKG" \
    --key "$NOTARY_API_KEY_PATH" \
    --key-id "$NOTARY_API_KEY_ID" \
    --issuer "$NOTARY_API_ISSUER_ID" \
    --wait >&2
  /usr/bin/xcrun stapler staple "$FINAL_PKG" >&2
  /usr/bin/xcrun stapler validate "$FINAL_PKG" >&2
elif [[ -n "$NOTARY_PROFILE" ]]; then
  /usr/bin/xcrun notarytool submit \
    "$FINAL_PKG" \
    --keychain-profile "$NOTARY_PROFILE" \
    --wait >&2
  /usr/bin/xcrun stapler staple "$FINAL_PKG" >&2
  /usr/bin/xcrun stapler validate "$FINAL_PKG" >&2
fi

printf '%s\n' "$FINAL_PKG"
