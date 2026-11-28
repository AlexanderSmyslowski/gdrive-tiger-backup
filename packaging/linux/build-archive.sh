#!/bin/bash
# Builds the Linux release archive of Drive Backup from a commit:
#   dist/drive-backup-linux-<version>.tar.gz
# with the top folder drive-backup-<version>/ and the same layout as the
# repository, so drive-backup-<version>/packaging/linux/install.sh works as is.
# git archive takes file times from the commit, so the same commit always
# gives the same file list and content.
# Usage: packaging/linux/build-archive.sh vMAJOR.MINOR.PATCH [commit]
# DRIVE_BACKUP_DIST_DIR picks another output folder (tests).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
tag="${1:-}"
commit="${2:-$tag}"
if [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  printf 'Usage: %s vMAJOR.MINOR.PATCH [commit]\n' "$0" >&2
  exit 64
fi
version="${tag#v}"

# Everything the Linux edition needs at run time, and nothing of the Mac app.
paths=(
  LICENSE
  PRIVACY.md
  docs/linux.md
  bin/backup-google-drive.sh
  lib/platform-linux.sh
  packaging/linux/install.sh
  packaging/linux/drive-backup
  packaging/linux/drive-backup.service
  packaging/linux/drive-backup.timer
  packaging/linux/waybar-module.jsonc
  packaging/agent-skill/drive-backup-google-setup/SKILL.md
)

dist="${DRIVE_BACKUP_DIST_DIR:-$ROOT/dist}"
mkdir -p "$dist"
archive="$dist/drive-backup-linux-$version.tar.gz"
git -C "$ROOT" archive --format=tar.gz --prefix="drive-backup-$version/" \
  -o "$archive" "$commit" -- "${paths[@]}"
printf '%s\n' "$archive"
