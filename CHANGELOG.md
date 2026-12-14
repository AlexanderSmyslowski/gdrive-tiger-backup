# Changelog

## v2.12.3 - 2026-12-14

Fix macOS SMB NAS backups for existing folders with umlauts/accents (Unicode NFD) and stop consecutive automatic-failure notifications from stacking.

- Fix (macOS SMB NAS): when copying to an unencrypted macOS `smbfs` share, transform destination path names to Unicode NFD (`--name-transform all,nfd`) so `rclone` matches the on-disk NFD directory names exposed by macOS `smbfs` instead of failing with `mkdir ...: file exists` on existing folders containing umlauts or accents.
- Fix (Mac notifications): when delivering a new automatic failure or missed-run alert for a profile, retire all older failure/missed alerts for that profile from Notification Center instead of stacking duplicate banners across consecutive hourly or daily failures.

## v2.12.2 - 2026-12-12

Security update for the bundled `rclone` helper binary (`v1.76.0` -> `v1.76.1`).

- Security (macOS bundled tools): upgraded bundled `rclone` to `v1.76.1` (built with Go 1.27.5), incorporating upstream fixes for `--name-transform` path-segment validation, local symlink-escape vulnerabilities (`GHSA-m37p-m8f8-xmgf`, `GHSA-g3mf-7mc3-g25h`, `GHSA-5wv3-crj9-jw4r`), config newline injection (`GHSA-3q5q-6wjr-539h`), and Go standard-library HTTP/JSON CVEs.

## v2.12.1 - 2026-12-09

Native macOS `Installer.app` update handoff (eliminating the unsigned-script prompt) and selectable Linux backup schedules.

- UX & Security (Mac updater): after verifying `SHA256SUMS.txt`, payload integrity, and the Apple Developer ID Installer signature (`KV679G5RVM`), the updater now opens the notarized `.pkg` directly in native macOS `Installer.app` via `NSWorkspace` instead of spawning `/bin/sh` + `osascript` — eliminating the scary "script started by bash / Apple could not verify free of malware" warning and enabling native Touch ID / Apple Watch approval.
- Feature (Linux CLI & Omarchy): added `drive-backup schedule manual|hourly|daily` with atomic lock-coordinated timer updates and rollback, and reported the live systemd timer state (`schedule` and `schedule_can_change`) in status JSON so the Omarchy panel reflects the actual active schedule.

## v2.12.0 - 2026-12-08

Apple Developer ID signing, notarization, and updater signature pinning for macOS releases.

- Release & Security (macOS): official `.pkg` releases are now signed with Apple Developer ID Application and Developer ID Installer certificates (`KV679G5RVM`), built with hardened runtime and secure timestamps (including the bundled universal `rclone` and `jq` binaries), notarized by Apple, and stapled for offline Gatekeeper verification.
- Security (Mac updater): pinned `GDTUpdateTrustedTeamID` to `KV679G5RVM` so future in-app updates accept only installer packages signed by the project's Apple Developer ID Installer certificate (verified both before prompting and again under root staging).
- Docs & Homebrew: removed macOS Gatekeeper bypass instructions and `--no-quarantine` from the quick start and Homebrew installation command.

## v2.11.4 - 2026-12-05

Security hardening, macOS/Linux reliability fixes, and cleanup following independent multi-model code reviews.

- Security (Mac updater): `GDTUpdateDownloader` now hands the `SHA256SUMS.txt`-verified digest directly to the privileged root-staging verification step instead of recomputing it from the user-writable cache file, and the root staging check explicitly exits on symlinks or non-regular files.
- Security (Engine & macOS NAS): fixed `validate_live_nas_destination()` so exhausted path checks fail closed instead of returning success, added `validate_nas_destination_tree()` (shared `tree_stays_on_device()`) to block nested mounts before NAS quarantine deletion, and added macOS NAS URL host/share matching (including Bonjour `._smb._tcp.local.` normalization, percent-decoding, and host-only URLs) plus per-run mount identity pinning.
- Fix (Engine & Drive-ID collisions): resolved configured remote `root_folder_id` during collision queries instead of hardcoding `'root'`, checked explicit `grep` exit status in the folder verification catch-up loop so unreadable reports fail closed, fixed `%q` and single-quoted config value round-tripping across Bash 3.2 and 5, and skipped schedule-triggered runs when `GDRIVE_BACKUP_SCHEDULE=manual` is explicitly set.
- Fix (Mac app): avoided `launchctl bootout/bootstrap` on unchanged or actively running scheduled backups when saving setup settings, bounded encrypted restore command termination (SIGTERM grace, SIGKILL escalation, async reap, bounded pipe drain), and deduplicated restore destination naming, profile-ID validation, and safe failure-reason allowlists.
- Fix (Linux CLI, installer & CI): preserved existing config keys and verified `rclone-crypt` alignment on `drive-backup setup` reruns, disabled the systemd timer in `manual` mode, switched `findmnt` parsing in setup to `--json`, accepted FAT/exFAT/NTFS filesystem UUIDs alongside RFC 4122 UUIDs, made `install.sh --uninstall` remove only installed files and empty directories, checked for `uuidgen` during Linux install, and fetched the remote tracking branch before `--force-with-lease` in `check-bundled-tools.yml`.

## v2.11.3 - 2026-12-04

Resilience fixes for Drive-ID collision archiving and release/CI downloads.

- Fix (Engine): when a duplicate Google Drive folder changes while its Drive-ID archive copy is running, the post-copy verification now performs up to two bounded incremental catch-up copy and re-verification passes (re-checking all write boundaries before and after each pass) instead of failing the backup on the first mismatch; verification errors (`!`) and persistent missing files still fail closed without publishing a manifest.
- Fix (Build & CI): hardened `curl` downloads in `scripts/fetch-bundled-tools.sh`, `scripts/update-bundled-tools.sh`, and `packaging/aur/update-pkgbuild.sh` with `--retry 5 --retry-delay 2 --retry-all-errors`, bounded timeouts, and HTTPS-only protocol enforcement so transient HTTP 502 / `CURLE_RECV_ERROR` glitches retry cleanly.

