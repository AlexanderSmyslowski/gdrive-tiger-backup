#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

usage() {
  printf 'Usage: %s [--expect-unsigned|--expect-signed] [--expect-notarized] PACKAGE\n' "$0" >&2
}

SIGNATURE_EXPECTATION="any"
EXPECT_NOTARIZED=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --expect-unsigned|--expect-signed)
      SIGNATURE_EXPECTATION="${1#--expect-}"
      shift
      ;;
    --expect-notarized)
      SIGNATURE_EXPECTATION="signed"
      EXPECT_NOTARIZED=1
      shift
      ;;
    --)
      shift
      break
      ;;
    -*)
      usage
      exit 64
      ;;
    *)
      break
      ;;
  esac
done

if [[ $# -ne 1 || ! -f "$1" ]]; then
  usage
  exit 64
fi

PKG_PATH="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
VERIFY_ROOT="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/gdrive-pkg-verify.XXXXXX")"
EXPANDED_PKG="$VERIFY_ROOT/expanded"

cleanup() {
  "$ROOT/scripts/trash-path.sh" "$VERIFY_ROOT" >/dev/null 2>&1 || true
}
trap cleanup EXIT

pkg_sig_status=0
pkg_sig_output="$(/usr/sbin/pkgutil --check-signature "$PKG_PATH" 2>&1)" || pkg_sig_status=$?
pkg_has_signature=0
if [[ $pkg_sig_status -eq 0 ]] && /usr/bin/grep -Fq 'Status: signed by' <<<"$pkg_sig_output"; then
  pkg_has_signature=1
elif [[ $pkg_sig_status -ne 0 ]] && ! /usr/bin/grep -Fq 'Status: no signature' <<<"$pkg_sig_output"; then
  # Any non-zero exit other than "Status: no signature" means a signature exists (e.g. broken or untrusted).
  pkg_has_signature=1
fi

if [[ "$SIGNATURE_EXPECTATION" == "unsigned" && $pkg_has_signature -ne 0 ]]; then
  printf 'Expected an unsigned package, but a signature is present: %s\n' "$PKG_PATH" >&2
  exit 1
fi
if [[ "$SIGNATURE_EXPECTATION" == "signed" ]]; then
  if [[ $pkg_has_signature -eq 0 ]]; then
    printf 'Expected a signed package, but no signature is present: %s\n' "$PKG_PATH" >&2
    exit 1
  fi
  if [[ $pkg_sig_status -ne 0 ]]; then
    printf '%s\n' "$pkg_sig_output" >&2
    exit 1
  fi
  printf '%s\n' "$pkg_sig_output"
fi

/usr/sbin/pkgutil --expand-full "$PKG_PATH" "$EXPANDED_PKG"

PACKAGE_INFO="$EXPANDED_PKG/PackageInfo"
PAYLOAD_ROOT="$EXPANDED_PKG/Payload"
APP_PATH="$PAYLOAD_ROOT/Applications/GDrive Backup Tiger.app"
APP_EXECUTABLE="$APP_PATH/Contents/MacOS/GDriveBackupTiger"
BACKUP_SCRIPT="$PAYLOAD_ROOT/usr/local/bin/backup-google-drive.sh"
LAUNCH_AGENT="$PAYLOAD_ROOT/usr/local/share/gdrive-tiger-backup/launchd/com.commcats.gdrivebackup.plist"
POSTINSTALL="$EXPANDED_PKG/Scripts/postinstall"
BUNDLED_TOOLS="$PAYLOAD_ROOT/usr/local/libexec/gdrive-tiger-backup"

required_files=(
  "$PACKAGE_INFO"
  "$APP_PATH/Contents/Info.plist"
  "$APP_EXECUTABLE"
  "$BACKUP_SCRIPT"
  "$LAUNCH_AGENT"
  "$POSTINSTALL"
  "$BUNDLED_TOOLS/lib/platform-macos.sh"
  "$BUNDLED_TOOLS/bin/rclone"
  "$BUNDLED_TOOLS/bin/jq"
  "$BUNDLED_TOOLS/licenses/rclone-COPYING.txt"
  "$BUNDLED_TOOLS/licenses/jq-COPYING.txt"
)

for required_file in "${required_files[@]}"; do
  if [[ ! -f "$required_file" ]]; then
    printf 'Required package file is missing: %s\n' "$required_file" >&2
    exit 1
  fi
done

metadata_file="$(/usr/bin/find "$PAYLOAD_ROOT" \( -name '._*' -o -name '.DS_Store' \) -print -quit)"
if [[ -n "$metadata_file" ]]; then
  printf 'Package contains unwanted Finder metadata: %s\n' "$metadata_file" >&2
  exit 1
fi

if [[ ! -x "$APP_EXECUTABLE" || ! -x "$BACKUP_SCRIPT" || ! -x "$POSTINSTALL" ]]; then
  printf '%s\n' 'Package executable permissions are incomplete.' >&2
  exit 1
fi

# Newer lipo releases accept only one architecture per -verify_arch call.
for required_arch in arm64 x86_64; do
  if ! /usr/bin/lipo "$APP_EXECUTABLE" -verify_arch "$required_arch"; then
    printf '%s\n' 'Packaged app is not a Universal 2 arm64/x86_64 binary.' >&2
    exit 1
  fi
done

# shellcheck source=packaging/bundled-tools.conf
source "$ROOT/packaging/bundled-tools.conf"
for tool in rclone jq; do
  if [[ ! -x "$BUNDLED_TOOLS/bin/$tool" ]]; then
    printf 'Bundled %s is not executable.\n' "$tool" >&2
    exit 1
  fi
  for required_arch in arm64 x86_64; do
    if ! /usr/bin/lipo "$BUNDLED_TOOLS/bin/$tool" -verify_arch "$required_arch"; then
      printf 'Bundled %s is not a universal arm64/x86_64 binary.\n' "$tool" >&2
      exit 1
    fi
  done
done
if [[ "$("$BUNDLED_TOOLS/bin/rclone" version 2>/dev/null | /usr/bin/head -1)" != "rclone $RCLONE_VERSION" ||
      "$("$BUNDLED_TOOLS/bin/jq" --version 2>/dev/null)" != "$JQ_VERSION" ]]; then
  printf '%s\n' 'Bundled tool versions do not match packaging/bundled-tools.conf.' >&2
  exit 1
fi

build_info="$(/usr/bin/vtool -show-build "$APP_EXECUTABLE")"
minos_count=0
while IFS= read -r minos; do
  [[ -n "$minos" ]] || continue
  minos_count=$((minos_count + 1))
  if [[ "$minos" != "13.0" ]]; then
    printf 'Packaged app has unexpected deployment target: %s\n' "$minos" >&2
    exit 1
  fi
done < <(/usr/bin/awk '$1 == "minos" { print $2 }' <<<"$build_info")
if [[ "$minos_count" != "2" ]]; then
  printf 'Expected deployment metadata for two architectures, found %s.\n' "$minos_count" >&2
  exit 1
fi

package_identifier="$(/usr/bin/xmllint --xpath 'string(/pkg-info/@identifier)' "$PACKAGE_INFO")"
package_version="$(/usr/bin/xmllint --xpath 'string(/pkg-info/@version)' "$PACKAGE_INFO")"
install_location="$(/usr/bin/xmllint --xpath 'string(/pkg-info/@install-location)' "$PACKAGE_INFO")"
app_version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw -o - "$APP_PATH/Contents/Info.plist")"

