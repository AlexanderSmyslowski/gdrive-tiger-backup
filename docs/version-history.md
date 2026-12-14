# Version publication history

Git preserves every source commit, while a GitHub Release is a separate
publication record. This project continued version development after v1.5.0
without merging the development branch or creating later tags and releases.
The source history is retained without squashing, and the missing publication
records are restored transparently as historical source milestones.

| Version | Build | Source commit | Publication record |
| --- | ---: | --- | --- |
| v1.0.0 | 1 | `567f353` | Original tag; bundle metadata used `1.0`; release page added retrospectively |
| v1.1.0 | 2 | `826e5d0` | Published 2026-05-24 |
| v1.1.1 | 3 | `944b74a` | Published 2026-05-24 |
| v1.2.0 | 4 | `6067ba6` | Published 2026-05-24 |
| v1.2.1 | 5 | `9c00998` | Published 2026-05-24 |
| v1.2.2 | 6 | `c8a5c58` | Published 2026-05-24 |
| v1.3.0 | 7 | `4dcef3f` | Published 2026-05-24 |
| v1.3.1 | 8 | `7cf3c1a` | Published 2026-05-24 |
| v1.4.0 | 9 | `9cd5373` | Published 2026-05-24 |
| v1.5.0 | 10 | `beb1e5b` | Published 2026-05-24 |
| v1.6.0 | 11 | — | Internal milestone only; no matching app metadata or honest tag exists |
| v1.6.1 | 12 | `e71e16f` | Historical source milestone published retrospectively |
| v1.7.0 | 13 | `39f9e03` | Historical source milestone published retrospectively |
| v1.8.0 | 14 | `bdff900` | Historical source milestone published retrospectively |
| v1.9.0 | 15 | `32544f2` | Historical source milestone published retrospectively |
| v2.0.0 | 16 | `4a9faa4` | Historical source milestone published retrospectively |
| v2.1.0 | 17 | `89f3477` | Historical source milestone published retrospectively |
| v2.2.0 | 18 | `8b7d620` | Historical source milestone published retrospectively |
| v2.2.1 | 19 | `3eaa217` | Historical source milestone published retrospectively |
| v2.2.2 | 20 | `d14c1b0` | Historical source milestone published retrospectively |
| v2.3.0 | 21 | `0714564` | Historical source milestone published retrospectively |
| v2.3.1 | 22 | `c3c94b2` | Historical source milestone published retrospectively |
| v2.3.2 | 23 | `7ecda45` | Historical source milestone published retrospectively |
| v2.4.0 | 24 | tag `v2.4.0` | Published tested release |
| v2.4.1 | 25 | tag `v2.4.1` | Superseded; its protected entitlement caused macOS to reject the unsigned app at launch |
| v2.4.2 | 26 | tag `v2.4.2` | Superseded tested release |
| v2.4.3 | 27 | tag `v2.4.3` | Superseded tested release |
| v2.4.4 | 28 | tag `v2.4.4` | Superseded tested release |
| v2.4.5 | 29 | tag `v2.4.5` | Superseded tested release |
| v2.4.6 | 30 | tag `v2.4.6` | Previous release |
| v2.5.0 | 31 | `f5a8919` | Unpublished intermediate milestone; destination selection first ships publicly in v2.6.0 |
| v2.5.1 | 32 | `91a5241` | Unpublished intermediate milestone; deferred NAS retry first ships publicly in v2.6.0 |
| v2.6.0 | 38 | tag `v2.6.0` | Catch-up scheduling, unattended NAS reliability and cleanup fixes; previous release |
| v2.7.0 | 39 | tag `v2.7.0` | Setup without Terminal, bundled rclone and jq, plain-language UI; previous release |
| v2.8.0 | 40 | tag `v2.8.0` | Backups per destination with drive names and expandable runs; Linux engine groundwork; previous release |
| v2.9.0 | 41 | tag `v2.9.0` | Updates installed from the app with checksum verification; previous release |
| v2.9.1 | 42 | tag `v2.9.1` | Installer re-registers the schedule agent; first update delivered by the in-app updater; previous release |
| v2.10.0 | 43 | tag `v2.10.0` | Own Google OAuth client set up from the app; previous release |
| v2.11.0 | 44 | tag `v2.11.0` | Modern and Tiger appearance; Drive Backup for Linux and Omarchy; previous release |
| v2.11.1 | 45 | tag `v2.11.1` | Client secret and token kept out of rclone command lines (Mac and Linux); appearance in Settings and menus; previous release |
| v2.11.2 | 46 | tag `v2.11.2` | Security hardening (postinstall, updater TOCTOU, non-executing config parser, NAS containment, Restore) and macOS UI bugfixes; previous release |
| v2.11.3 | 47 | tag `v2.11.3` | Catch-up retries for actively changing duplicate Drive folders and hardened curl retries in build/release scripts; previous release |
| v2.11.4 | 48 | tag `v2.11.4` | Updater checksum handoff, macOS NAS share pinning & Bonjour normalization, non-disruptive schedule apply, Linux setup/UUID/findmnt/uninstall fixes, and bounded restore timeouts; previous release |
| v2.12.0 | 49 | tag `v2.12.0` | Apple Developer ID signing, notarization, and updater Team ID pinning (`KV679G5RVM`); previous release |
| v2.12.1 | 50 | tag `v2.12.1` | Native macOS `Installer.app` update handoff (no `osascript` prompt) and selectable Linux backup schedules; previous release |
| v2.12.2 | 51 | tag `v2.12.2` | Security update for bundled `rclone` (`v1.76.0` -> `v1.76.1`, Go 1.27.5 and local/config/name-transform CVE fixes); previous release |
| v2.12.3 | 52 | tag `v2.12.3` | macOS SMB Unicode NFD normalization fix (`mkdir: file exists` on umlaut/accent folders) and single-alert failure notification deduplication; current release |

No retrospectively built installer is presented as an original historical artifact.
Retrospective release pages expose GitHub's source archives and state
their later publication date. The v2.4.3, v2.4.4, and v2.4.5 installers are built and verified from their exact tags:
v2.4.3 during the transparent publication repair, v2.4.4 as its tested successor, and v2.4.5 as v2.4.6's predecessor. v2.12.3 is the current release.

Future version tags trigger the release workflow. It refuses a tag that does
not match the app version, positive build number, README, and dated changelog
section; it also refuses to publish while entries remain under **Unreleased**.
Only a tagged commit already contained in `main` can become a release. The
workflow reruns the full suite, builds and verifies the installer, publishes a
SHA-256 digest, and then creates the GitHub Release.