## v2.11.2 - 2026-12-01

Security hardening across the installer, updater, backup engine, and Restore, plus macOS UI bugfixes.

- Security (Mac installer): `postinstall` now verifies user `Library`, `LaunchAgents`, and `Logs` directories against symlinks, drops root privileges to the console user for all user-directory writes, and removes root `chown` calls on user-controlled paths.
- Security (Mac updater): the privileged installer command now copies the downloaded `.pkg` into a root-owned `0700` staging directory and re-verifies its SHA-256 (and Developer ID signature when configured) as root before running `installer(8)`, closing the TOCTOU window during the password prompt.
- Security (Engine): replaced `source "$CONFIG_FILE"` with a strict non-executing parser that rejects symlinks and group/world-writable config files and allowlists only persistent data keys; added NAS destination path containment (blocking dot-dot/symlink/cross-device escapes) and `--one-file-system` for plain NAS targets; rejected embedded NAS URL passwords across all schemes and `%3a` encoding.
- Security (Linux CLI & Mac Restore): fixed a `TMPDIR` quoting hazard in `drive-backup`'s `EXIT` trap, validated `RCLONE_REMOTE` names, hardened `GDTRestoreCopier` / `GDTRestoreCatalog` against dot-segment and symlink traversal, and restricted `openNASInFinder:` to `smb`/`afp`/`nfs` URLs without embedded passwords.
- Fix (Mac app): fixed the Diagnostics Refresh button deadlock, cleared `overviewLaunchPending` when backups are started from the menu bar while the Overview window is closed, replaced `/usr/bin/shasum` subprocesses in Restore with streaming `CC_SHA256` (`O_NOFOLLOW`) so filenames containing backslashes verify reliably, cleaned up updater polling if the installer exits without a result file, and cached localization tables with `dispatch_once`.
- Fix (Engine & Linux): closed the run lock file descriptor in `run_with_timeout`, replaced hardcoded `/usr/bin/jq` calls in collision archiving with `jq`, recorded unavailable mount triggers as `skipped`, validated Shared Drives JSON type before iteration, and parsed `findmnt --json` safely on Linux.
- Automation: added a weekly bundled `rclone`/`jq` update check workflow and automatic Homebrew tap cask syncing on release.

## v2.11.1 - 2026-11-29

Security fix for connecting Google Drive, and the look is switched from the menus.

- Security (Linux): `drive-backup connect` passed the Google client secret and the OAuth token as command-line arguments to rclone, which other local accounts on a shared machine can read in `/proc/*/cmdline` during sign-in. The sign-in now runs against a private temporary rclone config file and the finished remote is written into the rclone config directly; neither secret appears in any command line. Reported by HANCORE-linux in the Omarchy plugin marketplace review.
- Security (Mac): connecting Google Drive passed the client secret and OAuth token as rclone command-line arguments, which other local accounts can read; the sign-in now uses a private temporary rclone config and the remote is written into the rclone config directly.
- Mac app: the appearance switch moved to Settings (⌘,), the View menu and the menu bar menu.

## v2.11.0 - 2026-11-28

A second look for the Mac app, and Drive Backup for Linux and Omarchy.

- Linux: `drive-backup status`, `status --json` and the Waybar module show the live progress of a running backup (area, step such as 3/3, percent and transferred amount), so the Omarchy plugin can show it too.
- Status: a summary left at "running" by a power loss or a killed machine now reads as `interrupted` when no backup holds the run lock, instead of showing a running backup forever (seen after a VM was switched off mid-backup).
- Free space at the destination is the smaller of the backup folder's and the mount point's figure. A CIFS mount of a WD My Cloud reported the whole share as free for the backup folder (937 instead of 468 GB), so a nearly full NAS would have been noticed too late.
- Mac app: choose how the app looks under **Appearance** in the setup window. **Modern** (the new default) looks like current macOS: system font, cards, the accent color, and it follows Light and Dark mode. **Tiger (2005)** recreates Mac OS X 10.4 with Lucida Grande, pinstripes, glossy blue buttons and a striped progress bar, always light, with its own Dock icon. A change applies at once to every open window, without losing unsaved setup input. The app icon was redrawn in the current macOS format. Everything is drawn in code; backups work exactly as before.
- Linux: added Arch / Omarchy packaging for Drive Backup and a script to refresh it from a GitHub release before publishing to the AUR.
- Removed code nothing used: the Mac app's old hand-drawn labels, progress bar and buttons (replaced by native controls long ago), an unused quit path, version checks for macOS 12 that are always true since macOS 13 is required, and the finished planning documents under `docs/superpowers` with the test that checked one of them. No change in behavior.
- Linux: every release now carries `drive-backup-linux-<version>.tar.gz` (listed in `SHA256SUMS.txt`) with just the Linux edition, so any Linux with systemd installs it without git: download, check, unpack, run `packaging/linux/install.sh`. Fixed the source install in `docs/linux.md`, which changed into a folder that does not exist.
- The Linux edition is called **Drive Backup**: command `drive-backup`, folders `~/.config/drive-backup`, `~/.local/share/drive-backup` and `~/.local/state/drive-backup`, systemd units `drive-backup.service` and `drive-backup.timer`. It was never released under the old name, so nothing moves for existing users. The Mac app keeps its name.
- Linux edition (preview, `docs/linux.md`): user-level installer, `drive-backup` command (`setup`, `run`, `check`, `status [--json]`, `waybar`, `log`), systemd service and hourly timer with catch-up, desktop notifications on the first failure and on recovery, and a Waybar module. Engine options `--status`, `--status-json` and `--waybar`. They name a local disk destination `disk` (the history keeps its internal name `apfs`). On Linux, log and lock now live in `~/.local/state/drive-backup`.
- Fix (Linux): under bash 5, a helper subshell started by `run_with_timeout` ran the engine's exit handler, which published a stale result, wrote a second history entry and deleted the running backup's temporary directory. Cleanup and signal handling now run only in the engine process. macOS (bash 3.2) was not affected.
- The outcome and robustness test suites now also run on Linux in CI.
- Linux: `setup` and the new `drive-backup connect` sign in with your own Google client, like the Mac app since v2.10.0. They read the downloaded Desktop-app client file from `~/Downloads`, keep a private copy, and switch an existing remote only after a temporary remote has signed in and only while no backup runs.
- Private Gmail accounts: Google now publishes an app only with a home page and a privacy policy, so the "Publish app" step failed as described. `setup`, `docs/linux.md` and `docs/reference.md` now give both links (the repository and the new `PRIVACY.md`); tried with a private Gmail account on 2026-11-28. The Mac assistant's text follows separately.
- Linux: `drive-backup agent` hands the setup to an AI agent. On Omarchy it starts your default agent with a guide that ships with the backup (`packaging/agent-skill/drive-backup-google-setup/SKILL.md`): it walks you through Google's console one page at a time, finds the downloaded client file, connects, asks for the disk and runs a dry run, without ever seeing the Google password or showing the client file. Google offers no API for creating the sign-in client, so those clicks stay with you.
- Linux: `drive-backup omarchy-menu` adds a Drive Backup submenu (status, back up now, dry run, log) to the Omarchy menu. Omarchy plugins cannot add menu rows themselves, so the command writes them once, on request, into your own `~/.config/omarchy/extensions/omarchy-menu.jsonc`, keeps your entries and never adds them twice.

