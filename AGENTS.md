# AGENTS.md

MacWindowHopper: a macOS 13+ menu bar window switcher (Swift package, no dependencies). Hold Option and press
Tab to list windows on the current screen; release Option to raise the selected one. Ask before commits,
pushes, releases, or anything outside the task.

## Before you finish any change

Run the checks and make them pass with zero warnings:

```sh
swift build -c release -Xswiftc -warnings-as-errors
scripts/test.sh
```

## Folder map

- `Sources/MacWindowHopperCore/`: pure logic (window filter, MRU order, selection, key mapping, coordinate
  conversion). No AppKit, no ApplicationServices. Unit tested.
- `Sources/MacWindowHopper/`: the app. `AppInfo.swift` holds the name, bundle id, URL scheme and tagline.
  `EventTapTrigger` (Option+Tab), `HotKeyTrigger` (Option+Shift+V), `StatusMenu` (menu bar item),
  `SwitcherController` (one session), `SwitcherPanel` (UI), `WindowProvider` (AX listing), `WindowRaiser`.
- `Tests/MacWindowHopperCoreTests/`: Swift Testing tests for Core.
- `scripts/test.sh`: runs the tests (passes Swift Testing paths for Command Line Tools).
- `scripts/build-app.sh`: builds `build/MacWindowHopper.app`, ad hoc signed.

## Commands

```sh
swift build -c release -Xswiftc -warnings-as-errors   # the build check
scripts/test.sh                                        # unit tests
scripts/build-app.sh                                   # build/MacWindowHopper.app (does not launch it)
codesign -dv build/MacWindowHopper.app                 # shows the identifier
```

## Conventions

- New pure logic goes in Core with tests. App code stays thin around AppKit, AX and the event tap.
- Every Swift file starts with a header comment: what it does, then "Gotchas:". Keep it current.
- Swift 5 language mode on purpose (see `Package.swift`). Zero warnings.
- Settings are a Core struct (`WindowFilterOptions`); add fields there, not new functions.

## DO NOT

- Add a dependency (Swift package, brew formula, npm package) without asking.
- Import AppKit, ApplicationServices or Cocoa in `Sources/MacWindowHopperCore/`.
- Add `try!`, `as!`, force unwraps, `@unchecked Sendable` or lint suppressions. Use guards and type checks.
- Sort windows by CG z-order. It changes on every click; recency lives in `MRUOrdering`.
- Let system windows (WindowManager, Dock) decide whether the switcher shows. Filter them out silently.
- Weaken a check or a test to get to green. Fix the code.
- Commit or push without being asked.
- Quit or restart a running MacWindowHopper, or change macOS system settings.
