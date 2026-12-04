#!/bin/bash
# Read-only status commands of the engine (--status, --status-json, --waybar)
# on macOS and Linux: built from the last-run summary and the run history,
# printed to the terminal, never written to the log.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENGINE="$ROOT/bin/backup-google-drive.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/gdrive-status-test.XXXXXX")"
failures=0
trap '"$ROOT/scripts/trash-path.sh" "$WORK" >/dev/null 2>&1 || true' EXIT

pass() { printf 'ok - %s\n' "$1"; }
fail() { printf 'not ok - %s\n' "$1"; failures=$((failures + 1)); }

now="$(date +%s)"
summary="$WORK/last-run.status"
history="$WORK/run-history.tsv"
cat >"$summary" <<EOS
protocol=1
status=success
started_at=$((now - 7300))
finished_at=$((now - 7200))
last_success_at=$((now - 7200))
trigger=schedule
target=nas
destination=/srv/share/GoogleDrive-Backup
EOS
{
  printf 'v1\t%s\tfailure\tnas\t/srv/share/GoogleDrive-Backup\tschedule\t%s\n' "$((now - 90000))" "$((now - 91000))"
  printf 'v1\t%s\tsuccess\tnas\t/srv/share/GoogleDrive-Backup\tschedule\t%s\n' "$((now - 7200))" "$((now - 7300))"
  printf 'v1\t%s\tsuccess\tapfs\t/media/disk/GoogleDrive-Backup\tmanual\t%s\tUUID-1\tSamsung PSSD T7\t1000204886016\tyes\tUSB\n' \
    "$((now - 200000))" "$((now - 201000))"
} >"$history"

# Exercise the packaged Linux timer without accessing the host's systemd.
mkdir "$WORK/bin"
cat >"$WORK/bin/systemctl" <<'SH'
#!/bin/bash
printf '%s\n' 'LoadState=loaded' 'ActiveState=active' 'UnitFileState=enabled'
SH
chmod +x "$WORK/bin/systemctl"

run_engine() {
  env HOME="$WORK/home" GDRIVE_BACKUP_CONFIG=/dev/null GDRIVE_BACKUP_SCHEDULE=daily \
    GDRIVE_BACKUP_PATH="$WORK/bin:$PATH" \
    GDRIVE_BACKUP_SUMMARY_STATE_FILE="$summary" GDRIVE_BACKUP_HISTORY_FILE="$history" \
    GDRIVE_BACKUP_LOG="$WORK/backup.log" GDRIVE_BACKUP_LOCK="$WORK/backup.lock" \
    /bin/bash "$ENGINE" "$@"
}
mkdir -p "$WORK/home"

json="$(run_engine --status-json)"
if [[ "$(jq -r '.status' <<<"$json")" == "success" &&
      "$(jq -r '.last_success_at' <<<"$json")" == "$((now - 7200))" &&
      "$(jq -r '.schedule' <<<"$json")" == "daily" &&
      "$(jq -r '.destinations | length' <<<"$json")" == "2" &&
      "$(jq -r '.destinations[0].target' <<<"$json")" == "nas" &&
      "$(jq -r '.destinations[0].last_failure' <<<"$json")" == "$((now - 90000))" &&
      "$(jq -r '.destinations[1].device' <<<"$json")" == "Samsung PSSD T7" &&
      "$(jq -r '.destinations[1].target' <<<"$json")" == "disk" ]]; then
  pass "status JSON combines the summary and the history per destination"
else
  fail "status JSON: $json"
fi

waybar="$(run_engine --waybar)"
if [[ "$(jq -r '.class' <<<"$waybar")" == "success" && "$(jq -r '.text' <<<"$waybar")" == "✓ 2h" &&
      "$(jq -r '.tooltip' <<<"$waybar")" == *"Samsung PSSD T7: success"* ]]; then
  pass "Waybar output has a short text, a CSS class and a tooltip"
else
  fail "Waybar output: $waybar"
fi

text="$(run_engine --status)"
if [[ "$text" == *"Status:        success"* && "$text" == *"Samsung PSSD T7 · /media/disk/GoogleDrive-Backup"* &&
      "$text" == *"/srv/share/GoogleDrive-Backup"* ]]; then
  pass "status text lists every destination"
