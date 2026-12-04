# Launch Posts & Rollout Playbook

Ready-to-use drafts for promoting **GDrive Backup Tiger** (`AlexanderSmyslowski/gdrive-tiger-backup`) and **Drive Backup for Omarchy** (`AlexanderSmyslowski/omarchy-drive-backup`).

Tone rule across every channel: **honest, concrete, zero marketing fluff.** State what it does, what it builds on (`rclone`), and what its current limits are (e.g., unsigned macOS `.pkg` until Apple Developer ID notarization is live).

---

## Pre-flight Checklist (5 minutes before posting)

- [ ] Upload `social-preview.png` in `omarchy-drive-backup` → **Settings › General › Social preview** (`gdrive-tiger-backup` already has `docs/images/social-preview.png`).
- [ ] Decide whether to wait for Apple Developer ID notarization (Step 2 of `docs/public-launch-plan.md`) before **Wave 2** (`r/macapps` and **Show HN**). Wave 1 (Omarchy / Linux / rclone) does **not** need to wait for Apple notarization!
- [ ] Record a 15–20 second screen clip (optional, high leverage for `r/macapps` and X): switch Modern ↔ Tiger 10.4 look, expand a destination history, click *Start backup*.
- [ ] Plan 2–3 hours after posting Wave 2 to answer every comment promptly and candidly.

---

## Wave 1 — Early Feedback & Linux / Omarchy (can go live right away)

### 1A. Omarchy Community (Discord / GitHub Discussions / X)

**Attach:** `preview.png` or `social-preview.png` from `omarchy-drive-backup`

```markdown
I built a small Omarchy 4 bar widget + panel for automated, read-only Google Drive backups to a local disk or NAS: **Drive Backup for Omarchy**.

Repo: https://github.com/AlexanderSmyslowski/omarchy-drive-backup
Engine (Linux + macOS): https://github.com/AlexanderSmyslowski/gdrive-tiger-backup

Why: Google Drive sync isn't a backup (accidental deletes or ransomware propagate straight back). This wraps `rclone` + a systemd user timer with version retention, verified restores, and live status in the Omarchy bar.

Highlights:
- Bar icon + hours since last backup (and urgent highlight when stale or failed)
- Live progress in the panel while a backup runs
- One-click **Back up now**, **Dry run**, **Show log**, **Connect Google**
- **Set up with my agent**: walks you through creating your own Google Cloud OAuth client (needed now that Google is retiring rclone's shared client) and configuring the target disk
- Full keyboard navigation (`j`/`k`, Enter, `r`, Esc) and optional Omarchy menu entry (`drive-backup omarchy-menu`)
- Four small files (`manifest.json`, `Panel.qml`, `Service.qml`, `Model.js`), MIT licensed, never touches your rclone secrets directly

Install:
```bash
omarchy plugin add https://github.com/AlexanderSmyslowski/omarchy-drive-backup.git --enable
```

Would love feedback from anyone on Omarchy 4 testing it with an external disk or NAS!
```

---

### 1B. Reddit: `r/DataHoarder` & `r/selfhosted`

**Title:**
```text
I built a free, open-source app for versioned, read-only Google Drive backups to a local disk or NAS (macOS + Linux)
```

