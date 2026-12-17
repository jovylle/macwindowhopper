# Architecture

MacWindowHopper is two Swift targets in one package, with no dependencies.

| Target | Path | What it holds |
| --- | --- | --- |
| `MacWindowHopperCore` | `Sources/MacWindowHopperCore/` | Pure logic: filter rules, MRU order, selection, hint letters, panel layout (which parts show, panel height), coordinates, diagnostics text, report building. No AppKit, ApplicationServices, SwiftUI, Carbon or IOKit. |
| `MacWindowHopper` | `Sources/MacWindowHopper/` | The app: the event tap, Carbon hotkeys, Accessibility, the panel, Settings, Diagnostics, Report, the menu bar item and the console commands. |
| tests | `Tests/MacWindowHopperCoreTests/` | Swift Testing tests for Core. The app target has no unit tests; its behavior is checked by hand (see the manual test in the README). |

The split is the main rule. Anything that can be decided from plain values lives in Core, is unit tested, and is
called by the app. The app converts AppKit and Accessibility values into Core values, calls Core, and performs the
result.

## Session flow

Every way of opening the switcher ends in one session owned by `SwitcherController`:

```
trigger  ->  controller  ->  provider  ->  filter  ->  panel  ->  raiser
```

1. **Trigger.** One of: the event tap (`EventTapTrigger`, Option+Tab), a Carbon hotkey (`HotKeyTrigger`,
   Option+Shift+V and the Option+Tab fallback), the menu item (`StatusMenu`), the URL scheme (`AppDelegate`), or
   `MacWindowHopper switch` (`SwitchCommand`: a distributed notification to the running app, or the URL link when
   none is running).
2. **Controller.** `SwitcherController` starts one session. It copies the settings once, so a change applies to the
   next session. A hold session (Option held) shows the panel only after the quick-press delay. A sticky session
   (menu, Option+Shift+V, URL) takes the keyboard.
3. **Provider.** `WindowProvider` reads the windows through the Accessibility API, and reads CGWindowList once per
   snapshot for each window's layer, alpha and on-screen state. It matches the two by window number. The window
   number comes from the private `_AXUIElementGetWindow` symbol.
4. **Filter.** `WindowFilter` (Core) decides which windows are listed, and gives the first reason for each one that is
   dropped. The same function produces the list and the `--list --all` reasons, so they cannot disagree.
5. **Order and selection.** `MRUOrdering`, `AppGrouping`, `HintAssigner`, `SwitcherSelection` and `ListViewport` (all
   Core) order the list, assign hint letters, move the selection and keep it in view. The custom order (ADR 0005)
   keeps each window in a fixed slot. `WindowArrangement` (Core) matches the listed windows to the stored slots, places
   new windows at the bottom and moves a row to another slot. `ArrangedCycle` (Core) turns the recency order into the
   Option+Tab cycle, as row indexes, so Option+Tab goes by recency while the rows stay put. `ArrangementStore`
   (UserDefaults) keeps the slots.
6. **Panel.** `SwitcherPanel` is a borderless, non-activating floating panel on one screen. `HopHintsView` draws the
   Hop Hints rows. In the custom order a row can be dragged to another visible row: `HopRowView` tracks the press and
   the drag, `HopPanelView` turns the release into a row with `ReorderDrop` (Core), and `SwitcherController.moveRow`
   changes the slots the same way Shift+Up and Shift+Down do. `WindowGlyph` (Core) gives the geometry of the position
   glyph. The default view is a card grid (Settings > Look > View): `HopCardView` draws one card, `CardGrid` (Core) gives
   the columns, arrow navigation, visible grid rows, drop target and panel size, and `HopTileView` is the shared base
   of cards and rows (mouse, selection). The list is the other view.
7. **Raiser.** `WindowRaiser` sets `AXFrontmost` on the app, un-minimizes the window if needed, raises it with
   `AXRaise`, and activates the app. The order matters, and it is commented in the file.

## The two key paths

- **Event tap (normal path).** `EventTapTrigger` runs a session event tap on the main run loop. It sees Option+Tab,
  the other session keys and the Option release, and swallows the keys it uses during a hold session. A 2 s health
  check rebuilds the tap when macOS turned it off.
