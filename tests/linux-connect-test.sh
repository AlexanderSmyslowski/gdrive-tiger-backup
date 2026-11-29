#!/bin/bash
# "drive-backup connect" of the Linux edition: reads the user's own Google
# client file, signs in against a private temporary rclone config, and writes
# the finished remote into the real config only after Drive could be read,
# never while a backup runs. Client secret and token must never appear in a
# command line (other local users can read /proc/*/cmdline).
# rclone is replaced by a recording fake; nothing talks to Google.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
COMMAND="$ROOT/packaging/linux/drive-backup"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/gdrive-linux-connect.XXXXXX")"
failures=0
trap '"$ROOT/scripts/trash-path.sh" "$WORK" >/dev/null 2>&1 || true' EXIT

pass() { printf 'ok - %s\n' "$1"; }
fail() { printf 'not ok - %s\n' "$1"; failures=$((failures + 1)); }

if ! command -v flock >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
  printf 'ok - flock or jq unavailable here # SKIP\n'
  exit 0
fi

ID="123456789012-abcdefghijklmnop.apps.googleusercontent.com"
SECRET="GOCSPX-testsecret_123"

mkdir -p "$WORK/share/bin" "$WORK/fakebin"
printf '#!/bin/bash\nexit 0\n' >"$WORK/share/bin/backup-google-drive.sh"
chmod +x "$WORK/share/bin/backup-google-drive.sh"

# Fake rclone over INI files: the real config is $FAKE_RCLONE_DIR/rclone.conf,
# `--config FILE` picks another. Every argument list is appended to calls.log.
# FAKE_RCLONE_FAIL_SIGNIN=1 makes the sign-in fail.
cat >"$WORK/fakebin/rclone" <<'EOF'
#!/bin/bash
dir="$FAKE_RCLONE_DIR"
printf '%s\n' "$*" >>"$dir/calls.log"
conf="$dir/rclone.conf"
if [[ "$1" == --config ]]; then conf="$2"; shift 2; fi
section() { awk -v n="[$2]" '/^\[.*\]$/ { i = ($0 == n); next } i && NF' "$1" 2>/dev/null; }
case "$1 ${2:-}" in
  "config file") printf 'Configuration file is stored at:\n%s\n' "$conf" ;;
  "listremotes "*) sed -n 's/^\[\(.*\)\]$/\1:/p' "$conf" 2>/dev/null ;;
  "config show") section "$conf" "$3" ;;
  "config update")
    [[ "${FAKE_RCLONE_FAIL_SIGNIN:-0}" == 1 ]] && exit 1
    printf 'token = {"access_token":"new-%s"}\n' "$3" >>"$conf" ;;
  "about "*) section "$conf" "${2%:}" | grep -q '^token = ' ;;
  *) exit 2 ;;
esac
EOF
chmod +x "$WORK/fakebin/rclone"

new_home() {
  HOME_DIR="$WORK/home-$1"
  RC="$WORK/rclone-$1"
  mkdir -p "$HOME_DIR/Downloads" "$RC"
  : >"$RC/calls.log"
}
run_connect() {
  printf '%s' "${1:-}" | env HOME="$HOME_DIR" PATH="$WORK/fakebin:$PATH" FAKE_RCLONE_DIR="$RC" \
    DRIVE_BACKUP_SHARE_DIR="$WORK/share" FAKE_RCLONE_FAIL_SIGNIN="${FAIL_SIGNIN:-0}" TMPDIR="$WORK" \
    /bin/bash "$COMMAND" connect 2>&1
}
desktop_json() { printf '{"installed":{"client_id":"%s","project_id":"p","client_secret":"%s"}}\n' "$ID" "$SECRET"; }
no_secret_in_argv() { ! grep -q -e "$SECRET" -e 'token=' -e 'client_secret' "$RC/calls.log"; }
no_signin_leftovers() { [[ -z "$(find "$WORK" -maxdepth 1 -name 'drive-backup-signin.*')" ]]; }
gdrive() { awk '/^\[.*\]$/ { i = ($0 == "[gdrive]"); next } i && NF' "$RC/rclone.conf"; }

# 1. New remote, client file picked up from Downloads with the default answer.
new_home new
desktop_json >"$HOME_DIR/Downloads/client_secret_42.json"
output="$(run_connect $'\n')"
saved="$HOME_DIR/.config/drive-backup/google-oauth-client.json"
if gdrive | grep -qx "client_id = $ID" && gdrive | grep -qx 'scope = drive.readonly' &&
   gdrive | grep -qx 'token = {"access_token":"new-signin"}' &&
   [[ -f "$saved" && "$(stat -c '%a' "$saved" 2>/dev/null || stat -f '%Lp' "$saved")" == 600 ]] &&
   [[ "$(stat -c '%a' "$RC/rclone.conf" 2>/dev/null || stat -f '%Lp' "$RC/rclone.conf")" == 600 ]] &&
   [[ "$output" != *"$SECRET"* ]] && no_secret_in_argv && no_signin_leftovers; then
  pass "a new remote gets the own client and token through files, never through command lines"