## v2.10.0 - 2026-11-28

Your own Google connection, because Google is retiring the one built into rclone.

- Connect Google Drive with your own Google client. Google is retiring the client built into rclone during 2026; remotes without their own client will then stop working. **Connect Google** now opens an assistant that opens each Google Cloud console page in order, picks the downloaded client file up from Downloads (no copying of secrets), keeps a private copy and signs in. The setup check marks a remote that still uses rclone's shared client with **!** and offers **Set up own connection**. An existing remote is switched only after a temporary remote has signed in and read Drive, and only while the app holds the backup run lock, so a running backup can never write its old token back.
- Show times in the backup history in the language's own clock format; English showed "Today, 4:20PM" next to "11/25, 22:10".
- Shorter README with screenshots and a plain explanation of why a backup differs from Google Drive's sync; the detailed reference moved to `docs/reference.md`. Added issue templates, `CONTRIBUTING.md`, `SECURITY.md`, a social preview image and a checklist for the first test on a fresh Mac (`docs/fresh-mac-test.md`).

- Confirm an installed update reliably. The first real update (v2.9.0 to v2.9.1) worked, but the restarted app started two seconds before the installer wrote its result, so the confirmation was skipped and the downloaded package stayed in the cache. The app now waits up to two minutes for the result and always removes the download.

## v2.9.1 - 2026-11-27

A small fix, and the first version meant to arrive through the in-app updater.

- Re-register the schedule agent during installation, like the controller agent, so macOS records the new app build at install time. On 2026-11-27 the first hourly schedule start after an update was blocked once by macOS ("Launch Constraint Violation") for the ad-hoc signed app; whether this prevents it is confirmed only with the next update. A scheduled backup that is running during the installation is never interrupted.

## v2.9.0 - 2026-11-27

Updates now come to you: the app checks daily, verifies and installs new versions with the macOS password prompt.

- Install updates from the app. The menu bar app checks GitHub about once a day (can be turned off in the menu), offers each new version once, and **Install Now** downloads the release package, verifies it against the release's `SHA256SUMS.txt`, checks that it contains this app and the engine, and installs it through the standard macOS administrator prompt. It never updates during a running backup. The installer runs in its own session so the app restart it causes cannot interrupt it; the new version confirms the update afterwards. Signed packages can be enforced by setting the project's Developer ID team.

## v2.8.0 - 2026-11-27

See each destination's completed backups at a glance, with the actual drive named.

- Show backups per destination in the overview. Each NAS and external drive gets one row with its last completed backup and, in red, a failed attempt that is newer. External drives are named by the physical device ("Samsung PSSD T7 · SSD · 1 TB · USB · Volume …") and identified by volume UUID, so two drives with the same volume name stay apart. Each row expands to the last eight runs with date, duration and outcome. The engine appends every finished run to `run-history.tsv` (newest 1,000 runs) with the device details of external drives (`platform_destination_device_info`). After the update the history is rebuilt once from the backup log (`backup-google-drive.sh --init-history`, started by the app), so earlier backups appear right away; they show the volume name until the drive is backed up again. A failure to write the history is logged and never changes the backup result.

- Initialized the retention path array explicitly for Bash 5, preventing an unbound-array failure when existing versions are inventoried on Linux.

- Ported retention timestamp parsing and daily catch-up window calculations to GNU date on Linux, preserving the BSD implementation on macOS. Added shared timezone, calendar and DST tests, and versioning/retention engine tests in Ubuntu and Arch Linux CI.

- Hardened Linux NAS detection: match the complete share/export, reject ambiguous discovery, require an exact mount point and reject mount replacement during a run. Added deterministic negative tests and a real engine initialization check.

- Added the Linux platform file (`lib/platform-linux.sh`): GNU `stat`/`find` primitives, NAS verification against `findmnt` (cifs/smb3/nfs), and destination identity by filesystem UUID instead of APFS volume UUID. APFS volume creation/recovery and the APFS encryption mode fail closed on Linux; unattended runs never prompt. The engine selects the platform by `uname`, keeps its run-state under `~/.local/state/` on Linux, and CI now runs `tests/platform-linux-test.sh` plus shellcheck on `ubuntu-latest`. Scheduling (systemd), Waybar status and notifications remain phase 3.