- **Secure Event Input fallback.** While another app holds Secure Event Input, the event tap gets no keys. Then
  Carbon hotkeys carry the same commands: Option+Tab and Option+Shift+Tab start a hold session, and the session keys
  (Option+Esc, Return, Left, Right, `` ` ``, Backspace, Shift+Backspace) are registered only while a hold session
  runs. A 60 Hz poll of Option ends the session when Option is released. `PressDeduper` (Core) drops a second Tab
  press within 60 ms when both paths report the same press. `SecureInput` only reads the state and its holder.
- **Diagnostics** reads both paths: the event tap's state, the hotkey registration status, and `TriggerStats`
  counts for the shortcut check. `DiagnosticsSnapshot`, `DiagnosticsVerdict` and `DiagnosticsSummary` (Core) turn the
  snapshot into findings and text.
- **Trigger log.** `TriggerLog` (app) appends trigger events and errors to the local
  `~/Library/Logs/MacWindowHopper/trigger.log` on a background queue; nothing reads it from the network.
  `TriggerLogFile` (Core) formats each line and trims the file to its newest lines, and is unit tested.

## Filter rules and RejectionReason

`WindowFilter.rejection` checks the rules in this order. The first one that matches is the reason:

| Order | Rule | RejectionReason raw value |
| --- | --- | --- |
| 1 | Our own window | `own-window` |
| 2 | System owner (WindowManager, Dock, Control Center) | `system-app` |
| 3 | App in Settings > Excluded apps | `excluded-app` |
| 4 | Minimized (unless Include minimized windows is on) | `minimized` |
| 5 | Hidden app (unless Include windows of hidden apps is on) | `app-hidden` |
| 6 | Not on screen now (unless one of the two options above includes it) | `not-on-screen-now` |
| 7 | Full-screen (only when Include full-screen windows is off) | `fullscreen` |
| 8 | Window center on no screen, or (Screens = This screen) not on the pointer's screen | `wrong-screen` |
| 9 | CG layer other than 0 | `layer` |
| 10 | Alpha 0.01 or lower | `alpha` |
| 11 | Smaller than 40 pt on either side | `too-small` |

Identity comes first, then state, then geometry. Only the reason changes with the order; the set of listed windows does
not. System windows are dropped silently: they never decide whether the switcher shows.

## Settings

- `AppSettings` (Core) is the one value type for the user's choices. `WindowFilterOptions` (Core) is built from it.
  Add a new option as a field there.
- `Settings.swift` (app) holds every `UserDefaults` key (all prefixed `mwh.`) in `SettingsKey`, and `SettingsStore` is
  the one place that reads and writes them. Launch at login is read from `SMAppService`, not from UserDefaults.
- `SettingsView` and `SettingsWindow` are SwiftUI in an NSWindow. The render demo passes no store, so it never reads the
  real preferences.

## Diagnostics

`DiagnosticsCollector` (app) reads the live state and fills a `DiagnosticsSnapshot` (Core). The Diagnostics window,
the menu lines, the `--diagnose` command and the Report a problem context line all read that snapshot, so they show the
same facts. `DiagnosticsCollector` is the only place that maps Carbon status codes to `HotkeyState`; Core never sees a
Carbon constant.

## Report a problem

`ReportWindow` and `ReportModel` (app) hold the form. `ReportBuilder`, `ReportPayload`, `ReportRequest` and
`ReportResponse` (Core) build the JSON, check the endpoint, and read the status code. `ReportSender` (app) is the only
code that opens a connection for a report, and it runs only after Send is pressed. The endpoint and key come from
`ReportConfig`, read from Info.plist. See [PRIVACY.md](PRIVACY.md) for what a report contains.

## Console commands

`main.swift` checks the console flags before `NSApplication` starts, so they never create UI or triggers:

- `switch` (`SwitchCommand`) opens the switcher in the running app, or launches it with `macwindowhopper://switch`
- `--list`, `--list --all`, `--list --screens all` (`ListCommand`)
- `--diagnose` (`DiagnoseCommand`)
- `--render-demo`, `--render-demo-settings`, `--render-demo-diagnostics`, `--render-demo-report` (demo renders with fake data)
- `--render-icon` (`IconRender`), used by `scripts/make-icon.sh`

## Other folders

- `site/`: the static landing page (`index.html`, `assets/`). It has no build step and no scripts. `.github/workflows/pages.yml` publishes it, and `scripts/check-site.sh` checks it.

## Where things run

- The event tap, Carbon hotkeys, panel and Accessibility calls run on the main thread. The tap callback must stay quick,
  so a slow Accessibility app can delay the first Tab. Every AX element has a 0.2 s messaging timeout.
