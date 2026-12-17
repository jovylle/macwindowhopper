# Privacy

MacWindowHopper runs on your Mac. It does not collect telemetry, crash reports or usage data, and it does not
connect to the network in the background. The only time anything leaves your Mac is when you press **Send** in the
"Report a problem" window.

## When anything leaves the Mac

- **Only when you press Send.** Opening the window, typing, and turning Include diagnostics on or off send nothing.
- **Only to the endpoint built into the app.** The endpoint is set when the app is built (see the README, "Report a
  problem"). An app built without one has no endpoint, and Send is replaced by two buttons that do not send anything:
  - **Copy report** puts the report text on the clipboard. Nothing is sent.
  - **Open a GitHub issue** opens your browser on a new GitHub issue with the report prefilled. This happens only when
    you click it. The issue is public, so the email is left out of it, and it is then up to you whether to submit it.

## What a report contains

A report is one JSON object with these keys, and no others:

| Key | What it holds |
| --- | --- |
| `subject` | The first 80 characters of your text, on one line, cut at a word boundary. |
| `body` | Your text. If it is shorter than 10 characters, the words "(sent from the macwindowhopper report form)" are added after it. |
| `email` | Only if you typed one. Optional. |
| `severity` | Always `low`. |
| `context` | Only when Include diagnostics is on. See below. |

The form has no name field, so no `name` is sent. No `website` field is ever sent.

The `context` text is one line that reads like this:

```
macwindowhopper 1.0.0 (1), macOS 15.6.0, arm64; Accessibility granted; event tap active; Secure input off;
Option+Tab hotkey ok; listed 5 of 8 windows; rejections: minimized=1, system-app=2
```

It holds the app version and build, the macOS version, the processor type, whether Accessibility is granted, whether
the key listener and the hotkey fallback are working, whether Secure Event Input is on, and the number of windows
listed and dropped (with the reason for each). When Secure Event Input is on, it names the app that holds it, if
macOS tells us. It never holds a window title, the name of an app's window, a file path, or your user name.

**Show what is sent** in the window prints the exact JSON that Send posts, without the key.

## What stays on the Mac

- The email you typed is remembered in the app's preferences (`mwh.reportEmail`) when you press Send, so the form is
  filled in next time. Clearing the field and pressing Send again forgets it. Without an endpoint there is no Send, so
  the email is not remembered.
- Your text stays in memory while the app runs. It is cleared when you close the window after a report was sent. It is
  not written to disk.
- The trigger log at `~/Library/Logs/MacWindowHopper/trigger.log` records trigger events and errors (see the README,
  "Trigger log") so a trigger that does not work can be explained. It holds no window titles and is never sent;
  **Reveal log** only shows it in Finder. The same folder holds `last-list.txt`, the last window listing the
  switcher built, which is overwritten on each listing and can hold window titles. It is never sent either.

## The key

The app sends a key in the `x-supportdesk-key` header so the server knows which source the report is from. The key is
built into the app, so anyone who has the app can read it out of the app's Info.plist. A key cannot be kept secret
inside an app.

The real protection is on the server: the per-client and per-source rate limits, the strict schema that rejects any
unknown key, and the audit log. A leaked key can send some reports, and the server limits how many and checks what
they contain.
