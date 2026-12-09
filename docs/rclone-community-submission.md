# rclone community submission

This project can be submitted to the rclone ecosystem in two friendly places:

- rclone Wiki: <https://github.com/rclone/rclone/wiki/Third-Party-Integrations-with-rclone>
- rclone Forum: <https://forum.rclone.org/>

## Wiki entry

Suggested location: after `rclone_jobber` on the third-party integrations page.

```markdown
## GDrive Backup Tiger

[GDrive Backup Tiger](https://github.com/AlexanderSmyslowski/gdrive-tiger-backup) ([homepage](https://alexandersmyslowski.github.io/gdrive-tiger-backup/)) is a free, MIT-licensed macOS app and Linux CLI (`drive-backup`) for creating local, versioned, read-only Google Drive backups with `rclone`. It uses `drive.readonly` and `rclone copy` with `--backup-dir` retention, supports exact APFS volume UUID / SMB NAS share verification, stall watchdogs, verified restores, optional `rclone crypt`, a guided assistant for creating your own Google Cloud OAuth client, and an Omarchy 4 bar plugin on Linux. The macOS `.pkg` installer is signed with Apple Developer ID and notarized.
```

## Forum post

Suggested category: `Community` or `Off-topic`, depending on the current rclone Forum structure.

Suggested title:

```text
GDrive Backup Tiger: open-source macOS + Linux read-only Google Drive backup wrapper around rclone
```

Suggested body:

```markdown
Hi rclone community,

I built an open-source wrapper around `rclone` for people who want an independent, versioned local backup of Google Drive on an external disk or SMB NAS without turning it into a destructive sync.

- Homepage: https://alexandersmyslowski.github.io/gdrive-tiger-backup/
- GitHub (MIT): https://github.com/AlexanderSmyslowski/gdrive-tiger-backup
- Omarchy 4 plugin (Linux): https://github.com/AlexanderSmyslowski/omarchy-drive-backup

What it adds on top of `rclone copy` (`drive.readonly`) + `--backup-dir` + optional `rclone crypt`:

- **Read-only by construction:** backs up My Drive, Shared Drives, and "Shared with me", exports Google Docs/Sheets/Slides to `.docx`/`.xlsx`/`.pptx`, and never modifies or deletes anything in Drive.
- **Unattended NAS/disk safeguards:** verifies exact APFS volume UUID / SMB NAS share identity before writing, silently mounts SMB shares, catches up missed scheduled runs, and stops cleanly if a NAS disappears or a transfer stalls.
- **Guided own-OAuth-client setup:** with Google retiring rclone's shared OAuth client, a step-by-step assistant helps non-technical users create their own free Google Cloud OAuth client (~3 minutes, ingesting the JSON via a private temporary config rather than CLI arguments).
- **Native macOS app + Linux CLI:** universal Apple-notarized `.pkg` + Homebrew Cask on macOS (AppKit, zero Electron, Modern & optional Mac OS X 10.4 Tiger look, bundles SHA-256-verified `rclone` + `jq` or prefers Homebrew copies), plus `drive-backup` CLI + systemd timer (`hourly`/`daily`/`manual`) + AUR packaging on Linux.

Not affiliated with rclone — just standing on its shoulders. Feedback and edge-case reports are very welcome!
```