else
  fail "new remote: $output / calls: $(tr '\n' '|' <"$RC/calls.log")"
fi

# 2. An existing remote on rclone's shared client is switched; its other keys
#    and other remotes stay.
new_home switch
printf '[other]\ntype = local\n\n[gdrive]\ntype = drive\nscope = drive.readonly\nroot_folder_id = abc\ntoken = {"access_token":"old"}\n' >"$RC/rclone.conf"
desktop_json >"$HOME_DIR/Downloads/client_secret_42.json"
output="$(run_connect $'\n')"
if gdrive | grep -qx "client_id = $ID" && gdrive | grep -qx 'token = {"access_token":"new-signin"}' &&
   gdrive | grep -qx 'root_folder_id = abc' && ! gdrive | grep -q '"old"' &&
   [[ "$(gdrive | grep -c '^token = ')" == 1 ]] &&
   awk '/^\[other\]$/ { getline; print; exit }' "$RC/rclone.conf" | grep -qx 'type = local' &&
   no_secret_in_argv && no_signin_leftovers; then
  pass "an existing remote takes the new client and token, keeps its other keys and the other remotes"
else
  fail "switch: $output / $(cat "$RC/rclone.conf")"
fi

# 3. A running backup holds the lock: nothing is switched.
new_home busy
printf '[gdrive]\ntype = drive\ntoken = {"access_token":"old"}\n' >"$RC/rclone.conf"
before="$(cat "$RC/rclone.conf")"
desktop_json >"$HOME_DIR/Downloads/client_secret_42.json"
lock="$HOME_DIR/.local/state/drive-backup/backup.lock"
mkdir -p "${lock%/*}"
flock "$lock" sleep 30 &
holder=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do flock -n "$lock" true 2>/dev/null || break; sleep 0.2; done
output="$(run_connect $'\n')"
kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
if [[ "$output" == *"a backup is running"* && "$(cat "$RC/rclone.conf")" == "$before" ]] && no_signin_leftovers; then
  pass "while a backup holds the run lock the remote stays unchanged"
else
  fail "busy lock: $output"
fi

# 4. Sign-in fails: the existing remote stays as it was.
new_home failed
printf '[gdrive]\ntype = drive\ntoken = {"access_token":"old"}\n' >"$RC/rclone.conf"
before="$(cat "$RC/rclone.conf")"
desktop_json >"$HOME_DIR/Downloads/client_secret_42.json"
output="$(FAIL_SIGNIN=1 run_connect $'\n')"
if [[ "$output" == *"is unchanged"* && "$(cat "$RC/rclone.conf")" == "$before" ]] && no_signin_leftovers; then
  pass "a failed sign-in leaves the existing remote unchanged and removes the private sign-in files"
else
  fail "failed sign-in: $output"
fi

# 5. A web client and an unrelated file are refused before any sign-in.
new_home web
printf '{"web":{"client_id":"%s","client_secret":"%s"}}\n' "$ID" "$SECRET" >"$HOME_DIR/Downloads/client_secret_42.json"
output="$(run_connect $'\n')"
printf '{"hello":1}\n' >"$HOME_DIR/other.json"
output2="$(run_connect "$HOME_DIR/other.json"$'\n')"
if [[ "$output" == *'type \"Desktop app\"'* || "$output" == *'type "Desktop app"'* ]] &&
   [[ "$output2" == *"not a Google client file"* ]] &&
   ! grep -q 'config update' "$RC/calls.log"; then
  pass "a web client or an unrelated file is refused before sign-in"
else
  fail "refusal: $output / $output2"
fi

# 6. An encrypted rclone config is not edited.
new_home encrypted
printf '# Encrypted rclone configuration File\n\nRCLONE_ENCRYPT_V0:\nabc\n' >"$RC/rclone.conf"
before="$(cat "$RC/rclone.conf")"
desktop_json >"$HOME_DIR/Downloads/client_secret_42.json"
output="$(run_connect $'\n')"
if [[ "$output" == *"encrypted"* && "$(cat "$RC/rclone.conf")" == "$before" ]] &&
   ! grep -q 'config update' "$RC/calls.log"; then
  pass "an encrypted rclone configuration is left alone"
else
  fail "encrypted: $output"
fi

if (( failures > 0 )); then
  printf '%d Linux connect test(s) failed.\n' "$failures"
  exit 1
fi
printf 'All Linux connect tests passed.\n'
