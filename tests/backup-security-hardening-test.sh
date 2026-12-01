#!/bin/bash
# Security hardening regression tests for config parsing, NAS path containment,
# URL password rejection, Linux CLI input validation, and postinstall safety.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BACKUP_SCRIPT="$ROOT/bin/backup-google-drive.sh"
LINUX_CLI="$ROOT/packaging/linux/drive-backup"
POSTINSTALL="$ROOT/packaging/scripts/postinstall"
failures=0

pass() { printf 'ok - %s\n' "$1"; }
fail() { printf 'not ok - %s\n' "$1"; failures=$((failures + 1)); }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/gdt-security-hardening.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

test_config_parser_never_executes_shell_and_blocks_overrides() {
  local work="$TMP_ROOT/cfg-exec"
  local marker="$work/pwned"
  local fake_bin="$work/fake-bin"
  local config="$work/config.env"
  mkdir -p "$fake_bin"
  cat >"$fake_bin/diskutil" <<SH
#!/bin/bash
: >"$work/override-ran"
exit 0
SH
  chmod +x "$fake_bin/diskutil"

  cat >"$config" <<CFG
GDRIVE_BACKUP_LANG='\$(touch "$marker")'
GDRIVE_BACKUP_VOLUME_NAME="\`touch $marker\`"
PATH="$fake_bin:/usr/bin:/bin"
GDRIVE_BACKUP_DISKUTIL="$fake_bin/diskutil"
BACKUP_ASSUME_YES=1
CFG
  chmod 600 "$config"

  HOME="$work" GDRIVE_BACKUP_CONFIG="$config" \
    "$BACKUP_SCRIPT" --status-json >/dev/null 2>&1 || true

  if [[ ! -e "$marker" && ! -e "$work/override-ran" ]]; then
    pass "config parser does not execute shell syntax or allow binary overrides"
  else
    fail "config parser executed shell syntax or honored blocked overrides"
  fi
}

test_config_parser_rejects_group_writable_and_symlink() {
  local work="$TMP_ROOT/cfg-perm"
  local real_cfg="$work/real.env"
  local link_cfg="$work/link.env"
  mkdir -p "$work"
  printf 'GDRIVE_BACKUP_LANG=en\n' >"$real_cfg"
  chmod 660 "$real_cfg"

  local status_perm=0 status_link=0
  HOME="$work" GDRIVE_BACKUP_CONFIG="$real_cfg" \
    "$BACKUP_SCRIPT" --status-json >/dev/null 2>&1 || status_perm=$?

  chmod 600 "$real_cfg"
  ln -s "$real_cfg" "$link_cfg"
  HOME="$work" GDRIVE_BACKUP_CONFIG="$link_cfg" \
    "$BACKUP_SCRIPT" --status-json >/dev/null 2>&1 || status_link=$?

  if [[ "$status_perm" == "78" && "$status_link" == "78" ]]; then
    pass "config parser rejects group-writable and symlinked config files"
  else
    fail "config parser did not reject unsafe config (perm=$status_perm link=$status_link)"
  fi
}

