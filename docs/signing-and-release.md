# Signing and release checklist

Unsigned packages remain useful for local development and PR CI. Public tag
releases (`v2.12.0` and later) use both Apple Developer ID certificate types
(Team ID `KV679G5RVM`):

- `Developer ID Application` for `GDrive Backup Tiger.app` and the bundled universal `rclone` and `jq` binaries
- `Developer ID Installer` for the final `.pkg`

When all 8 Apple signing and App Store Connect API notarization secrets are
configured in GitHub Actions, `.github/workflows/release.yml` imports the
certificates into an ephemeral runner keychain, signs the bundled tools, app,
and installer with hardened runtime and secure timestamps, submits the `.pkg`
to Apple's notary service, staples the ticket, and runs
`packaging/verify-pkg.sh --expect-signed --expect-notarized` before publishing
the release and `SHA256SUMS.txt`. If no Apple secrets are configured, the
workflow falls back to building and explicitly verifying an unsigned installer.

The build never stores certificate material or notarization credentials in the
repository. Import the certificates into the login keychain through Apple's
normal certificate workflow.

## One-time notarization setup

Create a keychain-backed notary profile. Run this interactively and enter the
Apple credentials only at the prompt:

```bash
xcrun notarytool store-credentials "gdrive-tiger-notary"
```

Do not put an app-specific password, private key, certificate archive, or
keychain password in Git, a config file, or a shell script.

## Build, sign, and notarize

Use the exact identity names reported by `security find-identity`:

```bash
APP_SIGN_IDENTITY="Developer ID Application: Example (TEAMID)" \
INSTALLER_SIGN_IDENTITY="Developer ID Installer: Example (TEAMID)" \
NOTARY_PROFILE="gdrive-tiger-notary" \
make pkg
```

`NOTARY_PROFILE` is accepted only when both signing identities are provided.
The package builder signs the app with hardened runtime and a secure timestamp,
signs the installer, waits for Apple's notary result, and staples the ticket.

## Verify before publishing

```bash
./packaging/verify-pkg.sh --expect-signed dist/GDrive-Backup-Tiger-*.pkg
pkgutil --check-signature dist/GDrive-Backup-Tiger-*.pkg
spctl --assess --type install --verbose=2 dist/GDrive-Backup-Tiger-*.pkg
xcrun stapler validate dist/GDrive-Backup-Tiger-*.pkg
```

Also install the package on a clean macOS 13 test account and on the current
macOS release, then complete one `--dry-run` on each before attaching it to a
GitHub release. GitHub's hosted CI verifies the deployment metadata and both
binary architectures, but it does not provide a macOS 13 runtime test here.

## CI behavior

The normal GitHub Actions workflow deliberately builds an unsigned package. It
checks source syntax, unit/integration tests, app linking, ad-hoc code-signing,
package contents, permissions, identifiers, and metadata without exposing
release credentials. Release signing and notarization stay an explicit
maintainer action until a separately reviewed secret-management workflow is
introduced.