**Body:**
```markdown
**Google Drive syncs your files. This backs them up.**

After realizing how many people rely on Google Drive for desktop as their only copy (where an accidental deletion or ransomware mirrors right back to Drive), I built an open-source tool on top of `rclone` to keep a genuine, independent, versioned copy on a local USB drive or SMB NAS.

Repo: https://github.com/AlexanderSmyslowski/gdrive-tiger-backup
Linux / Omarchy bar plugin: https://github.com/AlexanderSmyslowski/omarchy-drive-backup

### What it does differently from a bare `rclone` cron job
- **Strictly read-only against Google Drive:** uses `drive.readonly` + `rclone copy` with `--backup-dir`, so it never modifies or deletes anything in Drive.
- **Version retention & verified restore:** keeps earlier versions of changed/deleted files, exports Google Docs/Sheets/Slides to Office formats (`.docx`/`.xlsx`/`.pptx`), and verifies restored files.
- **Safeguards for unattended NAS & external-drive runs:** checks exact APFS volume / NAS identity so it never writes to the wrong mount, mounts SMB shares cleanly, catches up missed scheduled runs, and stops cleanly if a NAS disappears or a copy stalls.
- **Guided own-OAuth-client setup:** since Google is retiring rclone's shared OAuth client, the app walks you once through creating your own free Google Cloud client (~3 min, opens each page and picks up the downloaded JSON automatically; on Linux there is also an agent-assisted CLI flow).
- **Optional `rclone crypt` encryption.**
- **Native macOS UI (AppKit, zero Electron)** with both a modern look and a toggleable **Mac OS X 10.4 Tiger Aqua** mode — plus a standalone **Linux CLI + systemd timer + Waybar/Omarchy plugin**.

MIT licensed, zero telemetry, no account or subscription. Happy to hear edge cases you've hit backing up Google Drive to a NAS!
```

---

### 1C. Reddit: `r/rclone` (and rclone Forum)

**Title:**
```text
GDrive Backup Tiger: open-source macOS + Linux read-only Google Drive backup wrapper around rclone (NAS/disk, versioning, OAuth assistant)
```

**Body:**
```markdown
Hi rclone community,

I built an open-source wrapper around `rclone` for people who want a set-and-forget, versioned local copy of Google Drive on an external disk or SMB NAS without hand-rolling launchd/systemd scripts.

Repo: https://github.com/AlexanderSmyslowski/gdrive-tiger-backup

Under the hood it's pure `rclone copy` (`drive.readonly`) + `--backup-dir` retention + optional `rclone crypt`. What it adds on top:
- Exact destination verification (APFS volume UUID / SMB NAS share) + stall/disconnect watchdog
- Native macOS menu bar & status app (AppKit, bundles pinned `rclone` + `jq` with SHA-256 verification, or prefers Homebrew copies if installed)
- Linux edition (`drive-backup` CLI + systemd user timer + Waybar / Omarchy 4 plugin)
- A built-in assistant that helps non-technical users create their own Google Cloud OAuth client in ~3 minutes (passing secrets via a private temp config, never CLI flags)

Not affiliated with rclone — just standing on its shoulders. Feedback and edge-case reports welcome!
```

---

## Wave 2 — Main Launch (ideally right after Apple Developer ID notarization is live)

> **Note:** If you launch before notarization is live, keep the one-line note about unsigned builds (`--no-quarantine` in Homebrew / *Privacy & Security → Open Anyway*) so nobody is surprised. Once notarized, remove that caveat from every draft below!

### 2A. Reddit: `r/macapps`

**Post type:** Image / Video post (attach `docs/images/social-preview.png` or a 15-second Modern ↔ Tiger look video!)

**Title:**
```text
[Free / Open Source] GDrive Backup Tiger – Native Mac app for versioned Google Drive backups to an external disk or NAS (with an optional Mac OS X 10.4 Tiger look)
```

