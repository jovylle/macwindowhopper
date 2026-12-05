# Releasing

This describes how a version gets out today. It is a manual process with one workflow that builds the artifacts.

## What a release is

- A version in the `VERSION` file (for example `0.1.0`).
- A git tag `v<version>` on `master` (for example `v0.1.0`).
- A GitHub release with `MacWindowHopper-<version>.dmg` and `MacWindowHopper-<version>.dmg.sha256` attached.
- A `CHANGELOG.md` entry for the version.

The app shows the version from its Info.plist in Settings > About and in Diagnostics. `CFBundleShortVersionString`
is the `VERSION` file. `CFBundleVersion` is the number of git commits, or 1 when git is not available.

## Steps

1. **Merge to `master`.** Merge `develop` into `master` once it is ready. CI runs `scripts/check.sh` on the merge.
2. **Bump the version.** Edit `VERSION` and add a `CHANGELOG.md` entry with today's date. Commit both on `develop`
   first, then merge.
3. **Run the check locally.** `scripts/check.sh` must pass with zero warnings. It is the same check CI runs.
4. **Build and pack locally (optional).** `scripts/build-app.sh` writes `build/MacWindowHopper.app`, and
   `scripts/make-dmg.sh` writes the DMG and its `.sha256` in `build/`. Open the DMG on a second Mac or a clean account
   before you publish it.
5. **Tag.** `git tag v<version>` on the `master` commit, then `git push origin v<version>`. Pushing a tag is what starts
   the release workflow.
6. **Release workflow.** `.github/workflows/release.yml` checks that the tag matches `VERSION`, runs the check, builds
   the app, makes the DMG, and creates the GitHub release with `gh release create`. It uses the built-in `GITHUB_TOKEN`
   with `contents: write`.
7. **Update the cask.** Copy the `sha256` of the DMG from the `.sha256` file into
   `packaging/homebrew/macwindowhopper.rb`, set the version, and check the URL. The file is a draft until this is done.
8. **Check the release page.** Download the DMG from the release, run `shasum -a 256 -c` against the `.sha256` file,
   and open the app once on a Mac you control.

## Build number and version

- `VERSION` is the only place the version is typed. `build-app.sh` reads it.
- The build number is `git rev-list --count HEAD`. The release workflow fetches the full history for this reason.
  A shallow clone gives a lower number, so do not build releases from a shallow clone.

## Signing and notarization: not done

The released app is **not signed with a Developer ID certificate** and it is **not notarized**. The DMG is not signed
either. On a developer Mac, `scripts/setup-signing.sh` creates a local self-signed identity ("MacWindowHopper Local
Signing") and `scripts/build-app.sh` signs with it, so builds keep one code identity and the Accessibility approval
survives rebuilds. That identity is local: it is not trusted on other Macs. CI builds have no such identity and are ad hoc
signed. Beta and release builds must keep the same bundle identifier and the same signing identity, or macOS treats them as
different apps and asks for approval again. Consequences:

- macOS blocks the first launch of a downloaded app. The README explains how to open it (System Settings > Privacy &
  Security > Open Anyway).
- A downloaded, ad hoc signed build has a new code identity for each release, so after an update macOS may ignore the
  Accessibility grant. The README explains how to add it again. A Developer ID certificate would keep one identity
  across releases.
- Gatekeeper and quarantine checks do not vouch for the app. The `.sha256` file only checks the download.

To change this, a maintainer would need:

- An Apple Developer Program membership and a **Developer ID Application** certificate. Signing with it gives the app a
  stable identity, so an Accessibility grant survives updates.
- A `notarytool` submission (with an app-specific password or an App Store Connect API key) and `stapler` to attach
  the ticket to the DMG. Notarized apps open without the Open Anyway step.
- A step in the release workflow that signs with that certificate and notarizes the DMG.

Credentials must never be in the repository. The certificate goes in the maintainer's keychain on their own Mac. For CI,
it can go in repository secrets (a base64-encoded `.p12` and its password, plus the notary credentials), and the
workflow should import it into a temporary keychain and delete it at the end of the job. None of this is set up.

## Support endpoint secrets

The "Report a problem" endpoint and key come from two environment variables read by `scripts/build-app.sh`:

- `MWH_SUPPORT_URL` becomes `MWHSupportURL` in Info.plist. Keep it out of the repository too.
- `MWH_SUPPORT_KEY` becomes `MWHSupportKey` in Info.plist. It is written into the app, so anyone with the app can read
  it (see `docs/PRIVACY.md`). It is still kept out of the repository and out of logs.

The release workflow reads them from the repository secrets `MWH_SUPPORT_URL` and `MWH_SUPPORT_KEY`. Set them under
Settings > Secrets and variables > Actions only if you want reports to work in released builds. If they are not set, the
release has no endpoint and the window offers Copy report and Open a GitHub issue. The build never prints them.

## Things not to do

- Do not commit a key, a certificate, a `.p12` file or a notary password.
- Do not tag a version that does not match `VERSION`. The workflow refuses it.
- Do not replace a published DMG. Publish a new version instead.
