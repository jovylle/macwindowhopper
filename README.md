# MacWindowHopper

A macOS window switcher for the current screen. Hold Option and press Tab to see the windows on the display
under your pointer, press Tab to move through them, and release Option to bring the selected window forward.
It is a menu bar app with no Dock icon and no dependencies.

Status: first runnable version (MVP). Spaces, full-screen windows and settings are not done yet.

## Default behavior

- Lists only windows on the **current screen** (the display under the mouse pointer when the switcher opens).
- Skips **minimized** windows and windows of **hidden** apps (Cmd+H).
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

Keys while the switcher is open: Tab / Shift+Tab / ` / Left / Right move; Return switches; Esc cancels.
Clicking a tile switches to it.

## Build

Needs the Xcode Command Line Tools (Swift 5.9 or later) on macOS 13 or later.

```sh
swift build -c release -Xswiftc -warnings-as-errors   # build check
scripts/test.sh                                        # unit tests
scripts/build-app.sh                                   # build/MacWindowHopper.app
open build/MacWindowHopper.app                         # run it yourself
```

`build-app.sh` writes only `.build/` and `build/MacWindowHopper.app`. It signs the app ad hoc, with the
identifier `com.jovylle.macwindowhopper`.

## Permissions

1. **Accessibility** is needed for Option+Tab, the window list and raising windows. On launch the app asks
   for it. You can also open System Settings > Privacy & Security > Accessibility yourself, or use the menu
   item "Open Accessibility settings" (it only opens the pane).
2. Enable MacWindowHopper in that list.

Ad hoc signing gives each build a new code identity. After a rebuild, macOS may ignore the old grant: remove
MacWindowHopper from the Accessibility list, add it again, then choose "Re-arm triggers" in the menu.

Without Accessibility the menu item, Option+Shift+V and the URL scheme still open the switcher, but the
window list stays empty and says "Grant Accessibility to list windows". The menu bar icon shows a warning.

## Diagnostics

The menu shows:
- `Accessibility: granted / not granted`
- `Event tap: active / inactive (reason)`
- `Open shortcut (Option+Shift+V): registered / not registered`
- `Re-arm triggers`: rebuilds the Option+Tab event tap and re-registers the hotkey.

The event tap is checked every 2 seconds and rebuilt when macOS turned it off. It is also rebuilt after sleep
and after display changes.

## Known limits

- **Spaces:** only windows that Accessibility reports are listed. Windows on other Spaces are not covered.
- **Full-screen windows:** not covered yet; they may be missing or not raised reliably.
- **Several displays:** the screen is the one under the pointer. Windows on other displays are not listed.
- **Secure input:** while a password field or some terminals hold Secure Event Input, the Option+Tab tap
  cannot see keys. Use the menu item or Option+Shift+V then.
- **No settings window, no log file, no Trigger test screen yet.**
- Raising uses public Accessibility calls only. Some apps ignore AXRaise.

## Layout

- `Sources/MacWindowHopperCore/`: pure logic, unit tested (`Tests/MacWindowHopperCoreTests/`).
- `Sources/MacWindowHopper/`: the app (AppKit, Accessibility, Carbon hotkey, event tap).
- `scripts/`: test and bundle scripts.
