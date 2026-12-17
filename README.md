# MacWindowHopper

Hold Option and press Tab to hop between the windows on the screen under your pointer.

## Demo

![Demo: hold Option and press Tab to move through the window list, then release Option to raise a window](assets/demo/macwindowhopper-demo.gif)

- [Full-quality video with sound (MP4, 32 s)](https://github.com/jovylle/macwindowhopper/releases/download/v0.1.0/MacWindowHopper-demo.mp4)
- [Website](https://jovylle.github.io/macwindowhopper/)

The 0.1.0 demo video uses invented windows only.

### What's new in 0.2.0

[![HOP, a macOS window switcher: the card view, with Option and Tab held](assets/demo/hop-020-poster.png)](https://github.com/jovylle/macwindowhopper/releases/download/v0.2.0/MacWindowHopper-0.2.0-demo.mp4)

[Watch the 0.2.0 demo (MP4, 30 s, no sound)](https://github.com/jovylle/macwindowhopper/releases/download/v0.2.0/MacWindowHopper-0.2.0-demo.mp4):
the card view, arrow keys, letter hops, drag to reorder, Cards or List, and the six looks. It is made from captures of
the real app with ordinary windows open.

MacWindowHopper is a macOS menu bar app (no Dock icon, no dependencies) that lists the windows on the current screen,
lets you pick one, and raises it when you release Option. Status: version 0.2.0.
See [CHANGELOG.md](CHANGELOG.md).

![Hop Hints panel in dark appearance](assets/screenshots/hop-hints-dark.png)

## Why

When Secure Event Input is on, or the Accessibility grant is missing, the key listener behind a window switcher can
be blocked. A switcher in that state can do nothing and tell you nothing. MacWindowHopper has a hotkey fallback for
Option+Tab that works while the key listener is blocked, and the Diagnostics window says which path is working and why.

## Features

- Option+Tab switcher for the windows on the current screen (or all screens, in Settings).
- Hop Hints: press a row's letter to jump to that window.
- Most recently used order, or grouped by app.
- Close a window or quit its app from the list (Backspace and Shift+Backspace).
- Settings window, URL scheme (`macwindowhopper://`), a `switch` CLI trigger and a `--list` console command.
- Diagnostics window with a live check of the shortcut and of Secure Event Input.
- Report a problem window. It sends nothing unless you press Send (see Report a problem).
- Light and dark appearance, Reduce Motion, VoiceOver labels on each row.

## How it compares

Read from each project's GitHub README, release notes and issues on 2026-12-04. "Not stated" means we did not find
it there, not that the feature is missing. Projects change; check their pages before relying on a cell.

| | MacWindowHopper | [AltTab](https://github.com/lwouis/alt-tab-macos) | [DockDoor](https://github.com/ejbills/DockDoor) | [WindowHop](https://github.com/martonpaulo/windowhop) |
|---|---|---|---|---|
| Jump to a window by pressing a letter | Yes | Requested, open ([#210](https://github.com/lwouis/alt-tab-macos/issues/210)) | Not stated | Not stated |
| Windows on other Spaces | No | Not stated | Yes | Yes, except Spaces not visited since launch |
| Window previews | No | Not stated | Yes, live thumbnails | Optional, needs Screen Recording |
| Minimized windows | Opt-in setting | Not stated | Yes, in previews | Off by default, setting |
| Close a window from the switcher | Yes | Not stated | Yes, close buttons | Yes, with confirmation |
| Option+Tab fallback when Secure Event Input blocks the key listener | Yes, plus a diagnostics window | Not stated | Not stated | Falls back to the system Command+Tab in password fields |
| License | MIT | GPL-3.0 (per the repository) | Not stated | GPL-3.0 |

## Install

### Build from source

Needs the Xcode Command Line Tools (Swift 5.9 or later) on macOS 13 or later.

```sh
git clone https://github.com/jovylle/macwindowhopper.git
cd macwindowhopper
scripts/build-app.sh                 # writes build/MacWindowHopper.app (does not launch it)
open build/MacWindowHopper.app
```

### Download the DMG

Each release on the [Releases page](https://github.com/jovylle/macwindowhopper/releases) has
`MacWindowHopper-<version>.dmg` and a `.sha256` file. Check the file:

```sh
shasum -a 256 -c MacWindowHopper-<version>.dmg.sha256
```

Drag MacWindowHopper into Applications. **The app is not signed with a Developer ID and is not notarized**, so macOS
blocks the first launch. To open it:

1. Open the app from Applications. macOS says it cannot be opened. Dismiss the dialog.
2. Open System Settings > Privacy & Security, scroll to the message about MacWindowHopper, and click **Open Anyway**.
   (On macOS 13 and 14, Control-clicking the app and choosing Open also works.)
3. Confirm with your password or Touch ID.

Only do this for a DMG you downloaded from the Releases page of this repository and checked with the `.sha256` file.

## Permissions

MacWindowHopper asks for one permission:

- **Accessibility**: needed to list windows, raise them, and run the Option+Tab key listener. On launch the app asks
  for it. You can also open System Settings > Privacy & Security > Accessibility, or use the menu item "Open
  Accessibility settings" (it only opens the pane). Enable MacWindowHopper in that list.

It does not ask for Screen Recording. It makes no network connection unless you press **Send** in the Report a problem
window. Option+Shift+V and the URL scheme do not need Accessibility to open the switcher, but the window list stays
empty without it.

## Default behavior

- Lists only windows that are **on screen right now**: the same set Mission Control shows for this screen. Windows
  on other Spaces are not listed.
- Lists only windows on the **current screen** (the display under the mouse pointer when the switcher opens).
  Settings can list **all screens** instead; the panel still opens on the pointer's screen.
- Skips **minimized** windows and windows of **hidden** apps (Cmd+H).
- Skips ghost and helper windows: windows with alpha 0.01 or lower, and windows smaller than 40 points on either
  side. Apps with no such window on screen do not appear.
- Lists normal windows only. Never lists its own windows or system overlays (WindowManager, Dock).
- Most recently used window first.

## Triggers

Any one of these opens the switcher. They work independently.

| Trigger | What it does |
| --- | --- |
| Hold Option, press Tab | Shows the switcher. Each further Tab (or Shift+Tab, or `) moves the selection. Release Option to switch. |
| Quick press | Hold Option, press Tab, release Option within 100 ms: switches to the previous window without showing anything. |
| Menu bar item > Show windows | Opens the switcher; the keyboard then drives it. |
| Option+Shift+V | Opens the switcher (no Accessibility needed for this key). |
| `macwindowhopper://switch` | Opens the switcher. Run `open "macwindowhopper://switch"` from a terminal or a Shortcut. |
| `macwindowhopper switch` | Opens the switcher from a terminal, Shortcut or script. It tells the running app to open it, or opens the URL scheme when the app is not running (see Debugging). |

Clicking a row switches to it.

### URL scheme

Each link opens the app's action. Run `open "<link>"` in a terminal, or use it from a Shortcut.

| Link | What it does |
| --- | --- |
| `macwindowhopper://switch` | Opens the switcher. |
| `macwindowhopper://settings` | Opens Settings. |
| `macwindowhopper://diagnostics` | Opens the Diagnostics window. |
| `macwindowhopper://report` | Opens the Report a problem window. Sends nothing until you press Send. |

Other links are ignored.

## Keys

| Key | While the switcher is open |
| --- | --- |
| Tab, Shift+Tab, `, Left, Right | Move the selection. Up and Down do the same in a sticky session. In a hold session Up and Down reach the app underneath. |
| Return | Switch to the selected window. |
| Esc | Cancel the session. There is no on-screen hint for it. |
| Letter | Hop Hints: jump to that row's letter and switch (see Hint letters). Off when Hint letters are off in Settings. |
| Backspace | Close the selected window: its close button is pressed, and the app decides about unsaved changes. No confirmation. The session stays open and the list is read again. |
| Shift+Backspace | Quit the selected window's app (a normal quit request, not a force quit). The session stays open. |

The footer lists the keys: `⇥ next   letter hops   ⌫ close   ⇧⌫ quit`. Key hints can be switched off in Settings (Show).
A window that has no close button shows "This window cannot be closed" for 1.5 s.

### Hint letters (Hop Hints)

Every row shows a hint letter in a keycap. Press the letter to jump to that window and switch to it at once.

- Letters are assigned in list order from `ASDFGHJKL`, then `QWERTYUIOP`, then `ZXCVBNM`. The first 26 windows
  get a hint; a later row has no keycap letter and no key.
- **Hold session** (Option held): press Option+letter. A letter that is not a hint of a listed row passes through
  to the app, as usual.
- **Sticky session** (menu item, Option+Shift+V, URL): the panel has the keyboard, so press the plain letter.
- The letters are physical key positions on a US keyboard layout. On another layout the keycap shows the letter
  of the same key, which may not be the character that layout prints.
- **Hint letters off** (Settings > Show): no keycaps are drawn, no letters are registered, and Option+letter and
  plain letters do nothing in the switcher. Option+letter then reaches the app underneath, as it does with no switcher.

### Option+Tab: two paths

- **Event tap** (the normal path): sees the keys and swallows the ones it uses during a hold session.
- **Secure Event Input fallback:** while another app holds Secure Event Input (for example Terminal's
  Secure Keyboard Entry, or a password field), macOS hides key presses from event taps. Then:
  - Carbon hotkeys for Option+Tab and Option+Shift+Tab, registered at launch, start the hold session.
  - While a hold session runs, Carbon hotkeys for Option+Esc, Option+Return, Option+Left, Option+Right,
    Option+`, Option+/, Option+Backspace and Option+Shift+Backspace do what the same keys do in the tap path.
  - A 60 Hz poll of the Option key ends the session when Option is released (the tap's release event may be
    hidden too). Whichever release signal arrives first wins; the second one does nothing.
  - Both paths can report the same Tab press. A second Tab press within 60 ms is ignored, so the selection
    moves once.

The hotkeys need no Accessibility permission to register. Listing and raising windows still need it.
The fallback was tested on a Mac running macOS 26 while a test process held Secure Event Input: Option+Tab opened the switcher and releasing Option closed it (key presses were sent by a program, not typed by hand). Holding Tab and other keys is still untested under the lock; use the manual test under Troubleshooting.

## Settings

Open them from the menu bar item (Settings..., Command-comma), with `macwindowhopper://settings`, or by launching the app
again while it runs. The very first launch opens them once. Every change
applies to the next switcher session. Settings are stored in UserDefaults under keys prefixed `mwh.`.

| Setting | Default | What it does |
| --- | --- | --- |
| Look | Hop | Picks one of six looks (see Looks). Choosing a look sets Theme, Row density, Show position glyph and Show app name. Under Customize, change Theme or Row density, or change a Show position glyph or Show app name toggle; the card then says "Customized", and "Reset to preset" puts the look's values back. Show toggles other than these two never change with a look. |
| Launch at login | off | Starts the app at login (SMAppService). An error is shown inline. |
| Show menu bar icon | on | Hides the menu bar item. Then open Settings with `macwindowhopper://settings` or by launching the app again. |
| Include minimized windows | off | Lists minimized windows too. |
| Include windows of hidden apps | off | Lists windows of hidden apps (Cmd+H) too. |
| Include full-screen windows | on | Lists full-screen windows. Turn off to drop them. |
| Screens | This screen | This screen lists the windows of the screen under the pointer. All screens lists the windows of every screen, each under the screen that holds its center. The panel still opens on the pointer's screen. Windows on other Spaces cannot be listed; macOS only shows the windows of each display's current Space. |
| Excluded apps | none | Apps whose windows are never listed. Add running apps with "Add app..."; remove them with Remove. |
| Order | Recently used | Recently used keeps the most recent window first. By app groups each app's windows together, apps ordered by their most recent window. Custom keeps the windows in the slots you set with Shift+Up and Shift+Down in the panel, with new windows at the bottom; Option+Tab still goes by recency. Reset arrangement (shown with Custom) clears the saved slots. |
| Quick-press delay | 100 ms | How long Hold+Tab waits before the panel shows (0 to 500 ms, steps of 10). |
| Hold key | Option | Option or Control. It starts and holds the switcher (Hold+Tab, Hold+letter). Option+Shift+V always opens it. |
| Theme | System | System, Dark or Light. Applies to the switcher panel only. |
| Row density | Regular | Regular (44 pt rows) or Compact (36 pt rows). |
| Show: Header | on | The "HOP" line with the screen name and window count. Off removes the row, and the panel gets shorter. |
| Show: Hint letters | on | The keycap letters. Off also turns off jump-by-letter (see Hint letters). |
| Show: App icon | on | The app icon on each row. |
| Show: App name | on | Shows the app name under each window title. |
| Show: Position glyph | on | Shows the small screen diagram on each row. |
| Show: Screen number (all screens) | on | The screen-number chip on each row, when All screens lists more than one screen. |
| Show: Key hints at the bottom | on | The footer line of key hints. Off removes the footer; a notice still shows there. |

The Show toggles sit in their own section under the look cards. Everything there can be switched off; the window title is
always shown. The footer also shows a notice, and the Accessibility note when there are no windows, even with Key hints off.

The About section shows the name, the version from the app's Info.plist, and the repository URL (as plain text).

Preview the Settings layout without a desktop: `MacWindowHopper --render-demo-settings out.png [--dark|--light]`, or only the Look section with `--section look`.

## Looks

The Look section of Settings shows six cards. Each card is a miniature of the switcher in that look. Click one and the next
switcher session uses it. Cards keep the keyboard: Tab reaches them, and the arrow keys move between them. A look that follows
the system theme shows in the Settings window's current appearance.

| Look | What it is | Panel (dark) |
| --- | --- | --- |
| **Hop** (default) | The original amber look on a warm dark panel. | ![Hop panel](assets/screenshots/preset-hop-dark.png) |
| **Compact** | The Hop palette with 36 pt rows, titles only. | ![Compact panel](assets/screenshots/preset-compact-dark.png) |
| **Mono** | Grayscale, plain letters, pill selection, no position glyph. | ![Mono panel](assets/screenshots/preset-mono-dark.png) |
| **Ocean** | Deep blue, always dark, pill selection, larger corners. | ![Ocean panel](assets/screenshots/preset-ocean-dark.png) |
| **Paper** | Warm paper with a green accent, always light. | ![Paper panel](assets/screenshots/preset-paper-dark.png) |
| **Neon** | Near-black with a bright mint accent, compact, pill selection. | ![Neon panel](assets/screenshots/preset-neon-dark.png) |

Ocean is always dark and Paper is always light, so each has one palette. The panels above are drawn with `--dark`; Paper still
shows its light colors, because its palette has no dark side. Paper's secondary text is about 4.2:1 against its background,
below the 4.5:1 that the text and accent pairs meet.

## Design: Hop Hints

The switcher panel is called **Hop Hints**. It is a plain list, not a grid of tiles, and it uses no blur or vibrancy.

- **Panel:** solid fill, centered on the current screen, 14 pt corners, soft shadow. Follows the system light or dark
  appearance. Dark: background `#15130F`, text `#F2EDE3`, secondary `#A39E92`, border `#2B2822`. Light: background
  `#F6F1E7`, text `#1B1A17`, secondary `#6F6A5E`, border `#DDD5C5`. Accent (amber): `#F2A33A` dark, `#C77A12` light.
- **Layout:** a header line (`HOP` in amber, the screen name or "This screen", and the window count), then one row
  per window (44 pt, 2 pt apart), then a footer of key hints. At most 9 rows show; more rows scroll with the
  selection. The width follows the longest title: 420 pt at least, 460 pt at most.
- **Row:** hint keycap, app icon, title over the app name, and a **position glyph**: the screen as an outline, with
  the window's rect filled in it. A full-screen window fills the glyph; a left-half window fills the left half.
  Windows partly off screen show only their visible part. With Settings > Screens > All screens and more than one
  screen, the header reads "All screens · N windows", each row shows its screen number (1, 2, ...) in a small chip
  left of the glyph, and the glyph is drawn on that window's own screen.
- **Selection:** a 3 pt amber bar on the left edge and a faint amber fill. The keycap is filled amber.
  Selection changes do not animate.
- **Motion:** the panel fades in over 90 ms and does not scale. With Reduce Motion on, it appears at once.
- **Accessibility:** each row is labeled "hint, title, app name" and reports whether it is selected. With no
  Accessibility grant, the panel says so and the footer points at the Accessibility settings.

The shapes are drawn by `HopHintsView.swift`. The geometry and the hint letters are pure Core logic
(`WindowGlyph`, `HintAssigner`, `ListViewport`) and are unit tested.

## Diagnostics

The menu shows:
- `Accessibility: granted / not granted`
- `Event tap: active / inactive (reason)`
- `Open shortcut (Option+Shift+V): registered / not registered`
- `Secure input: off / ON (held by <app>) / ON (held by pid N) / ON (holder unknown)`: whether Secure Event
  Input is on and which app holds it. The holder is read from the IORegistry (`IOConsoleUsers`), which is not
  a public API, so it can show "holder unknown".
- `Hotkey fallback: active / Option+Tab taken by another app / not registered (error N)`: whether the Carbon
  Option+Tab hotkey registered. "Taken" means another app already owns that shortcut.
- `Re-arm triggers`: rebuilds the Option+Tab event tap and re-registers all hotkeys.

The event tap is checked every 2 seconds and rebuilt when macOS turned it off. It is also rebuilt after sleep
and after display changes.

### Diagnostics window

Open it from the menu bar item (Diagnostics...), with `macwindowhopper://diagnostics`, or from a terminal with
`--diagnose` (see Debugging). It is 480 pt wide and reads the state again once a second while it is open.

![Diagnostics window with Secure Event Input held by another app](assets/screenshots/diagnostics-secure-input.png)

- **Verdict:** a dot and one line: everything works, it works with a warning, or part of the switcher will not work.
- **Findings:** one per problem, most urgent first, in plain words with what to do. When nothing is wrong, one green
  finding. The rules:
  - Accessibility not granted: problem. Windows cannot be listed.
  - Another app has Secure Event Input on: warning, with the app's name when it is known. It becomes a problem when
    the Option+Tab hotkey fallback failed or another app owns Option+Tab, because then Option+Tab does nothing.
  - Another app uses Option+Tab: problem. Quit it, or use Option+Shift+V.
  - The event tap is not running and Secure Event Input is off: warning. Use Re-arm triggers.
- **Check your shortcut:** turn on "Test Option+Tab", then press Option+Tab. While the box is on and the window is
  open, Option+Tab is counted here and does not open the switcher. The window shows the counts for the key listener
  (event tap) and for the hotkey fallback, with a check mark once a press is seen. Option+Shift+V still opens the
  switcher. Closing the window turns the test off. Reset counts sets the counts back to zero.
- **Buttons:** Re-arm triggers. Open Accessibility settings (opens the pane only). Copy diagnostics (puts one line on
  the clipboard: app and macOS versions, the state of each check, the window counts and the rejection reasons; no
  window titles, no file paths). Close.

Preview it without a desktop: `MacWindowHopper --render-demo-diagnostics out.png [--secure-input]`.

### Trigger log

The app appends trigger events and errors to `~/Library/Logs/MacWindowHopper/trigger.log`: app launch and
Accessibility state, event tap start, rebuilds, creation failures and disabled-by-timeout or user-input events,
hotkey registration results, Option+Tab and Option+Shift+V presses seen by each path, menu, URL and CLI triggers,
re-arms, wake and display changes. Each line starts with a UTC timestamp. The file is local, holds no window titles,
and is capped at 64 KB: before it grows past the cap it is trimmed to its newest 500 lines. **Reveal log** in the
menu bar item or Settings > About shows it in Finder. Nothing in it is sent anywhere.

## Report a problem

Menu bar item **Report a problem...** (above Diagnostics), or `macwindowhopper://report`, opens a short form. One field
is required: **What is not working?** A few words are enough. Email is optional and is remembered after you send.
**Include diagnostics** is on by default. **Show what is sent** prints the exact JSON that Send posts, without the key.
There is no keyboard shortcut for this window.

![Report a problem window](assets/screenshots/report.png)

Exactly what a report contains, and when anything leaves your Mac, is in [docs/PRIVACY.md](docs/PRIVACY.md).

### Build-time endpoint

The endpoint and key are not in the repository. `scripts/build-app.sh` reads two environment variables:

| Variable | Becomes | Notes |
| --- | --- | --- |
| `MWH_SUPPORT_URL` | `MWHSupportURL` in Info.plist | The intake URL, for example `https://<your supportdesk host>/api/intake`. Plain `http` is allowed only for `localhost` or `127.0.0.1`. |
| `MWH_SUPPORT_KEY` | `MWHSupportKey` in Info.plist | The source key. Never commit it. |

The two keys are written only when both variables are set. Without them the app has no endpoint: the window offers
**Copy report** and **Open a GitHub issue** instead of Send, and makes no network call. A key built into an app can
be read from the app, so treat it as public (see docs/PRIVACY.md).

### Setting up a supportdesk source (maintainer)

Add a source for the app to the supportdesk sources file (outside this repository). Its `origins` list is empty,
because a native app sends no browser origin:

```json
{ "name": "macwindowhopper", "key": "<random key>", "origins": [] }
```

Generate the key with a random generator, store it outside the repository, and give it to the build as
`MWH_SUPPORT_KEY`. Never paste a real key into an issue, a commit or this README.

### Testing

- Preview the window without a desktop. It uses made-up text and reads no endpoint or key:
  `MacWindowHopper --render-demo-report out.png [--sent|--error] [--no-endpoint]`.
- The text rules and the response messages are unit tested in Core (`ReportBuilder`, `ReportRequest`, `ReportResponse`).

## Troubleshooting

### Secure Event Input

Some apps turn on Secure Event Input: Terminal's Secure Keyboard Entry, and any password field. While it is on, the
event tap receives no keys, and Option+Tab runs on the Carbon hotkey fallback. Check the Diagnostics window: it names
the app that holds Secure Event Input when macOS tells us. Turn off the secure mode in that app (for Terminal, clear Shell >
Secure Keyboard Entry), or use Option+Shift+V, which does not depend on the event tap.

### Accessibility after an update

macOS ties the Accessibility approval to the app's code identity. An ad hoc signed build gets a new identity on every
build, so after a rebuild or an update macOS may ignore the old grant and the window list stays empty. Remove
MacWindowHopper from System Settings > Privacy & Security > Accessibility, add it again, then choose **Re-arm
triggers** in the menu.

If you build from source, run `scripts/setup-signing.sh` once. It creates a local self-signed identity in your login
keychain, and `scripts/build-app.sh` then signs every build with it. The identity stays the same, so you approve the app
once and later rebuilds (beta or release, same bundle identifier) keep the approval.

Without Accessibility the menu item, Option+Shift+V and the URL scheme still open the switcher, but the window list
stays empty and says "Grant Accessibility to list windows". The menu bar icon shows a warning.

### Another app owns Option+Tab

If another app registered Option+Tab before MacWindowHopper, the hotkey fallback cannot start and the menu says
`taken by another app`. The Diagnostics window reports it as a problem. Quit the other app, or use Option+Shift+V.

### Manual test: Secure Event Input

The build and unit tests cannot cover this. Run it on the Mac yourself.

1. In Terminal.app, turn on Shell > Secure Keyboard Entry. Focus a window of another app (not Terminal).
   Hold Option and press Tab: the switcher should appear. Release Option: the selected window should come
   forward.
2. The menu should show `Secure input: ON (held by Terminal)` and `Hotkey fallback: active`.
3. Turn Secure Keyboard Entry off. Hold Option, press Tab once, and release Option: the selection should move
   one step, not two. Repeat with several Tab presses while Option is held: each press should move one step.

Record the result of each step. If step 1 fails, the Secure Event Input fallback does not work on this macOS
version, and the Carbon hotkey assumption under Triggers is wrong.

### Manual test: card view

The card grid is the default view (Settings > Look > View: Cards or List). On the Mac:

1. Open the switcher. Windows show as cards: icon, title, app name, hint letter top-left, position glyph top-right.
2. Arrow keys (sticky session, from the menu item) move to the neighbouring card, wrapping at the edges. Tab still
   goes by recency.
3. Hold Option, press Tab, then Up or Down: the selection moves a grid row and the keys do not reach the app below.
4. With more than 12 windows the grid shows 3 rows and scrolls with the selection.
5. With Order = Custom: drag a card onto another card, or press Shift+Arrow, and the window moves to that slot.
6. Switch View to List: the original rows come back.

### Manual test: custom order

The build and unit tests cannot cover the panel or the mouse. Set Settings > Windows > Order to Custom, then run these
on the Mac. Record the result of each step.

1. Drag: press a row, move the pointer a few points, and release on another visible row. The row moves to that slot and
   stays selected.
2. Click: press and release on a row without moving. That window comes forward, as before.
3. Shift+Up and Shift+Down: open the switcher from the menu item (a sticky session), select a window, and press them.
   The window moves one slot up or down, and the other rows keep their slots.
4. Option+Tab: hold Option and press Tab. The switcher goes to the previously used window, and each further Tab moves
   to the next most recent one. The rows stay where they are; only the highlight moves.
5. New window: open a new window. It appears at the bottom of the list, and the other rows keep their slots.
6. Relaunch: quit MacWindowHopper, start it again, and open the switcher. The order is the same.
7. Reset arrangement: click it in Settings > Windows. The next session lists the windows in recency order.
8. Secure Event Input: turn on Terminal's Shell > Secure Keyboard Entry and focus another app. Hold Option and press
   Tab: the switcher should appear. Release Option: the selected window should come forward. Then hold Option, drag a
   row to another slot, and release the mouse: the row should move.

## Known limits

- **Spaces:** only windows on the current Space are listed (on screen now). Windows on other Spaces are not
  listed, and switching to them is not supported.
- **Full-screen windows:** not covered yet; they may be missing or not raised reliably.
- **Several displays:** by default only the screen under the pointer is listed. Settings > Screens > All screens
  lists every display; a window is listed under the display that holds its center. Other displays are not tested
  beyond the fake two-screen render.
- **Secure Event Input:** while another app holds it, the event tap gets no key presses. Option+Tab then runs
  on the Carbon hotkey fallback described under Triggers, which was tested once with a test process holding the lock (opening and
  closing only, with synthetic key presses). If that fallback fails, the menu item and Option+Shift+V still open the switcher, and the Diagnostics
  lines show which path is down.
- **Option+Backspace swallowed during a hold session:** while a hold session runs, Backspace (close), Shift+Backspace
  (quit app) are taken by the switcher, with or without Option. Option+Backspace therefore does not
  reach the app underneath until the session ends.
- **Hotkey autorepeat:** the Carbon hotkey is assumed to fire once per key press, not on autorepeat. If it
  repeats, holding Tab under Secure Event Input would move the selection too fast. Not verified.
- **Private API:** window matching uses `_AXUIElementGetWindow`, a private Accessibility function, to tie an
  Accessibility window to its window number. Apple can change or remove it. Everything else is public API
  (see [docs/decisions/0001-public-apis-only.md](docs/decisions/0001-public-apis-only.md)).
- **Raising:** uses public Accessibility calls only. Some apps ignore AXRaise.

## Debugging

`MacWindowHopper switch` opens the switcher in the running app and exits, for Shortcuts (`Run Shell Script`),
scripts and other launchers. It needs no Accessibility permission. If no copy of the app is running, it opens
`macwindowhopper://switch`, which launches the app; open or install the app once so macOS knows the scheme. To call
it as `macwindowhopper switch` from `PATH`, link the app binary there:

```sh
mkdir -p ~/.local/bin
ln -s /Applications/MacWindowHopper.app/Contents/MacOS/MacWindowHopper ~/.local/bin/macwindowhopper
```

`MacWindowHopper --list` prints the windows the switcher would list for the screen under the pointer, then
exits. It shows no UI and changes nothing. Run it from the build output:

```sh
.build/release/MacWindowHopper --list          # the windows the switcher would list
.build/release/MacWindowHopper --list --all    # every window Accessibility returned, with the reason for each rejected one
.build/release/MacWindowHopper --list --screens all   # list every screen (--screens current is the default)
```

Each line names its window's screen (`screen 1`, `screen 2`, ...; `screen none` when the window is on no screen).

`MacWindowHopper --render-demo <output.png> [--dark|--light] [--screens all|current] [--short-titles] [--preset <name>] [--hide <parts>] [--selected <n>] [--rows <n>] [--view cards|list]`
draws the Hop Hints panel with fake windows into a 2x PNG, so the design can be reviewed without a real desktop. It reads
no windows and takes no screenshot. `--screens all` draws rows from two fake screens with their screen chips. `--short-titles`
draws three short titles, so the panel is at its 420 pt minimum width (use it to check the footer fits).
`--hide` switches parts off, the same parts as the Show settings: a comma list of `header`, `hints`, `icon`, `appname`,
`glyph`, `chip` and `footer`. The title is always drawn. For example `--render-demo out.png --hide header,hints,icon,appname,glyph,chip,footer`
draws the title only. `--view cards` draws the card grid; without it the list is drawn.
`--selected <n>` puts the selection on row n (0-based; the default is 1, as before). `--rows <n>` draws the first n fake
rows (the default is every row: 8 on one screen, 7 with `--screens all`). Both are clamped rather than refused: the
selection stays on a drawn row, and `--rows` stays between 1 and 8. A value that is not a whole number prints the usage and exits 2.

`scripts/export-demo-frames.sh <out-dir>` builds the binary into `.build-check` and writes the frames for the demo video
into `<out-dir>`: the panel with the selection on rows 0 to 3 (`panel-dark-sel0.png` to `panel-dark-sel3.png`, 6 rows), 3 rows,
one file per preset, the minimal and glyph-off panels, the Look section, the two Diagnostics renders and the report. All
of it is fake data. The panel PNGs are transparent outside the rounded panel and its shadow; the Settings, Diagnostics and
report PNGs have an opaque background. The directory is created. A path inside this repository is refused unless it is
under `/tmp` or `--force` is given.

`MacWindowHopper --diagnose` prints the Diagnostics findings and the one-line context for the process that runs it,
then exits 0. It checks Accessibility, Secure Event Input (and who holds it), the windows the switcher would list, and
the app and macOS versions. It prints no window titles. The event tap and the hotkeys run only inside the app, so
this command reports them as not running; read them from the Diagnostics window. Without Accessibility for the
process that runs it, the command prints the same one line as `--list` and exits 1.

```sh
.build/release/MacWindowHopper --diagnose
```

`MacWindowHopper --render-demo-diagnostics <output.png> [--secure-input]` draws the Diagnostics window with fixed
values into a 2x PNG. The default is a healthy Mac. `--secure-input` shows Secure Event Input held by Terminal, with
the hotkey fallback seen three times.

Each line of `--all` starts with `LISTED` or `REJECTED <reason>`. The reason is the first rule that dropped the
window: `own-window`, `system-app`, `excluded-app`, `minimized`, `app-hidden`, `not-on-screen-now`,
`fullscreen` (only when full-screen windows are turned off), `wrong-screen`, `layer`, `alpha` or `too-small`. The command needs Accessibility for the app that runs it (for
example Terminal). Without it, the command prints one line and exits 1. Window titles are printed as they are;
redact them before you share the output.

`MacWindowHopper --render-icon <output.png>` draws the 1024 x 1024 app icon. `scripts/make-icon.sh` uses it to rebuild
`Resources/AppIcon.icns`.

## Screenshots

Made with fake data by `scripts/capture-demo-screenshots.sh`; nothing here is a capture of a real desktop.

| Hop Hints, dark | Hop Hints, light |
| --- | --- |
| ![Hop Hints, dark](assets/screenshots/hop-hints-dark.png) | ![Hop Hints, light](assets/screenshots/hop-hints-light.png) |

| Settings, dark | Settings, light |
| --- | --- |
| ![Settings, dark](assets/screenshots/settings-dark.png) | ![Settings, light](assets/screenshots/settings-light.png) |

| Look section, dark | Look section, light |
| --- | --- |
| ![Look section, dark](assets/screenshots/look-dark.png) | ![Look section, light](assets/screenshots/look-light.png) |

| Diagnostics, healthy | Diagnostics, Secure Event Input |
| --- | --- |
| ![Diagnostics, healthy](assets/screenshots/diagnostics.png) | ![Diagnostics, Secure Event Input](assets/screenshots/diagnostics-secure-input.png) |

| Every part off except the title, dark |
| --- |
| ![Title only, dark](assets/screenshots/trim-minimal.png) |

## Build and check

```sh
scripts/check.sh                                       # the one check: build with warnings as errors, tests, static rules
scripts/build-app.sh                                   # build/MacWindowHopper.app (does not launch it)
scripts/make-dmg.sh                                    # build/MacWindowHopper-<version>.dmg and its .sha256
```

`scripts/build-app.sh` writes only `.build/` and `build/MacWindowHopper.app`. It reads the version from the `VERSION`
file, sets the build number to the git commit count (1 without git), copies `Resources/AppIcon.icns` into the bundle,
and signs the app ad hoc with the identifier `com.jovylle.macwindowhopper`.

Contributors: see [CONTRIBUTING.md](CONTRIBUTING.md). Release steps: [docs/RELEASING.md](docs/RELEASING.md). How the code
is organized: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Privacy: [docs/PRIVACY.md](docs/PRIVACY.md). Security
reports: [SECURITY.md](SECURITY.md).

## Layout

- `Sources/MacWindowHopperCore/`: pure logic, unit tested (`Tests/MacWindowHopperCoreTests/`).
- `Sources/MacWindowHopper/`: the app (AppKit, Accessibility, Carbon hotkey, event tap).
- `scripts/`: check, test, bundle, DMG, icon and screenshot scripts.
- `docs/`: architecture, release steps, privacy, decision records.

## License

MIT. See [LICENSE](LICENSE).