- Split the backup engine into a portable core (`bin/backup-google-drive.sh`) and a macOS platform file (`lib/platform-macos.sh`, installed to `/usr/local/libexec/gdrive-tiger-backup/lib/`). All calls to `diskutil`, `ioreg`, `plutil`, `osascript`, BSD `stat`/`find` and the `/Volumes` layout now go through the platform file, the first step towards a Linux edition. Behavior on macOS is unchanged; the moved functions are byte-identical. The engine stops with a clear error when the platform file is missing, and `tests/platform-contract-test.sh` checks the contract and keeps new macOS calls out of the core.

## v2.7.0 - 2026-11-16

Setup for first-time, non-technical users: no Terminal, no Homebrew, plain language.

- Ship rclone v1.76.0 and jq 1.8.2 inside the installer as universal binaries, pinned and checked against the upstream SHA-256 sums, so Homebrew is no longer required. Homebrew copies stay preferred when installed; diagnostics show which rclone is in use. `flock` is optional: the engine takes the same run lock through macOS's `perl` when it is missing. The installer grows to about 65 MB.
- Connect Google Drive from the setup window: **Connect Google** creates the read-only `gdrive` remote and opens Google's sign-in in the browser, so no `rclone config` in the Terminal is needed. When helper tools are missing, **Copy command** copies the exact install command (including Homebrew when needed) and opens Terminal.
- Show a fresh installation as "Not set up yet" with "Set up backup …" as the highlighted default button, instead of a default external disk the user never chose and a "no longer available" warning.
- Stop showing "X free of X" for shares that report a quota (for example a Time Machine size limit) instead of the disk; such destinations now read "Not reliably measurable".
- Name the destination in plain language without the network host name, show the last run relative to today ("Yesterday, 21:38") like the menu bar, and explain the one-run picker when only one destination exists.
- Setup window: everyday labels ("Back up to", "Saved to", "Folder on Mac", "Test run", "Automatically"), help texts for NAS fields, encryption and Save, NAS fields hidden for external disks, and an automatic setup check when the window opens.
- Diagnostics shows neutral "Checking …" rows while loading instead of red failure marks; restore shows Google's localized names for My Drive, Shared drives and Shared with me and tells the user to select a file to see its versions.
- Use a single typographic ellipsis in all menu and status texts.
- Add an English and German quick start to the README with the Gatekeeper steps next to the download.

## v2.6.0 - 2026-11-15

This is the first public release since v2.4.6. It includes the unpublished v2.5.0 and v2.5.1 milestones (one-run destination selection and the deferred NAS retry) as well as the reliability changes for unattended scheduled backups.

- Mount the NAS without any per-update Keychain grant: scheduled mounts first let NetFS use the password Finder saved, and read the Keychain item directly only as a fallback.
- Stop a running copy within about three minutes when the NAS mount vanishes, instead of letting rclone fail every remaining file for hours while the busy log hides the hang; the run ends with `nas_connection_lost` and is retried later.
- Detect a missing macOS privacy permission for the NAS before any copy: the run stops at once with `macos_privacy_permission_missing` and a notification that points to Full Disk Access, and a listing blocked by an open access dialog is bounded and retried, instead of failing minutes later with an unreadable codec manifest.
- Catch up a missed daily backup automatically. The daily launch agent now fires hourly; the engine runs at most one successful backup per 20:00 window and destination, exits silently once the window is complete, and otherwise probes quietly and backs up as soon as the NAS or disk is reachable again (at most four real attempts per window). Existing single-entry daily agents are rewritten on the next app start.
- Track the last success per destination, so a success on an attached disk no longer satisfies the daily watchdog of a scheduled NAS destination.
- Stop filling the Trash and the destination: retired version states go to `.gdrive-versions/.retention-trash` and are deleted for good after seven days (`GDRIVE_BACKUP_RETENTION_PURGE_DAYS`); scratch files are removed directly from a private per-run temporary folder that is also cleaned up after signals and stale runs.
- Rotate the backup log at 5 MB with one compressed predecessor and log repeated rclone statistics at most every five minutes.
- Tolerate a single failed writability probe on a busy SMB share instead of discarding a completed copy phase; a NAS destination counts as lost only after three consecutive failed checks.
- Bound small file operations on a network share to 60 seconds and terminate a run that logs no progress for 45 minutes (`GDRIVE_BACKUP_STALL_SECONDS`), so a blocked SMB call can no longer hold the backup lock for hours and suppress every later run.
- Delete disposable build and test files under temporary directories directly instead of moving them to the Trash.
- Delete restore staging items directly instead of moving them to the Trash, so an interrupted restore leaves no partial copies behind.
- Add an optional local signing identity (`scripts/local-signing-identity.sh create`) so source updates keep the Keychain grant for the NAS password and the network-volume permission instead of failing scheduled backups until both are granted again.
- Record interrupted runs (logout, restart, stop) in the log, stop before copying when the destination has less than 1 GB free, and no longer log a user confirmation for unattended runs.
- Choose the destination for a single manual backup directly in the main window. Saved NAS and external APFS destinations are listed by readable identity; the automatic profile and schedule remain unchanged.
- Recheck the selected external volume UUID immediately before launch and inside the engine. Disconnected, read-only, ambiguous and Time Machine backup volumes cannot be selected. Repeated runs reuse the saved volume without creating or formatting volumes.
- Show manual progress and the actual destination in the main window. Store manual results separately so an external backup cannot clear a scheduled NAS failure, and prefer newer automatic results over older manual results.
- Add an existing external APFS volume through a compact manual-destination dialog, with explicit selection and no profile activation. The installed app and engine must both support the one-run destination protocol.
- Defer automatic NAS retries while another backup holds the shared backup lock. A contended process launch no longer consumes the single retry; the original failed schedule remains eligible until a real retry starts or a newer run supersedes it.
- Recover retry markers left by earlier app versions when the durable status still proves that no retry ran. Keep duplicate-start protection while waiting for the running backup to finish.

