# Drive Backup: the Linux edition (preview)

The backup engine also runs on Linux, without a graphical app, in the style of
[Omarchy](https://omarchy.org) and other keyboard-first setups: a command, a
systemd timer, desktop notifications and a Waybar module. It keeps the same
safety rules as on macOS: read-only Google access, retained versions, catch-up
of missed days, a destination identified by its filesystem UUID, and a
watchdog for vanished network shares and stalled copies.

Status: preview. The engine test suites run on Ubuntu and Arch Linux in CI, and
the installer, setup, timer and status were tried in an Ubuntu 24.04 virtual
machine. On 2026-11-28 a dry run over a 97 GB Drive (Ubuntu server) and a real
backup of a small private Gmail Drive onto a second disk (Omarchy 4, Arch Linux
ARM) finished without errors. Larger real backups are still to be done;
please report anything that does not work.

## Requirements

- rclone 1.70 or later, jq, util-linux (`findmnt`, `flock`), diffutils (`cmp`)
- a destination that is not the system disk: a mounted external disk
  (ext4, btrfs, xfs, …) or a mounted network share (cifs/smb3, nfs). The
  backup never mounts shares itself and never stores a NAS password; mount it
  with your system's tools (for example a systemd `.mount` unit).
- for the schedule: a systemd user session; for notifications: a notification
  daemon such as mako

Arch / Omarchy:

```bash
sudo pacman -S rclone jq util-linux diffutils
```

Debian / Ubuntu: `sudo apt install jq util-linux diffutils`, and rclone from
<https://rclone.org/install/> (the distribution package is often too old).

## Install

### Arch / Omarchy (AUR)

Once the package is published to the AUR, install it with:

```bash
yay -S drive-backup
drive-backup agent    # or by hand: drive-backup setup
```

The package installs under `/usr`. Setup, configuration, history and the
systemd timer remain per user. An existing home installation's engine and
systemd units take priority. To switch to the package, run
`packaging/linux/install.sh --uninstall` from the unpacked release or source
tree. To keep the daily schedule, run `systemctl --user enable --now drive-backup.timer`
afterward. Your configuration, history and backups are kept.

### User-level install

From a release, on any Linux with systemd (releases after v2.10.0 carry
`drive-backup-linux-<version>.tar.gz`; set `v` to the number of the
[latest release](https://github.com/AlexanderSmyslowski/gdrive-tiger-backup/releases/latest)):

```bash
v=X.Y.Z
base=https://github.com/AlexanderSmyslowski/gdrive-tiger-backup/releases/download/v$v
curl -fLO "$base/drive-backup-linux-$v.tar.gz"
curl -fLO "$base/SHA256SUMS.txt"
sha256sum -c --ignore-missing SHA256SUMS.txt
tar -xzf "drive-backup-linux-$v.tar.gz"
"drive-backup-$v/packaging/linux/install.sh"
drive-backup agent    # or by hand: drive-backup setup
```

Or from the source code:

```bash
git clone https://github.com/AlexanderSmyslowski/gdrive-tiger-backup.git
cd gdrive-tiger-backup
packaging/linux/install.sh
drive-backup setup
```

The installer needs no root. It puts the engine into
`~/.local/share/drive-backup`, the command into `~/.local/bin` and the
systemd units into `~/.config/systemd/user`. Run it again to update;
`packaging/linux/install.sh --uninstall` removes the program and keeps your
configuration, history and backups.

`setup` connects Google Drive (read-only, in the browser), asks for the backup
folder and enables the daily schedule.

### Your own Google connection

Google retires the sign-in client built into rclone during 2026, so the backup
signs in with a client in your own Google Cloud project. `setup` lists the five
console pages to open (new project, enable the Drive API, Google sign-in setup,
for a private Gmail account the branding links and "Publish app", and a client
of type **Desktop app**). Click **Download JSON**; `setup` finds the newest `client_secret_*.json`
in `~/Downloads`, checks it, keeps a private copy in
`~/.config/drive-backup/google-oauth-client.json` and signs in.

A private Gmail account needs the app published, or Google signs the backup out
after 7 days. Google publishes only an app with a home page and a privacy
policy; under **Branding** enter
`https://github.com/AlexanderSmyslowski/gdrive-tiger-backup` and
`https://github.com/AlexanderSmyslowski/gdrive-tiger-backup/blob/main/PRIVACY.md`
(and `github.com` as authorized domain if asked), save, then **Publish app**
under **Audience**. Google shows "app not verified" once at sign-in; it is your
own app.

**Let an AI agent do it.** `drive-backup agent` starts your default
agent on Omarchy (Claude Code, Codex, OpenCode, …) with a step-by-step guide
that ships with the backup
([`packaging/agent-skill/drive-backup-google-setup/SKILL.md`](../packaging/agent-skill/drive-backup-google-setup/SKILL.md)).
It walks you through the console one page at a time, finds the downloaded file,
connects, asks for the backup disk and runs a dry run. It never sees your
Google password and never shows the client file. Without Omarchy the command
prints the task to give any agent.

An existing remote that still uses rclone's client is offered the switch in
`setup`, or later with `drive-backup connect`. It is switched only after
a temporary remote has signed in and read Drive, and never while a backup runs.

On a machine without a browser, connect over SSH from your computer with
`ssh -L 53682:127.0.0.1:53682 <machine>` and open the link that rclone prints.

## Use

```text
drive-backup status          last run, last success, every destination
drive-backup status --json   the same for scripts
drive-backup schedule hourly   run every hour
drive-backup schedule daily    run once from 20:00; retry missed runs
drive-backup schedule manual   turn off automatic backups
drive-backup check           dry run: show what would be copied
drive-backup run             back up now
drive-backup log             follow the backup log
drive-backup connect         (re)connect Google Drive with your own client
drive-backup omarchy-menu    add a Drive Backup submenu to the Omarchy menu
drive-backup agent           let your AI agent guide you through the setup
```

Use **Change schedule** in the Omarchy panel or the command above. Changing
the schedule keeps your Google connection, destination and history. The status
reflects the timer's current state. A legacy `manual` setting with an active
timer is shown as `hourly`, which is how that installation actually runs.

Daily mode uses hourly wakeups to catch up a missed or failed run from 20:00.
Hourly mode runs at each wakeup. Manual mode turns the timer off and keeps
**Back up now** available.

Files:

- configuration: `~/.config/drive-backup/config`
- log, status and history: `~/.local/state/drive-backup/`

## Waybar

Copy the module from
[`packaging/linux/waybar-module.jsonc`](../packaging/linux/waybar-module.jsonc)
or `/usr/share/doc/drive-backup/waybar-module.jsonc` on Arch into your Waybar
configuration and add `"custom/gdrive-backup"` to a modules
list. It shows `✓ 3h` (hours since the last success), `✕` after a failure,
`↻` while a backup runs and `!` when the last success is older than 36 hours,
with CSS classes `success`, `failure`, `running`, `stale` and `never`.

## Omarchy

The [Drive Backup plugin for Omarchy](https://github.com/AlexanderSmyslowski/omarchy-drive-backup)
puts the backup state in the bar and the common actions in a panel. Install it
with:

```bash
omarchy plugin add https://github.com/AlexanderSmyslowski/omarchy-drive-backup.git --enable
```

<p align="center">
  <img src="images/omarchy-plugin.png" width="560" alt="Drive Backup panel in the Omarchy bar: state, last run, schedule, the destination, and buttons for Back up now, Dry run, Show log and Connect Google">
</p>

## Omarchy menu

`drive-backup omarchy-menu` adds a **Drive Backup** submenu to the
Omarchy menu (Super + Space) with Back Up Now, Dry Run and Show Log, plus Show
Status when the Drive Backup shell plugin is installed. Omarchy plugins cannot
add menu rows themselves; the menu reads only Omarchy's own file and yours, so
the command writes the rows once into
`~/.config/omarchy/extensions/omarchy-menu.jsonc`, keeps everything else in
that file and does nothing if the submenu is already there. To remove it,
delete the lines below the comment `Added by "drive-backup omarchy-menu"`.