if [[ "$package_identifier" != "com.commcats.gdrivebackup" ]]; then
  printf 'Package identifier is incorrect: %s\n' "$package_identifier" >&2
  exit 1
fi
if [[ "$package_version" != "$app_version" ]]; then
  printf 'Package version %s does not match app version %s.\n' \
    "$package_version" "$app_version" >&2
  exit 1
fi
if [[ "$install_location" != "/" ]]; then
  printf 'Package install location is incorrect: %s\n' "$install_location" >&2
  exit 1
fi

/usr/bin/plutil -lint "$APP_PATH/Contents/Info.plist" "$LAUNCH_AGENT" >/dev/null
/bin/bash -n "$BACKUP_SCRIPT" "$POSTINSTALL"
if ! /usr/bin/grep -Fq "/bin/chmod 600 \"\$config_file\"" "$POSTINSTALL"; then
  printf '%s\n' 'Postinstall does not enforce private config permissions.' >&2
  exit 1
fi
/usr/bin/codesign --verify --deep --strict "$APP_PATH"
APP_ENTITLEMENTS="$VERIFY_ROOT/app-entitlements.plist"
has_time_sensitive_entitlement=0
if /usr/bin/codesign --display --entitlements :- "$APP_PATH" \
     >"$APP_ENTITLEMENTS" 2>/dev/null &&
   [[ "$(/usr/libexec/PlistBuddy \
        -c 'Print :com.apple.developer.usernotifications.time-sensitive' \
        "$APP_ENTITLEMENTS" 2>/dev/null || true)" == "true" ]]; then
  has_time_sensitive_entitlement=1
fi

if [[ $has_time_sensitive_entitlement -ne 0 ]]; then
  printf '%s\n' \
    'Packaged app must not carry the restricted time-sensitive notification entitlement.' >&2
  exit 1
fi

if [[ "$SIGNATURE_EXPECTATION" == "signed" ]]; then
  # The installer and embedded app have independent signatures. Validate the
  # app authority directly instead of inferring it from the outer package.
  app_signature="$(/usr/bin/codesign --display --verbose=4 "$APP_PATH" 2>&1)"
  if ! /usr/bin/grep -Fq 'Authority=Developer ID Application:' <<<"$app_signature"; then
    printf '%s\n' 'Signed package does not contain a Developer ID Application-signed app.' >&2
    exit 1
  fi
  if ! /usr/bin/grep -Eq 'flags=.*\(runtime\)' <<<"$app_signature"; then
    printf '%s\n' 'Signed app does not enable hardened runtime.' >&2
    exit 1
  fi
  for tool in rclone jq; do
    /usr/bin/codesign --verify --strict "$BUNDLED_TOOLS/bin/$tool"
    tool_signature="$(/usr/bin/codesign --display --verbose=4 "$BUNDLED_TOOLS/bin/$tool" 2>&1)"
    if ! /usr/bin/grep -Fq 'Authority=Developer ID Application:' <<<"$tool_signature" ||
       ! /usr/bin/grep -Eq 'flags=.*\(runtime\)' <<<"$tool_signature"; then
      printf 'Bundled %s is not Developer ID signed with hardened runtime.\n' "$tool" >&2
      exit 1
    fi
  done
fi

if [[ "$EXPECT_NOTARIZED" == "1" ]]; then
  /usr/bin/xcrun stapler validate "$PKG_PATH"
  /usr/sbin/spctl -a -vv -t install "$PKG_PATH"
fi

printf 'Package smoke verification passed: %s\n' "$PKG_PATH"