Validation scope: fresh-account installation and dry-run tests on macOS 13 and the current macOS release have not yet been completed. Automated checks cover the test suite, package contents, deployment metadata and both binary architectures; they do not replace those runtime tests.

## v2.5.1 - 2026-09-05

Unpublished intermediate milestone. It combines the destination picker developed in the unpublished v2.5.0 intermediate milestone with the NAS retry fix below; both first ship publicly in v2.6.0.

- Choose the destination for a single manual backup directly in the main window. Saved NAS and external APFS destinations are listed by readable identity; the automatic profile and schedule remain unchanged.
- Recheck the selected external volume UUID immediately before launch and inside the engine. Disconnected, read-only, ambiguous and Time Machine backup volumes cannot be selected. Repeated runs reuse the saved volume without creating or formatting volumes.
- Show manual progress and the actual destination in the main window. Store manual results separately so an external backup cannot clear a scheduled NAS failure, and prefer newer automatic results over older manual results.
- Add an existing external APFS volume through a compact manual-destination dialog, with explicit selection and no profile activation. The installed app and engine must both support the one-run destination protocol.
- Defer automatic NAS retries while another backup holds the shared backup lock. A contended process launch no longer consumes the single retry; the original failed schedule remains eligible until a real retry starts or a newer run supersedes it.
- Recover retry markers left by earlier app versions when the durable status still proves that no retry ran. Keep duplicate-start protection while waiting for the running backup to finish.

Validation scope: fresh-account installation and dry-run tests on macOS 13 and the current macOS release have not yet been completed. Automated checks cover the test suite, package contents, deployment metadata and both binary architectures; they do not replace those runtime tests.

## v2.5.0 - 2026-09-05

Unpublished intermediate source milestone, included in the public v2.6.0 release.

- Choose the destination for a single manual backup directly in the main window. Saved NAS and external APFS destinations are listed by readable identity; the automatic profile and schedule remain unchanged.
- Recheck the selected external volume UUID immediately before launch and inside the engine. Disconnected, read-only, ambiguous and Time Machine backup volumes cannot be selected. Repeated runs reuse the saved volume without creating or formatting volumes.
- Show manual progress and the actual destination in the main window. Store manual results separately so an external backup cannot clear a scheduled NAS failure, and prefer newer automatic results over older manual results.
- Add an existing external APFS volume through a compact manual-destination dialog, with explicit selection and no profile activation. The installed app and engine must both support the one-run destination protocol.

## v2.4.6 - 2026-09-05

- Make the process-supplied `setup` trigger the only authority that can create or bind an APFS volume. `GDRIVE_BACKUP_APPROVE_VOLUME_CREATION=1` is a narrow process-only authorization for one setup invocation; config files cannot persist it or forge setup authority, and `BACKUP_ASSUME_YES` never authorizes `diskutil apfs addVolume`.
- Reject overview/manual, scheduled, retry, mount-triggered, menu-bar-only, and unknown creation attempts before confirmation UI, privileged helpers, disk mutation, or copy. Pausing automatic backups does not block a visible setup action.
- Require every successful APFS run to be UUID-bound. Legacy path-only targets fail closed outside setup; setup validates the exact name, UUID, container, mount, device, media safety and required encryption before and after human confirmation, then atomically persists the complete resolved identity and nested destination.
- Rediscover the sole eligible source container and exact-name UUID inventory immediately before creation and, after administrator authorization, once more inside the privileged operation immediately before `addVolume`. Recover one valid exact-name volume that appeared earlier, while multiple eligible containers, duplicate requested-container records, multiple or malformed exact-name UUID records, and numeric-family names such as `GoogleDrive-Backup 1` fail closed without mutation or copy; matching names in unrelated containers do not affect the requested container.
- Reject nested APFS destinations with any existing symbolic-link component before creating directories, copying data, or persisting the resolved destination, including links that remain on the same volume.
- Keep the setup window's backup action on its distinct foreground trigger while overview and menu-bar starts remain manual. The routine never deletes, erases, repartitions, renames, or unmounts volumes.

## v2.4.5 - 2026-09-04

- Identify an external backup destination in the confirmation dialog by its physical disk name, decimal capacity, connection type, and logical volume name instead of showing an ambiguous macOS mount-path suffix.
- Count APFS physical stores without an out-of-range key-path probe, so that the same single-disk identity works on macOS 15 and newer releases.
- Keep UUIDs, serial numbers, BSD device identifiers, and mount paths out of that user-facing identity while preserving exact UUID/device revalidation before and after confirmation.
- Show transferred bytes and speed—or increasing aggregate checked/listed counters—while rclone works on an area with no trustworthy byte total, instead of calling that active work “Preparing”.
- Label destination free space explicitly as capacity rather than implying that it is backup progress.
- Publish transient progress and run-state updates through private, unpredictable sibling files before each atomic replacement.
- Add one quiet recovery confirmation after a resolved automatic backup issue while keeping routine successful automatic backups opt-in and silent.

## v2.4.4 - 2026-08-01

- Automatic retries now replace the stale waiting alert with a truthful running state.
- The overview and menu bar show private, per-phase progress without opening a foreground window.
- Progress is explicitly current-phase progress; scheduled and retry runs remain passive in full-screen Spaces.
- Restore accountless/guest SMB remounting without Keychain lookup or UI while leaving authenticated SMB behavior unchanged.
- Limit delayed success cleanup to issue origins older than or equal to that success, so it can never erase a newer persistent same-profile failure alert.
- Keep unknown-total progress indeterminate, remove stale or invented percentages, and show completion only after durable terminal status publication.

## v2.4.3 - 2026-07-30

