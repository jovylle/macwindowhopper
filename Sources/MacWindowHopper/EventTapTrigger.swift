// EventTapTrigger.swift
// The hold-to-switch trigger: a session event tap that sees Option+Tab presses and Option release, and
// swallows the keys it uses while a switcher session is running. A 2 s health check rebuilds the tap if
// macOS turned it off.
//
// Gotchas:
// - macOS disables a tap that is slow or that the user input blocks. The callback re-enables it on
//   tapDisabledByTimeout / tapDisabledByUserInput, and the health check rebuilds it when it is dead.
// - The tap runs on the main run loop, so the callback must stay quick. Window listing happens inside
//   the first Tab; a slow Accessibility app can delay it (the messaging timeout bounds this).
// - Option release is read from flagsChanged. Without it a hold session would never end, so it is the
//   one event this trigger cannot skip.
// - Autorepeat Tab presses are swallowed and ignored, so holding Tab does not spin the selection.
// - Option+letter is a Hop Hints jump only while a hold session runs, Hint letters are on, and the letter is a listed
//   row's hint. Any other Option+letter passes through unchanged, so it still types into the app underneath.
// - Backspace (close) and Shift+Backspace (quit app) are session keys like the arrows, so during a hold session
//   they are swallowed. Option+Backspace is therefore swallowed too while a hold session runs.
// - Up and Down are not swallowed during a hold session: they belong to the app underneath until the panel has the
//   keyboard (a sticky session). The panel handles them once it is sticky.
// - The hold key is the Settings choice (Option or Control). `holdModifier` is set by AppDelegate. A key press
//   counts as a hold press only when the hold key is down and Command and the other hold key are not.
// - Needs Accessibility. Without it the tap cannot be created; the health check retries every 2 s, so a
//   later grant is picked up without a restart.
// - Under Secure Event Input this tap gets no keyDown events, and Option+Tab then comes from the Carbon hotkey
//   in HotKeyTrigger. Option release is also polled by SwitcherController. Either path may report the same
//   press or release; the controller drops the duplicate.
// - During a Diagnostics shortcut check (TriggerStats.isChecking) each Option+Tab keyDown is counted as "seen by key
//   listener", autorepeats included. It is still swallowed, and SwitcherController does not open the switcher.
// - Start, rebuilds, creation failures (logged once per distinct reason) and disabled events go to the trigger log,
//   as does each non-repeat Option+Tab press it sees.

import AppKit
import MacWindowHopperCore

/// What the hold trigger drives. SwitcherController implements it.
protocol HoldInput: AnyObject {
    /// True while a hold session (Option+Tab) is pending or showing. Only then are keys swallowed.
    var isHoldSessionActive: Bool { get }
    /// True while a hold session shows the card view: Up and Down are then captured, like Left and Right.
    var capturesVerticalArrows: Bool { get }
    func holdTab(shift: Bool)
    func holdCommand(_ command: SwitcherCommand)
    /// Option+letter during a hold session. Returns true when the letter is a listed row's hint (the key is then
    /// swallowed); false lets the key pass to the app.
    func holdHint(_ letter: Character) -> Bool
    func optionReleased()
}

final class EventTapTrigger {
    /// Called after every health check, so the menu bar status stays current.
    var onChange: (() -> Void)?
    /// Why the tap is not running, or nil when it is running.
    private(set) var lastFailure: String?
    /// The key that starts and holds a session (Settings). Read on every event.
    var holdModifier: AppSettings.HoldModifier = .option

    private weak var input: HoldInput?
    private let stats: TriggerStats
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var healthTimer: Timer?
    /// The last tap creation failure written to the trigger log, so a 2 s retry loop logs it once.
    private var lastLoggedFailure: String?

    init(input: HoldInput, stats: TriggerStats) {
        self.input = input
        self.stats = stats
    }

    var isActive: Bool {
        guard let tap else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    /// Creates the tap and starts the 2 s health check.
    func start() {
        rebuild()
        healthTimer?.invalidate()
        healthTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.checkHealth()
        }
    }

    /// Recreates the tap from scratch. Used after sleep, display changes, and by the menu's re-arm item.
    @discardableResult
    func rebuild() -> Bool {
        let wasRunning = tap != nil
        teardown()
        let mask: CGEventMask =
            (1 << CGEventMask(CGEventType.keyDown.rawValue)) | (1 << CGEventMask(CGEventType.flagsChanged.rawValue))
        guard let created = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: EventTapTrigger.callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            lastFailure = AXIsProcessTrusted() ? "macOS did not create the event tap" : "Accessibility not granted"
            if lastLoggedFailure != lastFailure {
                lastLoggedFailure = lastFailure
                TriggerLog.record("event tap error", lastFailure)
            }
            return false
        }
        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        tap = created
        source = runLoopSource
        lastFailure = nil
        if lastLoggedFailure != nil {
            TriggerLog.record("event tap", "recovered")
        } else {
            TriggerLog.record("event tap", wasRunning ? "rebuilt" : "started")
        }
        lastLoggedFailure = nil
        return true
    }

    private func checkHealth() {
        if !isActive {
            rebuild()
        }
        onChange?()
    }

    private func teardown() {
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let tap {
            CFMachPortInvalidate(tap)
        }
        source = nil
        tap = nil
    }

    private static let callback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else { return Unmanaged.passUnretained(event) }
        let trigger = Unmanaged<EventTapTrigger>.fromOpaque(userInfo).takeUnretainedValue()
        return trigger.handle(type: type, event: event)
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout:
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            TriggerLog.record("event tap disabled", "by timeout; re-enabled")
            return Unmanaged.passUnretained(event)
        case .tapDisabledByUserInput:
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            TriggerLog.record("event tap disabled", "by user input; re-enabled")
            return Unmanaged.passUnretained(event)
        case .keyDown:
            return handleKeyDown(event)
        case .flagsChanged:
            if input?.isHoldSessionActive == true, !event.flags.contains(holdModifier.eventFlag) {
                input?.optionReleased()
            }
            return Unmanaged.passUnretained(event)
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func handleKeyDown(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let keyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        let holdOnly = flags.contains(holdModifier.eventFlag)
            && !flags.contains(.maskCommand)
            && !flags.contains(holdModifier.otherEventFlag)

        if keyCode == SwitcherKey.tab && holdOnly {
            stats.recordKeyListenerTab()
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            if !isRepeat {
                let shifted = flags.contains(.maskShift)
                TriggerLog.record("event tap trigger", holdModifier.displayName + (shifted ? "+Shift+Tab" : "+Tab"))
                input?.holdTab(shift: shifted)
            }
            return nil
        }
        if input?.isHoldSessionActive == true,
           !SwitcherKey.isVerticalArrow(keyCode) || input?.capturesVerticalArrows == true,
           let command = SwitcherKey.command(keyCode: keyCode, shift: flags.contains(.maskShift)) {
            input?.holdCommand(command)
            return nil
        }
        // Option+letter during a hold session jumps to that row's Hop Hints letter, when the row exists.
        if input?.isHoldSessionActive == true, holdOnly,
           let letter = HintAssigner.letter(forKeyCode: keyCode),
           input?.holdHint(letter) == true {
            return nil
        }
        return Unmanaged.passUnretained(event)
    }
}
