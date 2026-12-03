#!/bin/bash
# Check upstream rclone and jq releases against packaging/bundled-tools.conf.
# Usage:
#   scripts/update-bundled-tools.sh --check   # report available updates without modifying files
#   scripts/update-bundled-tools.sh --apply   # update packaging/bundled-tools.conf atomically
set -euo pipefail

MODE="${1:---check}"
case "$MODE" in
  --check|--apply) ;;
  *)
    printf 'Usage: %s [--check|--apply]\n' "$0" >&2
    exit 64
    ;;
esac

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$ROOT/packaging/bundled-tools.conf"

if [[ ! -f "$CONF" ]]; then
  printf 'Missing bundled tools config: %s\n' "$CONF" >&2
  exit 1
fi

# shellcheck source=packaging/bundled-tools.conf
source "$CONF"

curl_fetch() {
  curl -fsSL \
    --proto '=https' --proto-redir '=https' \
    --retry 5 --retry-delay 2 --retry-all-errors \
    --connect-timeout 15 --max-time 60 \
    "$@"
}

curl_api() {
  local url="$1"
  if [[ -n "${GH_TOKEN:-}" ]]; then
    curl_fetch \
      -H "Accept: application/vnd.github+json" \
      -H "Authorization: Bearer ${GH_TOKEN}" \
      "$url"
  else
    curl_fetch \
      -H "Accept: application/vnd.github+json" \
      "$url"
  fi
}

latest_tag() {
  local repo="$1"
  curl_api "https://api.github.com/repos/${repo}/releases/latest" | jq -r '.tag_name // empty'
}

extract_sha256() {
  local manifest="$1"
  local filename="$2"
  local sha
  sha="$(printf '%s\n' "$manifest" | awk -v name="$filename" '$2 == name || $2 == ("*" name) { print $1; exit }')"
  if [[ ! "$sha" =~ ^[0-9a-f]{64}$ ]]; then
    printf 'Failed to extract valid SHA-256 for %s\n' "$filename" >&2
    return 1
  fi
  printf '%s' "$sha"
}

latest_rclone="$(latest_tag "rclone/rclone")"
latest_jq="$(latest_tag "jqlang/jq")"

if [[ ! "$latest_rclone" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  printf 'Unexpected rclone release tag: %s\n' "$latest_rclone" >&2
  exit 1
fi
if [[ ! "$latest_jq" =~ ^jq-[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
  printf 'Unexpected jq release tag: %s\n' "$latest_jq" >&2
  exit 1
fi

new_rclone_version="$RCLONE_VERSION"
new_rclone_arm64="$RCLONE_SHA256_ARM64"
new_rclone_amd64="$RCLONE_SHA256_AMD64"
new_jq_version="$JQ_VERSION"
new_jq_arm64="$JQ_SHA256_ARM64"
new_jq_amd64="$JQ_SHA256_AMD64"

changes=()

if [[ "$latest_rclone" != "$RCLONE_VERSION" ]]; then
  rclone_sums="$(curl_fetch "https://downloads.rclone.org/${latest_rclone}/SHA256SUMS")"
  new_rclone_arm64="$(extract_sha256 "$rclone_sums" "rclone-${latest_rclone}-osx-arm64.zip")"
  new_rclone_amd64="$(extract_sha256 "$rclone_sums" "rclone-${latest_rclone}-osx-amd64.zip")"
  new_rclone_version="$latest_rclone"
  changes+=("rclone ${RCLONE_VERSION} -> ${latest_rclone}")
fi

if [[ "$latest_jq" != "$JQ_VERSION" ]]; then
  jq_sums="$(curl_fetch "https://github.com/jqlang/jq/releases/download/${latest_jq}/sha256sum.txt")"
  new_jq_arm64="$(extract_sha256 "$jq_sums" "jq-macos-arm64")"
  new_jq_amd64="$(extract_sha256 "$jq_sums" "jq-macos-amd64")"
  new_jq_version="$latest_jq"
  changes+=("jq ${JQ_VERSION} -> ${latest_jq}")
fi

if (( ${#changes[@]} == 0 )); then
  printf 'Bundled tools are up to date (rclone %s, jq %s).\n' "$RCLONE_VERSION" "$JQ_VERSION"
  if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    printf 'updated=false\n' >>"$GITHUB_OUTPUT"
  fi
  exit 0
fi

summary="$(IFS=', '; printf '%s' "${changes[*]}")"
printf 'Updates available: %s\n' "$summary"

if [[ "$MODE" == "--apply" ]]; then
  tmp_conf="$(mktemp "${CONF}.XXXXXX")"
  trap 'rm -f "$tmp_conf"' EXIT
  cat >"$tmp_conf" <<EOF
# Helper tools shipped inside the installer so non-technical users do not
# need Homebrew. Versions are pinned and every download is checked against the
# SHA-256 published by the upstream project before it is used.
# The engine prefers Homebrew copies when present and falls back to these.
RCLONE_VERSION="${new_rclone_version}"
RCLONE_SHA256_ARM64="${new_rclone_arm64}"
RCLONE_SHA256_AMD64="${new_rclone_amd64}"
JQ_VERSION="${new_jq_version}"
JQ_SHA256_ARM64="${new_jq_arm64}"
JQ_SHA256_AMD64="${new_jq_amd64}"
EOF
  mv -f "$tmp_conf" "$CONF"
  trap - EXIT
  printf 'Updated %s (%s).\n' "$CONF" "$summary"
fi

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    printf 'updated=true\n'
    printf 'summary=%s\n' "$summary"
    printf 'rclone_old=%s\n' "$RCLONE_VERSION"
    printf 'rclone_new=%s\n' "$new_rclone_version"
    printf 'jq_old=%s\n' "$JQ_VERSION"
    printf 'jq_new=%s\n' "$new_jq_version"
  } >>"$GITHUB_OUTPUT"
fi