- Mount a configured SMB backup target through a bounded native NetFS helper before scheduled work starts, using the Finder-saved password only in memory and explicitly prohibiting Finder, AppleScript, Keychain, or mount authentication UI during automatic runs.
- Preserve the authenticated SMB account when setup learns a mounted share, discard any password from legacy mount metadata, and provide an explicit one-time Keychain authorization mode for unattended access.
- Replace the preliminary “retry in 30 minutes” alert after a failed automatic retry has been accepted by macOS, while retaining the final alert until a newer automatic success or a human dismissal and healing an interrupted cleanup after controller restart.
- Make NAS mount tests inject every UI-capable executable and verify the native helper path, preventing test hostnames from reaching Finder.

## v2.4.2 - 2026-07-29

- Remove the protected time-sensitive notification entitlement from ad-hoc, unsigned-package, and Developer ID build paths until a provisioning profile can authorize it; this fixes the macOS `OS_REASON_EXEC` launch rejection introduced in v2.4.1.
- Keep automatic-backup failures audible and compatible with macOS's persistent alert style, and elevate them to time-sensitive only when the running app can prove that its signature actually carries the authorized entitlement.
- Add a real isolated menu-bar launch smoke test and a mutated-package regression test, so both macOS execution and release verification reject the exact launch-blocking v2.4.1 failure shape.

## v2.4.1 - 2026-07-29

- Mark automatic-backup failure alerts as time-sensitive and preserve the required signing entitlement across source installs, local builds, and release packages, so Focus may present the warning without the app taking focus or opening a window.
- Treat the fail-closed `destination_unreadable` NAS codec preflight as eligible for the same single delayed automatic retry as transient mount-readiness failures, while continuing to exclude permissions, damaged manifests, name collisions, unsupported tooling, and unclassified exit codes.
- Tell the user when this transient NAS read failure will be retried and verify the notification entitlement in both isolated app builds and packaged release artifacts.

## v2.4.0 - 2026-07-29

- Offer a previously unknown directly attached physical disk once per attachment through a passive macOS notification, without opening a window, taking focus, writing, formatting, changing settings, or starting a backup; setup begins only after an explicit, revalidated action and preserves the active NAS target and schedule until Save.
- Group multi-volume media by physical disk, suppress the unknown-media notice when any named profile already retains one of its volume UUIDs, rebuild attachment state after a controller restart, keep one banner usable when a sibling volume leaves, remember a human dismissal across controller restarts in the same boot session, and clear that state after the disk fully disconnects.
- Request notification permission only after an explicit setup save, retry one transient unknown-media delivery failure, and bind asynchronous delivery state to both disk and volume identity so reused macOS disk numbers cannot suppress another attachment.
- Wait for an automatically mounted NAS to become both verified and writable instead of failing in the short post-mount readiness interval.
- Retry one transient scheduled NAS mount/readiness failure after 30 minutes, revalidate it immediately before launch, retain it across sleep for up to 24 hours, restart the controller after a crash, and issue a distinct alert if that retry also fails.
- Keep delivered automatic-failure alerts associated with their profile and remove them only after manual dismissal by the user or a newer successful automatic backup; document macOS's required **Persistent** notification style.
- Preserve the new retry trigger and safe NAS readiness reasons in the status UI and privacy-filtered diagnostics.
- Reuse one in-process setup window from the persistent controller, present it before network discovery, and drain command output without deadlocking or spawning extra Dock instances.
- Retry transient NAS codec-manifest read errors and report a persistently unreadable destination separately from a genuinely invalid manifest.
- Keep passive mount confirmations visible and clickable without activating the app or entering another application's fullscreen Space.
- Bind external APFS targets to their stable volume UUID, resolve the current macOS mount path before every run, and reject same-name or swapped volumes before Drive access.
- Refuse APFS path traversal, symbolic-link escapes, nested foreign file systems, post-confirmation swaps, and retention operations whose UUID or device identity changes.
- Identify an automatically created APFS volume by the one new UUID in its container instead of assuming an unsuffixed `/Volumes` name, and atomically replace stale or empty saved identity fields.
- Keep legacy path-only profiles available for manual and scheduled runs but prevent them from starting a mount backup until a human explicitly identifies the volume; opening or saving unrelated setup settings never binds whichever same-name volume currently owns that path.
- Let source-based upgrades verify and atomically persist a caller-supplied APFS path, name, and UUID in both the legacy config and active profile instead of inferring identity from a volume name.
- Open the visible overview when Finder reopens the already-running menu bar controller.
- Let saved launchd schedules run unattended after the backup engine verifies the exact configured destination.
- Link every required application source file from the source installer so local upgrades build successfully.
- Add opt-out macOS notifications for failed automatic backups and daily 20:00 runs still missing at 21:00, deduplicated per profile and run.
- Keep the menu bar warning active until a newer successful backup clears the reported problem.
- Read each durable run summary once per refresh so the overview and notification watchdog evaluate the same state.
- Preserve a per-profile last-success timestamp so later manual failures cannot make an already successful daily run appear missing.
- Run scheduled, mount-triggered, and menu-bar-only backups without opening a progress window.
- Keep progress and passive confirmation windows out of unrelated fullscreen Spaces, avoid forced front ordering, and never reshow hidden progress at completion.
- Allow foreground confirmation only when a manual backup was requested from an already visible app window.
- Apply a reversible, manifest-backed NAS name codec for exact `.bin` directories and reserved codec-like names that some network file systems reject.
- Present codec-backed files and folders under their original logical names in restore browsing, and reject malformed or mismatched physical layers instead of guessing.
- Detect exact-name Google Drive collisions that rclone would otherwise ignore, including duplicates at a Drive root, preserve every verified provider ID in a separate internal archive, and fail the run if that archive is incomplete.
- Render app icons into fixed-size bitmap targets so Retina build hosts produce valid `AppIcon.icns` and asset catalogs, covered by an isolated signed Universal 2 build test.
- Document that each run checks the source while transferring only new or changed files, and that Google Docs, Sheets, and Slides are Office exports rather than copies of Drive's native revision history.

## v2.3.2 - 2026-07-12

- Let the persistent overview controller yield its Dock presence after a successful manual start so the foreground progress window is the app’s only Dock icon.
- Keep the overview’s Dock icon when process launch fails, preserving a reliable retry path.

