#!/bin/bash
set -euo pipefail

if [[ "$(uname -s)" != Linux ]]; then
  printf 'ok - AUR package layout requires Linux # SKIP\n'
  exit 0
fi

root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/drive-backup-aur-test.XXXXXX")"
trap 'GDRIVE_FORCE_TRASH_FALLBACK=1 "$root/scripts/trash-path.sh" "$work"' EXIT
srcdir="$work/src"
pkgdir="$work/pkg"
mkdir -p "$srcdir" "$pkgdir" "$work/home" "$work/test-bin"
archive="$(DRIVE_BACKUP_DIST_DIR="$work" "$root/packaging/linux/build-archive.sh" v0.0.0 HEAD)"
tar -xzf "$archive" -C "$srcdir"
(
  # shellcheck source=packaging/aur/PKGBUILD
  source "$root/packaging/aur/PKGBUILD"
  pkgver=0.0.0
  package
)

diff -u <(cat <<'EOF'
usr/bin/drive-backup
usr/lib/systemd/user/drive-backup.service
usr/lib/systemd/user/drive-backup.timer
usr/share/doc/drive-backup/PRIVACY.md
usr/share/doc/drive-backup/linux.md
usr/share/doc/drive-backup/waybar-module.jsonc
usr/share/drive-backup/agent-skill/drive-backup-google-setup/SKILL.md
usr/share/drive-backup/bin/backup-google-drive.sh
usr/share/drive-backup/lib/platform-linux.sh
usr/share/licenses/drive-backup/LICENSE
EOF
) <(cd "$pkgdir" && find usr ! -type d | LC_ALL=C sort)
unit_dir="$pkgdir/usr/lib/systemd/user"
grep -Fxq 'ExecStart=/usr/bin/drive-backup run' "$unit_dir/drive-backup.service"
grep -Fxq 'Environment=GDRIVE_BACKUP_TRIGGER=schedule' "$unit_dir/drive-backup.service"
grep -Fxq 'OnCalendar=hourly' "$unit_dir/drive-backup.timer"
printf 'ok - package installs the Arch files and systemd user units\n'

cat >"$work/test-bin/omarchy-agent" <<'EOF'
#!/bin/bash
printf '%s\n' "$3"
EOF
chmod +x "$work/test-bin/omarchy-agent"
run_installed() {
  env -i HOME="$work/home" PATH="$work/test-bin:/usr/bin:/bin" "$pkgdir/usr/bin/drive-backup" "$@"
}
guide=agent-skill/drive-backup-google-setup/SKILL.md
status="$(run_installed status --json)"
jq -e '.status == "never"' <<<"$status" >/dev/null
[[ "$(run_installed agent)" == *"$pkgdir/usr/share/drive-backup/$guide"* ]]
printf 'ok - command finds the packaged engine and agent guide\n'

user_share="$work/home/.local/share/drive-backup"
mkdir -p "$user_share/bin" "$user_share/${guide%/*}"
printf '#!/bin/bash\nprintf "user engine\\n"\n' >"$user_share/bin/backup-google-drive.sh"
chmod +x "$user_share/bin/backup-google-drive.sh"
touch "$user_share/$guide"
[[ "$(run_installed status)" == 'user engine' ]]
[[ "$(run_installed agent)" == *"$user_share/$guide"* ]]
printf 'ok - command prefers the user engine and agent guide when present\n'
