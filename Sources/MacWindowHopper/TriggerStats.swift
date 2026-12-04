// TriggerStats.swift
// Counts the Option+Tab presses that the two triggers see during a shortcut check in the Diagnostics window: the
// event tap (the key listener) and the Carbon hotkey (the fallback under Secure Event Input). Outside a check nothing
// is counted, and Option+Tab works as before.
//
// Gotchas:
// - Counting happens only while isChecking is true: the Diagnostics window is open and its "Test Option+Tab" box is
//   on. SwitcherController reads the same flag and, while it is set, Option+Tab only counts and does not open the
//   switcher. Option+Shift+V still opens it.
// - The window turns isChecking off when it closes, so a closed window never leaves Option+Tab swallowed.
// - Counts live in memory only. They are not saved, and they start again at zero when the app quits.
// - The triggers call these on the main thread: the event tap runs on the main run loop and Carbon hotkeys are
//   delivered there too. The published values are read by SwiftUI on the same thread.

import Combine
import Foundation

final class TriggerStats: ObservableObject {
    /// Option+Tab presses seen by the event tap during checks, and when the last one was seen.
    @Published private(set) var keyListenerCount: Int
    @Published private(set) var keyListenerLastSeen: Date?
    /// Option+Tab presses seen by the Carbon hotkey during checks, and when the last one was seen.
    @Published private(set) var hotkeyCount: Int
    @Published private(set) var hotkeyLastSeen: Date?
    /// True while the Diagnostics shortcut check runs. Both triggers and the switcher read it.
    @Published private(set) var isChecking: Bool

    init(keyListenerCount: Int = 0, hotkeyCount: Int = 0, isChecking: Bool = false) {
        self.keyListenerCount = keyListenerCount
        self.hotkeyCount = hotkeyCount
        self.isChecking = isChecking
    }

    func setChecking(_ checking: Bool) {
        isChecking = checking
    }

    /// Called by the event tap for each Option+Tab keyDown it sees. Counts only during a check.
    func recordKeyListenerTab() {
        guard isChecking else { return }
        keyListenerCount += 1
        keyListenerLastSeen = Date()
    }

    /// Called by the Carbon hotkey for each Option+Tab press it sees. Counts only during a check.
    func recordHotkeyTab() {
        guard isChecking else { return }
        hotkeyCount += 1
        hotkeyLastSeen = Date()
    }

    /// The Reset button: both counts and their last-seen times go back to nothing. The check itself keeps running.
    func reset() {
        keyListenerCount = 0
        keyListenerLastSeen = nil
        hotkeyCount = 0
        hotkeyLastSeen = nil
    }
}