## v2.3.1 - 2026-07-12

- Keep **Check backup** visibly busy while its no-copy process runs and prevent duplicate starts.
- Show a localized success, unavailable-destination, or generic failure result when the check finishes instead of leaving the setup window at “started.”
- Restore setup actions after every terminal check result while keeping concurrent system checks and real backup starts mutually exclusive.

## v2.3.0 - 2026-07-12

- Require a configured NAS destination to be an actual SMB, AFP, or NFS mount before setup reports it ready or the backup engine writes anything.
- Revalidate the network mount before each copy phase so a disconnected share cannot fall back to a plain folder on the internal disk.
- Add a localized menu-bar action to pause or resume schedule and mount-triggered backups without changing the saved schedule or blocking manual backups.
- Keep paused automatic attempts silent, preserve the last real backup result, and reject damaged pause settings instead of silently enabling automation.

## v2.2.2 - 2026-07-12

- Show preparation and disable repeated clicks before macOS can block process launch on a first network-volume permission prompt.
- Bring the existing Tiger progress window and its Dock presence forward exactly once for manual backups while scheduled and mount-triggered runs stay passive.
- Add a localized, keyboard- and VoiceOver-accessible **Cancel backup…** action to the progress window.
- Cancel only after the sentinel and versioned run state agree on one live process-group leader, then send `TERM` to that isolated backup group so `rclone` children stop and the durable result becomes `cancelled`.

## v2.2.1 - 2026-07-12

- Identify menu bar and overview destinations by device type, NAS host, and backup folder instead of relying on an ambiguous mounted-volume path.
- Keep meaningful profile names while removing the generic `Default` prefix from the compact destination summary.
- Parse NAS URLs into credential-free display components so legacy SMB user names and passwords can never enter the status UI.

## v2.2.0 - 2026-07-12

- Add an optional `rclone crypt` mode that encrypts contents plus file and directory names while keeping all passwords inside rclone.
- Require one safe named crypt remote bound to the exact physical app destination, with password, salt, standard name encryption, directory encryption, content encryption, and mapping output disabled.
- Revalidate the crypt policy and physical ciphertext tree before each copy, rejecting source-remote reuse, symbolic links, nested file systems, path redirection, and weakened settings.
- Send live backups and `--backup-dir` version deltas through the same crypt remote without creating cleartext backup-area directories.
- Thin encrypted history with the existing hourly/daily/weekly cadence, merging sparse deltas first and then moving only the deterministically mapped ciphertext directory to recoverable Trash or quarantine.
- Browse current and sparse historical encrypted copies through logical names and publish a restore only after `rclone cryptcheck` plus a local SHA-256 succeeds.
- Replace the APFS-only checkbox with one native encryption-mode popup and a conditional crypt-remote field, localized and accessible in all seven languages.
- Verify crypt readiness in the setup health check without returning remote names, command output, or key material in diagnostics.
- Make every compiled test recipe fail fast so compiler or test failures can no longer be reported as a successful suite.

## v2.1.0 - 2026-07-12

- Add a manual **Check for Updates…** action to the application menu and menu bar in all seven supported languages.
- Compare stable numeric versions from the exact official GitHub API endpoint without cookies, credentials, cached responses, or authentication tokens.
- Reject foreign redirects, malformed and prerelease versions, oversized bodies, non-200 responses, and untrusted release URLs.
- Open only the hard-coded official GitHub releases page after a second explicit user action.
- Never check on launch, download a package, start macOS Installer, or install an update automatically.

## v2.0.0 - 2026-07-12

- Add native create, rename, switch, and delete controls for named backup profiles in setup.
- Copy the existing configuration into a private default profile without modifying the legacy source file.
- Keep each profile’s destination, schedule, encryption policy, remote, and last-run summary separate while identifying the active profile in the overview and menu bar.
- Block profile switches when setup has unsaved edits unless the user explicitly discards them, and roll back activation if launchd cannot apply the new schedule.
- Resolve profiles through path-safe generated IDs, reject traversal and symbolic links for the config directory, config files, and active-pointer file, and keep files owner-only.
- Let the backup engine source exactly the active trusted profile while preserving explicit config overrides and the legacy fallback.

## v1.9.0 - 2026-07-12

- Add one native diagnostics window to the application menu and menu bar for tools, Google Drive, destination, schedule, services, backup engine, and the last run.
- Run diagnostics asynchronously with explicit ready, failed, blocked, unknown, and refreshing states in all seven supported languages.
- Generate a stable allowlist-only support report without paths, URLs, credentials, remote names, file names, provider output, or log contents.
- Copy or save the report only after an explicit user action; never send it automatically and save it with owner-only permissions.
- Keep the diagnostics window at the normal macOS window level so other applications can cover it, and leave the menu bar controller running when it closes.

## v1.8.0 - 2026-07-12

- Add a native restore browser reachable from both the overview and menu bar.
- Merge the live backup with sparse retained version trees so deleted or replaced files remain discoverable without presenting them as full snapshots.
- List the current copy and every actually available older copy newest-first, with localized dates and sizes.
- Restore only to a user-selected folder outside the backup tree, preserve existing files with a new name, and never overwrite silently.
- Verify the source before and after copying and compare the restored file with SHA-256 before publishing it under its final name.
- Reject traversal, symbolic links, sources outside the configured backup, retired quarantine data, and destinations inside the independent backup.
- Provide native keyboard and VoiceOver navigation, explicit loading and empty states, and a Finder reveal action after verified recovery.

## v1.7.0 - 2026-07-11

- Add an in-app system check for required tools, the configured Google Drive remote, and the exact local or NAS destination.
- Keep setup checks asynchronous, accessible, localized, and free of command output or credentials.
- Detect a NAS share that disappears during copying, stop later copy phases, and show a specific reconnect-and-retry explanation.
- Expand and reflow the setup window so the system check, destination controls, schedule, and actions never overlap.
- Preserve the manual-start contract: a launched backup closes setup exactly once, while a process launch failure stays explicitly retryable.