else
  fail "status text: $text"
fi

if [[ ! -s "$WORK/backup.log" ]]; then
  pass "status commands write nothing to the backup log"
else
  fail "status wrote to the log: $(cat "$WORK/backup.log")"
fi

old="$WORK/stale.status"
printf 'protocol=1\nstatus=success\nfinished_at=%s\nlast_success_at=%s\n' "$((now - 200000))" "$((now - 200000))" >"$old"
stale="$(env HOME="$WORK/home" GDRIVE_BACKUP_CONFIG=/dev/null GDRIVE_BACKUP_SUMMARY_STATE_FILE="$old" \
  GDRIVE_BACKUP_HISTORY_FILE="$WORK/none.tsv" GDRIVE_BACKUP_LOG="$WORK/backup.log" /bin/bash "$ENGINE" --waybar)"
empty="$(env HOME="$WORK/home" GDRIVE_BACKUP_CONFIG=/dev/null GDRIVE_BACKUP_SUMMARY_STATE_FILE="$WORK/none.status" \
  GDRIVE_BACKUP_HISTORY_FILE="$WORK/none.tsv" GDRIVE_BACKUP_LOG="$WORK/backup.log" /bin/bash "$ENGINE" --status-json)"
if [[ "$(jq -r '.class' <<<"$stale")" == "stale" && "$(jq -r '.status' <<<"$empty")" == "never" &&
      "$(jq -r '.destinations | length' <<<"$empty")" == "0" ]]; then
  pass "an old success is stale and a fresh installation reports never"
else
  fail "stale/empty: $stale / $empty"
fi

# A summary left at "running" by a power loss reads as interrupted, unless a
# backup really holds the run lock.
left="$WORK/left.status"
printf 'protocol=1\nstatus=running\npid=%s\nstarted_at=%s\n' "$$" "$((now - 600))" >"$left"
lock="$WORK/run.lock"
: >"$lock"
status_of() {
  env HOME="$WORK/home" GDRIVE_BACKUP_CONFIG=/dev/null GDRIVE_BACKUP_SUMMARY_STATE_FILE="$left" \
    GDRIVE_BACKUP_HISTORY_FILE="$WORK/none.tsv" GDRIVE_BACKUP_LOG="$WORK/backup.log" \
    GDRIVE_BACKUP_LOCK="$lock" /bin/bash "$ENGINE" --status-json | jq -r '.status + " " + .last_run.status'
}
free_state="$(status_of)"
held_state=""
if command -v flock >/dev/null 2>&1; then
  flock "$lock" sleep 20 &
  holder=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do flock -n "$lock" true 2>/dev/null || break; sleep 0.2; done
  held_state="$(status_of)"
  kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
fi
progress_free=""
progress_held=""
progress_waybar=""
progress_mismatch=""
orphan_status=""
plock="$WORK/progress.lock"
: >"$plock"
printf 'protocol=1\npid=%s\nstarted_at=%s\nlabel=Shared Drive\nphase=3/3\npercent=37\ndetail=29 GiB / 81 GiB\nupdated_at=%s\n' \
  "$$" "$((now - 600))" "$now" >"$WORK/current-progress.status"
progress_free="$(env HOME="$WORK/home" GDRIVE_BACKUP_CONFIG=/dev/null GDRIVE_BACKUP_SUMMARY_STATE_FILE="$left" \
  GDRIVE_BACKUP_HISTORY_FILE="$WORK/none.tsv" GDRIVE_BACKUP_LOG="$WORK/backup.log" \
  GDRIVE_BACKUP_LOCK="$plock" /bin/bash "$ENGINE" --status-json | jq -c '.progress')"
