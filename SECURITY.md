# Security Policy

## Reporting a vulnerability

Report it privately with GitHub's private vulnerability reporting for this repository: open the **Security** tab and
choose **Report a vulnerability**. Do not open a public issue or pull request for it.

Include:

- The app version (from About in Settings, or `CFBundleShortVersionString` in the app's Info.plist) and the macOS version.
- What you did, what you expected, and what happened.
- Whether the problem needs Accessibility, Secure Event Input, or a specific app to be open.

Do not include a real API key, a support key, window titles of other people's private data, or any personal details in
a report. If a key may have leaked, say so and the maintainer will rotate it.

## What is in scope

- **The event tap and the hotkey fallback.** Code that sees keys (`EventTapTrigger`, `HotKeyTrigger`, the Secure Event
  Input path). A problem here could let the app read or act on keys it should not.
- **The report sender.** `ReportSender`, `ReportRequest`, `ReportBuilder` and the report window. A problem here could
  send data the user did not choose to send, or leak the key.
- **Window raising and listing** (`WindowProvider`, `WindowRaiser`) when it can act on windows the user did not pick.
- **The release build**: `scripts/build-app.sh`, `scripts/make-dmg.sh` and the release workflow, if they could put a
  secret in an artifact.

Out of scope: the lack of a Developer ID signature and notarization (documented in
[docs/RELEASING.md](docs/RELEASING.md)), problems that need the user to disable Accessibility or Secure Event Input
protections on purpose, and issues in macOS itself or in other apps.

## What to expect

The goal is to acknowledge a report, confirm or rule out the problem, and agree on a fix with you. No response or fix
date is promised; it depends on the maintainer's availability. If you want credit, say so in the report, and the
release notes will name you.