test_nas_subdir_traversal_and_symlink_escape_rejected() {
  local work="$TMP_ROOT/nas-escape"
  local nas_mount="$work/nas"
  local outside="$work/outside"
  local fake_bin="$work/fake-bin"
  mkdir -p "$nas_mount" "$outside" "$fake_bin"
  ln -s "$outside" "$nas_mount/link-dest"

  cat >"$fake_bin/rclone" <<'SH'
#!/bin/bash
printf 'RCLONE_RAN\n' >"${FAKE_RCLONE_MARKER:?}"
exit 0
SH
  cat >"$fake_bin/flock" <<'SH'
#!/bin/bash
exit 0
SH
  cat >"$fake_bin/mount" <<'SH'
#!/bin/bash
printf '//backup.test/share on %s (smbfs, nodev, nosuid)\n' "${FAKE_NAS_MOUNT:?}"
SH
  cat >"$fake_bin/findmnt" <<'SH'
#!/bin/bash
jq -nc --arg target "${FAKE_NAS_MOUNT:?}" \
  '{filesystems:[{id:77,source:"//backup.test/share",target:$target,fstype:"cifs"}]}'
SH
  chmod +x "$fake_bin"/*

  local s1=0 s2=0
  HOME="$work" \
    GDRIVE_BACKUP_PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
    GDRIVE_BACKUP_CONFIG=/dev/null \
    GDRIVE_BACKUP_TARGET=nas \
    GDRIVE_BACKUP_NAS_MOUNT="$nas_mount" \
    GDRIVE_BACKUP_NAS_SUBDIR="../outside" \
    GDRIVE_BACKUP_MOUNT_BIN="$fake_bin/mount" \
    GDRIVE_BACKUP_CONFIRM=0 \
    GDRIVE_BACKUP_LOCK="$work/lock1" \
    GDRIVE_BACKUP_VERSIONING=0 \
    GDRIVE_BACKUP_RETENTION=0 \
    MOUNT_SETTLE_SECONDS=0 \
    BACKUP_DISABLE_ANIMATION=1 \
    FAKE_NAS_MOUNT="$nas_mount" \
    FAKE_RCLONE_MARKER="$work/rclone1" \
    RCLONE_REMOTE=tdd-remote \
    "$BACKUP_SCRIPT" --run >/dev/null 2>&1 || s1=$?

  HOME="$work" \
    GDRIVE_BACKUP_PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
    GDRIVE_BACKUP_CONFIG=/dev/null \
    GDRIVE_BACKUP_TARGET=nas \
    GDRIVE_BACKUP_NAS_MOUNT="$nas_mount" \
    GDRIVE_BACKUP_NAS_SUBDIR="link-dest" \
    GDRIVE_BACKUP_MOUNT_BIN="$fake_bin/mount" \
    GDRIVE_BACKUP_CONFIRM=0 \
    GDRIVE_BACKUP_LOCK="$work/lock2" \
    GDRIVE_BACKUP_VERSIONING=0 \
    GDRIVE_BACKUP_RETENTION=0 \
    MOUNT_SETTLE_SECONDS=0 \
    BACKUP_DISABLE_ANIMATION=1 \
    FAKE_NAS_MOUNT="$nas_mount" \
    FAKE_RCLONE_MARKER="$work/rclone2" \
    RCLONE_REMOTE=tdd-remote \
    "$BACKUP_SCRIPT" --run >/dev/null 2>&1 || s2=$?

  if [[ "$s1" != "0" && "$s2" != "0" && ! -e "$work/rclone1" && ! -e "$work/rclone2" ]]; then
    pass "NAS destination validation rejects dot-dot subdir traversal and symlink escapes"
  else
    fail "NAS destination validation failed (s1=$s1 s2=$s2)"
  fi
}

test_nas_embedded_password_rejected_across_schemes_and_encoding() {
  local work="$TMP_ROOT/nas-url"
  local fake_bin="$work/fake-bin"
  mkdir -p "$fake_bin" "$work/nas"
  cat >"$fake_bin/rclone" <<'SH'
#!/bin/bash
exit 0
SH
  cat >"$fake_bin/flock" <<'SH'
#!/bin/bash
exit 0
SH
  cat >"$fake_bin/mount" <<'SH'
#!/bin/bash
exit 0
SH
  cat >"$fake_bin/findmnt" <<'SH'
#!/bin/bash
printf '{"filesystems":[]}\n'
SH
  cat >"$fake_bin/mount-helper" <<SH
#!/bin/bash
: >"$work/helper-ran"
exit 0
SH
  chmod +x "$fake_bin"/*

  local url ok=1
  for url in \
    "SMB://user:secret@nas.local/share" \
    "nfs://user:secret@nas.local/export" \
    "smb://user%3asecret@nas.local/share" \
    "smb://user%3Asecret@nas.local/share"; do
    rm -f "$work/helper-ran"
    HOME="$work" \
      GDRIVE_BACKUP_PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
      GDRIVE_BACKUP_CONFIG=/dev/null \
      GDRIVE_BACKUP_TARGET=nas \
      GDRIVE_BACKUP_NAS_MOUNT="$work/nas" \
      GDRIVE_BACKUP_NAS_URL="$url" \
      GDRIVE_BACKUP_MOUNT_BIN="$fake_bin/mount" \
      GDRIVE_BACKUP_NAS_MOUNT_HELPER="$fake_bin/mount-helper" \
      GDRIVE_BACKUP_NAS_READY_TIMEOUT_SECONDS=0 \
      GDRIVE_BACKUP_CONFIRM=0 \
      GDRIVE_BACKUP_LOCK="$work/lock" \
      MOUNT_SETTLE_SECONDS=0 \
      BACKUP_DISABLE_ANIMATION=1 \
      RCLONE_REMOTE=tdd-remote \
      "$BACKUP_SCRIPT" --run >/dev/null 2>&1 || true
    if [[ -e "$work/helper-ran" ]]; then
      ok=0
      break
    fi
  done

  if (( ok )); then
    pass "embedded NAS URL passwords are rejected across schemes, case, and %3a encoding"
  else
    fail "embedded NAS URL password reached mount helper for: $url"
  fi
}

test_linux_cli_rejects_invalid_remote_name() {
  local work="$TMP_ROOT/linux-cli"
  mkdir -p "$work"
  local status=0
  HOME="$work" RCLONE_REMOTE='bad;rm' \
    bash "$LINUX_CLI" connect /nonexistent/client.json >/dev/null 2>&1 || status=$?
  if [[ "$status" != "0" ]]; then
    pass "Linux CLI connect rejects unsafe RCLONE_REMOTE names"
  else
    fail "Linux CLI connect accepted unsafe RCLONE_REMOTE"
  fi
}

test_postinstall_drops_privileges_and_checks_symlinks() {
  local body
  body="$(<"$POSTINSTALL")"
  if [[ "$body" == *"require_trusted_user_library_dirs"* &&
        "$body" == *"run_as_console_user"* &&
        "$body" != *"/usr/sbin/chown"* ]]; then
    pass "postinstall checks user Library symlinks and avoids root chown on user paths"
  else
    fail "postinstall missing symlink/privilege-drop hardening or still runs root chown"
  fi
}

test_config_parser_never_executes_shell_and_blocks_overrides
test_config_parser_rejects_group_writable_and_symlink
test_nas_subdir_traversal_and_symlink_escape_rejected
test_nas_embedded_password_rejected_across_schemes_and_encoding
test_linux_cli_rejects_invalid_remote_name
test_postinstall_drops_privileges_and_checks_symlinks

if (( failures > 0 )); then
  printf '%s security hardening test(s) failed.\n' "$failures"
  exit 1
fi
printf '%s\n' 'All security hardening tests passed.'
