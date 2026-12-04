# 0002. Carbon hotkey fallback under Secure Event Input

## Context

While another app holds Secure Event Input (Terminal's Secure Keyboard Entry, a password field), macOS hides key presses
from event taps. The event tap is the only way the switcher sees Option+Tab in its hold session. Without a fallback,
Option+Tab does nothing in that state, and the app says nothing about why.

## Decision

Register Carbon hotkeys (`RegisterEventHotKey`) for Option+Tab and Option+Shift+Tab at launch, and for the session keys
(Option+Esc, Return, Left, Right, `` ` ``, `/`, Backspace, Shift+Backspace) while a hold session runs. Poll the Option key
at 60 Hz to end the hold session on release, because the tap's release event may be hidden too. Drop a second Tab
press within 60 ms when both paths report it (`PressDeduper`, Core). Report the fallback's state in Diagnostics
(`active`, `taken by another app`, or `not registered (error N)`).

Carbon hotkeys need no Accessibility permission to register. Listing and raising still need it.

## Consequences

- Option+Tab keeps working under Secure Event Input, if the Carbon path is delivered in that state. This is designed
  but not verified on a real Mac, so the README keeps a manual test for it.
- If another app already owns Option+Tab, the fallback cannot register. The menu and Diagnostics say so.
- Carbon is an old API. It is imported only by app-target files (hotkeys, status mapping, the menu and Secure Event
  Input reads), never by Core.
- The hotkey autorepeat assumption (one event per press) is not verified. The README lists it.