**First comment (post immediately after submitting):**
```markdown
Hey r/macapps!

I built **GDrive Backup Tiger** because Google Drive for desktop is sync, not backup — delete a folder by mistake (or get hit by ransomware) and the change syncs straight to the cloud.

GitHub (MIT, free): https://github.com/AlexanderSmyslowski/gdrive-tiger-backup
Homebrew: `brew install --cask --no-quarantine alexandersmyslowski/tap/gdrive-backup-tiger` *(drop `--no-quarantine` once notarized)*

**What it does:**
- Native AppKit app (macOS 13+, universal binary, no Electron, no subscriptions, no telemetry)
- Backs up My Drive, Shared Drives, and Shared with me to an external APFS disk or SMB NAS
- Read-only Google Drive access — it can never delete or alter anything in your Drive
- Keeps earlier versions of changed/deleted files and lets you restore them from the app with an integrity check
- Exports Google Docs, Sheets, and Slides to `.docx`/`.xlsx`/`.pptx` so your backup is usable without the app
- Walks you through creating your own free Google Cloud OAuth client in ~3 minutes (no Terminal required; `rclone` and `jq` are bundled)
- Available in 7 languages (EN, DE, FR, ES, JA, YUE, KO)
- And yes — if you miss 2005, you can flip the entire UI to a **Mac OS X 10.4 Tiger** theme (pinstripes, glossy blue Aqua buttons, green status orb) in Settings or the View menu.

*(Honest heads-up: Apple Developer ID enrollment is currently in verification, so the current `.pkg` is unsigned — README and Homebrew caveats show the quick Gatekeeper step until notarized builds ship.)*

Happy to answer any questions or take feature requests!
```

---

### 2B. Hacker News: Show HN

**Best window:** Tuesday–Thursday, **14:00–16:00 CET** (08:00–10:00 US Eastern).

**URL:** `https://github.com/AlexanderSmyslowski/gdrive-tiger-backup`

**Title:**
```text
Show HN: GDrive Backup Tiger – Versioned Google Drive backups to a disk or NAS
```

**Author comment (post within 1 minute of submission):**
```text
Hi HN,

I built GDrive Backup Tiger because I wanted a reliable, local, versioned backup of Google Drive on my own disk/NAS — and realized most people mistake Google Drive's desktop sync client for a backup.

A few design choices I'd love feedback on:

1. Read-only by construction: It requests `drive.readonly` and runs `rclone copy` with `--backup-dir` for version retention, exporting Google Docs/Sheets/Slides to Office formats. The backup is plain files you can open without the app (with optional `rclone crypt`).

2. Own Google OAuth client, without making non-technical users fight the Terminal: Because Google is retiring rclone's shared OAuth client — and shipping a single embedded client secret in an open-source app with restricted Drive scopes isn't viable — the app includes a step-by-step assistant that opens the exact Google Cloud console pages and automatically ingests the downloaded JSON credentials (passing them via a private temporary config file, never command-line arguments).

3. Unattended NAS/disk reliability: A large chunk of the work went into the unglamorous failure modes — verifying APFS volume / NAS identity before writing, silent SMB remounting, stall/disconnect watchdogs when a NAS drops mid-transfer, catching up missed schedules, and reporting real failure states instead of silently failing.

4. Native AppKit + optional Mac OS X 10.4 Tiger mode: It's a lightweight native macOS app (no Electron), plus a Linux CLI/systemd edition with an Omarchy 4 bar widget (https://github.com/AlexanderSmyslowski/omarchy-drive-backup). And because life is short, there's a toggle in the View menu to switch the UI to classic 2005 Tiger Aqua.

One caveat up front: Apple Developer ID verification is still pending, so `v2.11.3` is unsigned for now (SHA-256 checksums + Homebrew tap are in the README).

Repo: https://github.com/AlexanderSmyslowski/gdrive-tiger-backup
Happy to answer questions about the rclone/SMB/OAuth/AppKit details!
```

**Likely HN questions & crisp answers to keep handy:**
- *"Why not just use a 3-line rclone cron job?"* → You can! That's actually how this started. The extra code is the difference between a script that works on day 1 and one you trust unattended for a year: verifying you're writing to the right volume/NAS, catching stalled SMB transfers, handling missed runs when a laptop sleeps, keeping versioned restores verifiable, and letting non-terminal users connect their own Google OAuth client.
- *"Why 'Tiger' in the name?"* → Started as a tribute to Mac OS X 10.4 Tiger's unmistakable clarity (green orb = backed up, pinstripes, zero ambiguity). Today it defaults to the current macOS look and lets you switch to Tiger in Settings/View. Requires macOS 13+.
- *"What about Google Takeout?"* → Takeout is manual, slow, and hard to run incrementally on a daily schedule. This runs incrementally every day and keeps earlier versions of modified/deleted files.