## v1.6.1 - 2026-07-11

- Show the real progress window as soon as a manual run owns the backup lock, before slow remote and destination checks.
- Close the setup window after a successful launch, block duplicate clicks there, and keep it open when the process cannot be launched.
- Treat transiently missing or partial run-state reads as pending while the verified owner process is alive, preventing premature failure screens.
- Serialize NAS writes and disable multi-threaded destination streams for compatibility with SMB servers that reject concurrent file and directory creation.
- Classify destination permission failures without persisting private paths and show a specific localized permissions explanation.
- Open setup only on a first package installation; upgrades keep the single refreshed menu bar controller instead of launching a duplicate overview process.

## v1.6.0 - 2026-07-11

> Historical note: this internal milestone was never tagged or released. The
> app metadata moved directly from v1.5.0/build 10 to v1.6.1/build 12, which
> incorporated these changes.

- Add a persistent overview and menu bar controller showing the last verified run, next configured schedule, exact destination, and destination capacity.
- Replace the broad launchd `StartOnMount` job with exact-volume mount handling in the menu bar controller, including duplicate-event debouncing.
- Stop `Backup now` and `Check backup` from silently saving edited setup values; unsaved changes now block the action with a localized explanation.
- Show the full resolved external-disk or NAS destination in setup and preserve it for VoiceOver and pointer users even when visually truncated.
- Persist a private, atomic last-run summary with explicit running, success, failure, and cancellation state for the overview.
- Use native close, minimize, buttons, text, progress, keyboard focus, VoiceOver announcements, and Reduce Motion behavior while retaining the Tiger visual signature.

- Preserve overwritten destination files in timestamped `.gdrive-versions` trees by default, with an explicit opt-out.
- Thin successful version runs with a Time Machine-like hourly, daily, and weekly cadence; coalesce sparse per-file deltas before moving retired runs to recoverable Trash or retriable quarantine.
- Let ordinary progress windows fall behind other applications while keeping confirmation prompts visible.
- Add a fail-closed mode for already unlocked encrypted APFS destinations without storing volume passphrases.
- Make the NAS mount-trigger opt-in effective and return a failure status when manual or scheduled backups have no available target.
- Add hermetic backup-control, rclone command, NAS parsing, config roundtrip, release metadata, and package payload tests.
- Split configuration and localization responsibilities out of the AppKit entry point.
- Harden config roundtrips for Unicode and shell quoting, preserve unreadable files, and enforce owner-only permissions.
- Surface schedule serialization and launchctl failures instead of reporting a false successful save.
- Add macOS GitHub Actions for tests, app linking, package construction, payload verification, and unsigned artifact upload.
- Add optional Developer ID application/installer signing and Apple notarization support without storing credentials in the repository.
- Build and verify Universal 2 app binaries with an explicit macOS 13 deployment target.
- Clarify that the Tiger name describes the visual style and that the app requires macOS 13 or later.

## v1.5.0 - 2026-05-24

- Add a reproducible macOS `.pkg` build for GitHub releases.
- Install the app into `/Applications`, the backup script into `/usr/local/bin`, and the mount LaunchAgent for the currently logged-in user.
- Open the setup UI after package installation so users can choose language, external disk, NAS, and schedule settings.
- Add release-download instructions and maintainer packaging docs.

## v1.4.0 - 2026-05-24

- Make the setup app a normal macOS app with its own menu bar.
- Add About and Settings menu items.
- Add in-app language switching.
- Complete setup UI translations for Deutsch, English, Français, Español, 日本語, 粵語, and 한국어.

## v1.3.1 - 2026-05-24

- Add explicit modern bundle icon metadata so Finder and LaunchServices reliably show the app icon in `/Applications`.

## v1.3.0 - 2026-05-24

- Install the helper app into the global `/Applications` folder by default.
- Keep external-disk mount backups active even when NAS backups are configured.
- Treat the setup UI target as the app/scheduled backup target, so external disks and NAS can be used in parallel.

## v1.2.2 - 2026-05-24

- Rename the setup UI `Dry Run` action to `Backup prüfen` / `Check backup`.
- Clarify that the check is optional and does not copy files.

## v1.2.1 - 2026-05-24

- Detect SMB, AFP, and NFS mounts directly from macOS `mount` output so already mounted NAS shares appear reliably in the setup UI.
- Auto-select a matching mounted NAS share after Finder mounts it.
- Avoid guessing a bogus mount path from server-only URLs such as `smb://nas.local`.

## v1.2.0 - 2026-05-24

- Add a Tiger-style setup window for external disk and NAS backup targets.
- Let users select already mounted NAS shares from `/Volumes`.
- Add best-effort Bonjour discovery for SMB and AFP services.
- Add setup UI actions for saving config, opening NAS URLs in Finder, dry-runs, and starting a backup now.
- Add optional NAS schedules: manual, login, hourly, or daily at 20:00.
- Prevent NAS configs from running on every unrelated `StartOnMount` event by default.

## v1.1.1 - 2026-05-24

- Make the backup script robust when launchd starts it without an explicit `HOME` environment variable.

## v1.1.0 - 2026-05-24

- Add NAS destination support with `GDRIVE_BACKUP_TARGET=nas`.
- Support mounted SMB, AFP, or NFS shares under `/Volumes`.
- Add optional `GDRIVE_BACKUP_NAS_URL` so macOS can mount a share through Finder/Keychain.
- Keep NAS credentials out of the project config.
- Fix language detection on the system Bash version shipped with macOS.

## v1.0.0 - 2026-05-24

- Initial open-source release.
- Back up My Drive, Shared Drives, and Shared with me through read-only `rclone copy`.
- Export Google Docs, Sheets, and Slides as Office files.
- Add launchd `StartOnMount`, lockfile protection, logs, dry-run mode, and Tiger-style progress helper.
