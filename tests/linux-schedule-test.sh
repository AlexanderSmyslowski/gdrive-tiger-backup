#!/bin/bash
# An isolated timer and config exercise schedule changes without a backup run.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/gdrive-linux-schedule.XXXXXX")"
trap '"$ROOT/scripts/trash-path.sh" "$WORK" >/dev/null 2>&1 || true' EXIT
mkdir "$WORK/bin" "$WORK/config" "$WORK/home"
export PATH="$WORK/bin:$PATH" TIMER_FIXTURE="$WORK" HOME="$WORK/home"
printf 'active enabled\n' >"$WORK/timer"
: >"$WORK/operations"
printf 'RCLONE_REMOTE=test\nGDRIVE_BACKUP_SCHEDULE=manual\n' >"$WORK/config/config"
cp "$WORK/config/config" "$WORK/original"
cat >"$WORK/bin/systemctl" <<'SH'
#!/bin/bash
set -eu
read -r active enabled <"$TIMER_FIXTURE/timer"
test "$1" = --user
shift
printf '%s\n' "$*" >>"$TIMER_FIXTURE/operations"
case "$1" in
  show)
    printf 'LoadState=loaded\nActiveState=%s\nUnitFileState=%s\n' "$active" "$enabled"
    exit 0 ;;
  enable)
    enabled=enabled
    [[ "${2:-}" == --now ]] && active=active
    ;;
  disable)
    enabled=disabled
    [[ "${2:-}" == --now ]] && active=inactive
    ;;
  start) active=active ;;
  stop) active=inactive ;;
  *) exit 1 ;;
esac
printf '%s %s\n' "$active" "$enabled" >"$TIMER_FIXTURE/timer"
if [[ "${2:-}" == --now && "${FAIL_TIMER_CHANGE:-0}" == 1 ]]; then exit 1; fi
SH
chmod +x "$WORK/bin/systemctl"
# shellcheck source=lib/platform-linux.sh
source "$ROOT/lib/platform-linux.sh"
failures=0
expect() {
  if [[ "$2" == "$3" ]]; then printf 'ok - %s\n' "$1"
  else printf 'not ok - %s (got %s, expected %s)\n' "$1" "$2" "$3"; failures=$((failures + 1)); fi
}
save() { linux_change_backup_schedule "$WORK/config" "$WORK/backup.lock" "$1"; }
snapshot() { linux_effective_backup_schedule "$1" "$2"; }
expect "legacy manual plus a live timer is hourly" "$(snapshot manual '')" 'hourly true'
expect "explicit manual with a live timer does not copy" "$(snapshot manual manual)" 'manual true'
save manual
expect "manual turns the timer off" "$(cat "$WORK/timer")" 'inactive disabled'
expect "manual is saved explicitly" "$(linux_saved_backup_schedule "$WORK/config")" manual
expect "a stopped timer does not claim daily backups" "$(snapshot daily daily)" 'off true'
save hourly
expect "hourly enables the timer" "$(cat "$WORK/timer")" 'active enabled'
expect "hourly is saved explicitly" "$(linux_saved_backup_schedule "$WORK/config")" hourly
save daily
expect "daily keeps the hourly wakeups for catch-up" "$(cat "$WORK/timer")" 'active enabled'
expect "daily is displayed distinctly" "$(snapshot daily daily)" 'daily true'
FAIL_TIMER_CHANGE=1 save manual >/dev/null 2>&1 && failures=$((failures + 1))
expect "a partial timer failure restores the previous timer" "$(cat "$WORK/timer")" 'active enabled'
expect "a failed timer change keeps the old setting" "$(linux_saved_backup_schedule "$WORK/config")" daily
cmp -s "$WORK/original" "$WORK/config/config" ||
  { printf 'not ok - the existing destination config changed\n'; failures=$((failures + 1)); }

exec 7>>"$WORK/backup.lock"
flock -n 7 || exit 1
before="$(cat "$WORK/operations")"
save manual >/dev/null 2>&1 && failures=$((failures + 1))
expect "an active backup prevents timer mutations" "$(cat "$WORK/operations")" "$before"
exec 7>&-

if [[ "$(uname -s)" == Linux ]]; then
  export GDRIVE_BACKUP_CONFIG_DIR="$WORK/config" GDRIVE_BACKUP_PATH="$PATH" GDRIVE_BACKUP_LOCK="$WORK/backup.lock"
  export GDRIVE_BACKUP_RUN_STATE_FILE="$WORK/run.status"
  DRIVE_BACKUP_SHARE_DIR="$ROOT" "$ROOT/packaging/linux/drive-backup" schedule manual
  GDRIVE_BACKUP_TRIGGER=schedule "$ROOT/bin/backup-google-drive.sh" --run >/dev/null 2>&1
  expect "a queued scheduled backup exits in explicit manual mode" \
    "$(grep '^reason=' "$WORK/run.status" || true)" reason=schedule_manual
  # Simulate the setter committing while a firing is waiting to lock.
  actual_flock="$(command -v flock)"
  export ACTUAL_FLOCK="$actual_flock"
  cat >"$WORK/bin/flock" <<'SH'
#!/bin/bash
"$ACTUAL_FLOCK" "$@" || exit $?
if [[ "${SWITCH_DURING_LOCK:-0}" == 1 ]]; then
  printf 'manual\n' >"$GDRIVE_BACKUP_CONFIG_DIR/schedule-mode"
fi
SH
  chmod +x "$WORK/bin/flock"
  printf 'hourly\n' >"$WORK/config/schedule-mode"
  export NAS_READY_TIMEOUT_SECONDS=0
  SWITCH_DURING_LOCK=1 GDRIVE_BACKUP_TRIGGER=schedule MOUNT_SETTLE_SECONDS=0 \
    GDRIVE_BACKUP_TARGET=nas GDRIVE_BACKUP_NAS_MOUNT="$WORK/missing" \
    "$ROOT/bin/backup-google-drive.sh" --run >/dev/null 2>&1
  expect "a queued firing reads the new mode after taking the lock" \
    "$(grep '^reason=' "$WORK/run.status" || true)" reason=schedule_manual
  json="$("$ROOT/bin/backup-google-drive.sh" --status-json)"
  expect "engine status advertises the actual manual schedule and its control" \
    "$(jq -r '[.schedule,.schedule_can_change]|@tsv' <<<"$json")" $'manual\ttrue'
fi
(( failures == 0 ))