if command -v flock >/dev/null 2>&1; then
  flock "$plock" sleep 20 &
  holder=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do flock -n "$plock" true 2>/dev/null || break; sleep 0.2; done
  progress_held="$(env HOME="$WORK/home" GDRIVE_BACKUP_CONFIG=/dev/null GDRIVE_BACKUP_SUMMARY_STATE_FILE="$left" \
    GDRIVE_BACKUP_HISTORY_FILE="$WORK/none.tsv" GDRIVE_BACKUP_LOG="$WORK/backup.log" \
    GDRIVE_BACKUP_LOCK="$plock" /bin/bash "$ENGINE" --status-json | jq -c '[.progress.area, .progress.phase, .progress.percent]')"
  progress_waybar="$(env HOME="$WORK/home" GDRIVE_BACKUP_CONFIG=/dev/null GDRIVE_BACKUP_SUMMARY_STATE_FILE="$left" \
    GDRIVE_BACKUP_HISTORY_FILE="$WORK/none.tsv" GDRIVE_BACKUP_LOG="$WORK/backup.log" \
    GDRIVE_BACKUP_LOCK="$plock" /bin/bash "$ENGINE" --waybar | jq -r '.text')"
  # The new lock holder has published its progress but not its summary yet.
  printf 'protocol=1\npid=12346\nstarted_at=%s\nphase=2/3\npercent=87\n' "$now" >"$WORK/current-progress.status"
  progress_mismatch="$(env HOME="$WORK/home" GDRIVE_BACKUP_CONFIG=/dev/null GDRIVE_BACKUP_SUMMARY_STATE_FILE="$left" \
    GDRIVE_BACKUP_HISTORY_FILE="$WORK/none.tsv" GDRIVE_BACKUP_LOG="$WORK/backup.log" \
    GDRIVE_BACKUP_LOCK="$plock" /bin/bash "$ENGINE" --status-json | jq -c '.progress')"
  # An unrelated lock holder must not revive a dead run, even with matching records.
  printf 'protocol=1\nstatus=running\npid=2147483647\nstarted_at=%s\n' "$now" >"$left"
  printf 'protocol=1\npid=2147483647\nstarted_at=%s\nphase=2/3\npercent=87\n' "$now" >"$WORK/current-progress.status"
  orphan_status="$(env HOME="$WORK/home" GDRIVE_BACKUP_CONFIG=/dev/null GDRIVE_BACKUP_SUMMARY_STATE_FILE="$left" \
    GDRIVE_BACKUP_HISTORY_FILE="$WORK/none.tsv" GDRIVE_BACKUP_LOG="$WORK/backup.log" \
    GDRIVE_BACKUP_LOCK="$plock" /bin/bash "$ENGINE" --status-json | jq -c '[.status, .progress]')"
  kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
fi
if [[ "$progress_free" == "null" && ( -z "$progress_held" ||
      ( "$progress_held" == '["Shared Drive","3/3",37]' && "$progress_waybar" == "↻ 37%" ) ) ]]; then
  pass "live progress appears only while a backup holds the run lock"
else
  fail "progress: free=$progress_free held=$progress_held waybar=$progress_waybar"
fi

if [[ "$free_state" == "interrupted interrupted" && ( -z "$held_state" || "$held_state" == "running running" ) ]]; then
  pass "a running summary without a lock holder reads as interrupted; with one it stays running"
else
  fail "left running: free=$free_state held=$held_state"
fi

if [[ -n "$progress_mismatch" ]]; then
  if [[ "$progress_mismatch" == "null" ]]; then
    pass "progress from a different run is hidden"
  else
    fail "progress came from a different run: $progress_mismatch"
  fi
fi

if [[ -n "$orphan_status" ]]; then
  if [[ "$orphan_status" == '["interrupted",null]' ]]; then
    pass "another lock holder cannot revive a dead backup"
  else
    fail "a dead backup appeared active: $orphan_status"
  fi
fi

for outcome in cancelled interrupted; do
  case "$outcome" in cancelled) stored=cancelled ;; interrupted) stored=running ;; esac
  printf 'protocol=1\nstatus=%s\nstarted_at=%s\nlast_success_at=%s\n' \
    "$stored" "$now" "$((now - 3600))" >"$summary"
  waybar="$(run_engine --waybar)"
  if [[ "$(jq -r '.class' <<<"$waybar")" == "$outcome" &&
        "$(jq -r '.tooltip' <<<"$waybar")" == *"Last success:"* ]]; then
    pass "Waybar shows $outcome separately from the previous success"
  else
    fail "Waybar $outcome: $waybar"
  fi
done

if (( failures > 0 )); then
  printf '%d status output test(s) failed.\n' "$failures"
  exit 1
fi
printf 'All status output tests passed.\n'
