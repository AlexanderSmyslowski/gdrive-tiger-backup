#!/bin/bash
# The Linux release archive holds everything the installer needs, in the
# repository layout, and nothing of the Mac app; on Linux it also installs.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/gdrive-linux-archive.XXXXXX")"
failures=0
trap '"$ROOT/scripts/trash-path.sh" "$WORK" >/dev/null 2>&1 || true' EXIT

pass() { printf 'ok - %s\n' "$1"; }
fail() { printf 'not ok - %s\n' "$1"; failures=$((failures + 1)); }

# Archive the committed HEAD into the work folder, never into dist/.
build() { DRIVE_BACKUP_DIST_DIR="$1" "$ROOT/packaging/linux/build-archive.sh" v0.0.0 HEAD; }
archive="$(build "$WORK/one")" && [[ -s "$archive" ]] ||
  { printf 'not ok - the archive could not be built\n'; exit 1; }
listing="$(tar -tzf "$archive" 2>/dev/null)"

missing=""
for path in bin/backup-google-drive.sh lib/platform-linux.sh packaging/linux/install.sh \
            packaging/linux/drive-backup packaging/linux/drive-backup.service \
            packaging/linux/drive-backup.timer \
            packaging/agent-skill/drive-backup-google-setup/SKILL.md LICENSE PRIVACY.md; do
  grep -qx "drive-backup-0.0.0/$path" <<<"$listing" || missing+=" $path"
done
if [[ -z "$missing" ]] && ! grep -qE '^drive-backup-0\.0\.0/(macos|launchd|packaging/build-pkg)' <<<"$listing"; then
  pass "the archive holds the Linux files in the repository layout and no Mac app"
else
  fail "archive contents:${missing:+ missing$missing}"
fi

second="$(build "$WORK/two")"
if cmp -s "$archive" "$second"; then
  pass "building the same commit twice gives the same archive"
else
  fail "the archive differs between two builds of the same commit"
fi

if [[ "$(uname -s)" == "Linux" ]]; then
  mkdir -p "$WORK/unpacked" "$WORK/home" "$WORK/fakebin"
  tar -xzf "$archive" -C "$WORK/unpacked"
  # The installer only checks that rclone exists; CI images do not ship it.
  command -v rclone >/dev/null 2>&1 || { printf '#!/bin/sh\nexit 0\n' >"$WORK/fakebin/rclone"; chmod +x "$WORK/fakebin/rclone"; }
  if env HOME="$WORK/home" DRIVE_BACKUP_SKIP_SYSTEMCTL=1 \
       PATH="$WORK/home/.local/bin:$WORK/fakebin:$PATH" \
       /bin/bash "$WORK/unpacked/drive-backup-0.0.0/packaging/linux/install.sh" >/dev/null 2>&1 &&
     [[ -x "$WORK/home/.local/bin/drive-backup" &&
        -x "$WORK/home/.local/share/drive-backup/bin/backup-google-drive.sh" ]]; then
    pass "the unpacked archive installs"
  else
    fail "the unpacked archive did not install"
  fi
fi

if (( failures > 0 )); then
  printf '%d Linux archive test(s) failed.\n' "$failures"
  exit 1
fi
printf 'All Linux archive tests passed.\n'
