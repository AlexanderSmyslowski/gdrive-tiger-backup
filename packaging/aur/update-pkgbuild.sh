#!/bin/bash
# Update both AUR metadata files from a published GitHub release.
set -euo pipefail

if [[ $# -ne 1 || ! "$1" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  printf 'Usage: %s vMAJOR.MINOR.PATCH\n' "$0" >&2
  exit 64
fi
command -v makepkg >/dev/null || { printf 'Arch Linux makepkg is required.\n' >&2; exit 69; }

aur_dir="$(cd "$(dirname "$0")" && pwd)"
version="${1#v}"
archive="drive-backup-linux-$version.tar.gz"
release="https://github.com/AlexanderSmyslowski/gdrive-tiger-backup/releases/download/$1"
if ! checksum="$(curl -fsSL --proto '=https' --proto-redir '=https' \
  --retry 5 --retry-delay 2 --retry-all-errors \
  --connect-timeout 15 --max-time 60 "$release/SHA256SUMS.txt" |
  LC_ALL=C awk -v archive="$archive" '
    $2 == archive || $2 == "*" archive { matches++; hash = $1 }
    END {
      if (matches != 1 || length(hash) != 64 || hash ~ /[^[:xdigit:]]/ || hash ~ /^0+$/) exit 1
      print tolower(hash)
    }')"; then
  printf 'Could not read a unique SHA-256 for %s from %s/SHA256SUMS.txt\n' "$archive" "$release" >&2
  exit 1
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/drive-backup-aur-update.XXXXXX")"
trap 'GDRIVE_FORCE_TRASH_FALLBACK=1 "$aur_dir/../../scripts/trash-path.sh" "$work"' EXIT
sed -e "s/^pkgver=.*/pkgver=$version/" -e 's/^pkgrel=.*/pkgrel=1/' \
  -e "s/^sha256sums=.*/sha256sums=('$checksum')/" -e '/^# Placeholder checksum:/d' \
  "$aur_dir/PKGBUILD" >"$work/PKGBUILD"
(cd "$work" && makepkg --printsrcinfo) >"$work/.SRCINFO"
mv "$work/PKGBUILD" "$work/.SRCINFO" "$aur_dir/"
