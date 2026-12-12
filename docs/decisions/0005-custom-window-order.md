# 0005. Custom window order: fixed slots, recency for Option+Tab

## Status

Accepted with the PR that adds the custom window order (branch `feat/custom-window-order`, into `develop`).

## Context

The owner wants to arrange the windows in the switcher by hand and keep that layout. Recency order (MRUOrdering) moves
windows on every switch, so the owner cannot learn where a window sits. Option+Tab must still go to the most recent
window next, so that behavior stays. The panel shows the fixed layout; Option+Tab cycles by recency and lands on each
window's fixed slot.

## Decision

### Setting and default

- `AppSettings.WindowOrder` gets a third case, `custom` (raw value `"custom"`). The Order picker in Settings > Windows
  shows it as "Custom". The default stays `recentlyUsed`, so nothing changes for existing users.
- Under `custom`, the rows are shown in slot order. Hop Hints letters follow the slots (row N has letter N), so a
  window keeps its letter as well as its place.
- Settings > Windows shows a "Reset arrangement" button while the order is `custom`. It clears the stored slots.

### Storage

- The arrangement is state, not a setting, so it is not a field of `AppSettings`. It is a Core struct,
  `WindowArrangement`: an ordered list of entries, each `{ app, title }`. `app` is the bundle identifier, or the app
  name when there is none. `title` is the window title when the entry was last seen.
- The app keeps it as JSON under the UserDefaults key `mwh.customArrangement` (`ArrangementStore`, in `Settings.swift`).
  A value that does not decode reads as an empty arrangement. The key is never renamed once shipped.
- The arrangement is read once, at launch (`ArrangementStore.init`). Sessions use the copy in memory. It is written only
  when its value changes: a move, a new window placed, or a trim to the cap. Reset clears it.

### Matching windows to slots

Each listing matches the listed windows (after the window filter) to the stored entries, in recency order:

1. Exact match: the first unclaimed entry with the same app and title.
2. App match: the first unclaimed entry with the same app. This keeps a window's slot when its title changes (a browser
   tab switch, a document title).
3. No match: the window is new. It is placed at the bottom, after every matched window, in recency order.

Entries for windows that are not listed right now (closed, minimized and filtered out, another screen) stay in the
arrangement. Their place is kept, so a window that comes back returns to its old slot. The arrangement keeps at most
100 entries. When it is full, unlisted entries are dropped first, starting at the top of the slot list. Entries have no
timestamp, so age is not used. Listed entries are dropped from the bottom only when the listed windows alone exceed
100. Those windows then have no slot.

### Reordering in the panel

- Drag: press a row and drag it onto another visible row; release to move it there. A press without a drag still
  commits the row, as before. Only the visible page (up to 9 rows) takes a drag.
- Keyboard: Shift+Up and Shift+Down move the selected window one slot up or down. These work in a sticky session only
  (the panel holds the keyboard). Outside `custom`, Shift+Up and Shift+Down keep their old meaning (previous and next).
- A move changes the stored slots at the same positions: the window goes to its new slot, and the entries of windows
  that are not listed stay where they were.

### Option+Tab and recency

- The row order is the slot order. The cycle order is the recency order of the same windows, expressed as row indexes.
- Opening, Tab, Shift+Tab, arrows, and the quick press all move through the cycle. The highlight jumps to the row of
  the window in that position. The opening index is still 1 (the previous window).
- The MRU list is updated the same way it is today, on activation and on raise. Moving a window in the panel does not
  change recency.
- With any order other than `custom`, the row order and the cycle order are the same list, so the behavior is the
  same as before.

### Secure Event Input

- The Carbon hotkey path that starts a session under Secure Event Input is unchanged. Opening a session, cycling, and
  the Option release poll do not change.
- The new move keys need no Carbon registration. They are read by the panel itself, which is our own window, so
  Secure Event Input does not block them in a sticky session. Hold sessions never take the keyboard, so Shift+arrows
  pass through to the app underneath, as Up and Down already do.
- Drag uses the mouse on our own panel and is not affected.
- Not verified on a Mac with Secure Event Input on. The manual test list in the README covers it.

### Core versus app

Pure logic (Core, with Swift Testing tests):

- `WindowArrangement`: matching, placing new windows, the 100-entry cap, moving a row inside the stored slots.
- `ArrangedCycle`: maps the recency order of window IDs to row indexes.
- `ReorderDrop`: maps a pointer position on the visible page to a target row.
- `SwitcherKey`: Shift+Up and Shift+Down map to `.moveUp` and `.moveDown`.
- `AppSettings.WindowOrder.custom`: raw value, decoding, and the default.

App (no unit tests, checked by hand):

- `ArrangementStore` (UserDefaults), `SwitcherController` (builds the rows and the cycle, handles the move commands,
  persists the arrangement), `HopRowView` and `HopPanelView` (drag), `SettingsView` (picker and reset button).

## Consequences

- Existing users see no change until they pick Custom.
- The app-match rule can give a new window the old slot of a window of the same app that has gone. This is the cost of
  tracking tabs and titles. It is listed as an open question.
- A window that is listed only on another screen keeps its slot even when it is out of the current list.
- Drag works only on the visible page. Keyboard moves work across all rows.
- A drag onto a row that has no stored slot (only possible when more than 100 windows are listed) does nothing and
  shows no message.
- The arrangement is per machine (UserDefaults), not synced.
- Built code differs from the text above in these details. The decisions are unchanged.
  - Commit timing: in the custom order a row commits on mouse release, not on mouse down, so a drag can start. The other
    orders still commit on mouse down.
  - A drag selects the moved window, as the keyboard move does. A drop commits nothing.
  - A drag in a hold session does not end the session. If Option is released during the drag, the session commits as
    usual, and a drop after that does nothing.
  - A drop uses only the pointer's height. Any x position on the visible page moves the row.

## Open questions

- Should a window that closes and reopens with the same title return to its old slot (this design: yes), or go to the
  bottom as a new window?
- Is the app-match rule (step 2) right, or should a title change always make a new window?
- Should Reset also be offered in the panel?
