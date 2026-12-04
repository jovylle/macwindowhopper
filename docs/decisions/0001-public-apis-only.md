# 0001. Public APIs only, with one private symbol

## Context

The switcher needs three things macOS does not offer as one public call: the list of windows with their titles and
positions, the window numbers that tie an Accessibility window to a CG window, and a way to raise a window. The
Accessibility API covers titles, positions and raising. The window number is only reachable through
`_AXUIElementGetWindow`, which is private. Private APIs can change in any macOS release.

## Decision

Use public APIs for everything except `_AXUIElementGetWindow`, which is declared with `@_silgen_name` in
`WindowProvider.swift`. Do not use other private symbols. Read the menu's Secure Event Input holder from the IORegistry
property `IOConsoleUsers` only as a diagnostic, and show "holder unknown" when it cannot be read.

## Consequences

- The app works without Screen Recording, because titles and positions come from Accessibility.
- If Apple removes `_AXUIElementGetWindow`, window listing stops working. The failure is visible: windows without a
  number are skipped, so the list empties and Diagnostics shows the problem. Replacing the symbol is a one-file change.
- Any new private symbol needs a new decision record and an entry in the README's Known limits.
- Raising uses public calls only, so some apps may ignore it. This is listed as a known limit.