---

### 2C. X / Bluesky / Mastodon

**Attach:** `docs/images/social-preview.png` (or 15-sec Modern ↔ Tiger clip)

```text
Google Drive syncs your files. It doesn't back them up.

I built GDrive Backup Tiger — a free, open-source app (MIT) for versioned, read-only Google Drive backups to an external disk or NAS.

- Native macOS app (modern look + toggleable Mac OS X 10.4 Tiger Aqua theme)
- Linux CLI + Omarchy 4 bar widget
- Guided Google OAuth setup, optional rclone crypt, no Terminal needed

https://github.com/AlexanderSmyslowski/gdrive-tiger-backup
```

---

## Wave 3 — Evergreen Discovery & German Mac Press

### 3A. German Mac Press Pitch (`Mac & i / heise`, `iFun.de`, `Macwelt`)

**Subject:**
```text
Open-Source-Tipp: GDrive Backup Tiger – Versionierte Google-Drive-Backups auf NAS/Festplatte (mit Mac-OS-X-Tiger-Look)
```

**Body:**
```text
Hallo Redaktion,

kurzer Hinweis auf ein kostenloses Open-Source-Tool (MIT-Lizenz), das ich für macOS (und Linux) entwickelt habe: **GDrive Backup Tiger**.

Die Idee dahinter: „Google Drive für Desktop“ ist eine Synchronisierung, kein Backup — versehentliche Löschungen oder Ransomware werden direkt in die Cloud gespiegelt. GDrive Backup Tiger legt stattdessen zeitgesteuert eine unabhängige, versionierte Kopie von Google Drive auf einer externen Festplatte (APFS) oder einem NAS (SMB) ab — rein lesend, mit Export von Google Docs/Sheets/Slides in Office-Formate, verifizierter Wiederherstellung, optionaler Verschlüsselung (`rclone crypt`) und komplett auf Deutsch.

Zwei Besonderheiten, die für eure Leser interessant sein könnten:
1. Weil Google die geteilte OAuth-Kennung von rclone abschaltet, führt die App Schritt für Schritt ohne Terminal durch das Anlegen einer eigenen kostenlosen Google-Zugangskennung.
2. Die native AppKit-App nutzt standardmäßig das aktuelle macOS-Design — lässt sich im Menü aber per Klick in den klassischen **Mac-OS-X-10.4-Tiger-Look** (Nadelstreifen, Aqua-Buttons) umschalten.

GitHub & Screenshots: https://github.com/AlexanderSmyslowski/gdrive-tiger-backup

Viele Grüße
Alexander Smyslowski
```

---

### 3B. Awesome-List PR Snippets & Directories

- **`jaywcjlove/awesome-mac`** (under *Backup* or *Cloud Storage*):
  ```markdown
  * [GDrive Backup Tiger](https://github.com/AlexanderSmyslowski/gdrive-tiger-backup) - Versioned, read-only backups of Google Drive to an external disk or SMB NAS with a native macOS UI (Modern & Mac OS X Tiger look). [![Open-Source Software][OSS Icon]](https://github.com/AlexanderSmyslowski/gdrive-tiger-backup) [![Freeware][Freeware Icon]](https://github.com/AlexanderSmyslowski/gdrive-tiger-backup/releases)
  ```
- **AlternativeTo:** List **GDrive Backup Tiger** as an open-source (MIT) macOS + Linux alternative to *Google Drive for desktop*, *Arq Backup*, *Synology Cloud Sync*, and *Insync*.
- **Homebrew Core Cask (`homebrew-cask`):** Once releases are notarized and the repo passes Homebrew's notability threshold (~75+ GitHub stars), submit `Casks/g/gdrive-backup-tiger.rb` directly to `Homebrew/homebrew-cask` so users can run `brew install --cask gdrive-backup-tiger` without even tapping first.
