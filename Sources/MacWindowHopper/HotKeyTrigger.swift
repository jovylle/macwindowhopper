// HotKeyTrigger.swift
// Carbon RegisterEventHotKey keys, which need no Accessibility permission and no event tap. Two groups:
// - Always on: Option+Shift+V (opens the sticky switcher, always Option), and Hold+Tab / Hold+Shift+Tab, where
//   Hold is the Settings choice (Option by default, or Control). The Hold+Tab pair is the fallback for the event
//   tap, which sees no keys while Secure Event Input is on.
// - Session keys: Hold+Esc, Hold+Return, Hold+Left, Hold+Right, Hold+` , Hold+Backspace (close window) and
//   Hold+Shift+Backspace (quit app). Registered only while a hold session is pending or showing, and removed when it
//   ends. They carry the same commands as the tap.
//   Hop Hints add Hold+<letter> for the letters in use by the session's rows (setHoldKeysEnabled). The controller
//   passes no letters when Hint letters are off.
//
// Gotchas:
// - Changing the hold modifier (setHoldModifier) re-registers every key at once. Only a real change does it, so
//   launch does not register twice.
// - Control+Tab is also a tab-switching key in many apps. With Control as the hold key the fallback key is
//   Control+Tab, which those apps may still receive when no session runs. Not checked on the real machine.
// - Registration can fail when another app already owns the combination. The status is kept per key, so
//   the menu can say which one failed; the other triggers keep working.
// - One handler is installed for every key. It reads the hotkey id from the event and dispatches by it.
//   The handler is a C function pointer, so it reaches this object through its user data pointer.
// - register() (re-arm) unregisters everything and registers the always-on keys again. It brings the
//   session keys back only while a session is running (the last setHoldKeysEnabled call was true).
// - Carbon hotkeys are expected to keep working under Secure Event Input. That is not verified on the
//   real machine yet; see README "Known limits".
// - During a Diagnostics shortcut check (TriggerStats.isChecking) each Option+Tab press (plain or with Shift) is
//   counted as "seen by hotkey fallback". The press still runs the same path, which the switcher ignores during a check.
// - Each press handled here (Option+Shift+V and the fallback Hold+Tab) goes to the trigger log. register() logs
//   whether each always-on key registered, or why it failed (taken by another app, or the status code).

import AppKit
import Carbon
import MacWindowHopperCore

final class HotKeyTrigger {
    /// What a key press does.
    private enum Target {
        case openSticky
        case holdTab(shift: Bool)
        case holdCommand(SwitcherCommand)
    }

    private struct Binding {
        let id: UInt32
        let keyCode: UInt32
        let modifiers: UInt32
        let target: Target
    }

    private struct Registration {
        let target: Target
        var ref: EventHotKeyRef?
        /// The RegisterEventHotKey status (noErr when registered). Nil until an attempt is made.
        var status: OSStatus?
    }

    /// Four-character signature "MWHP" that identifies our hotkeys to the event system.
    private static let signature: OSType = 0x4D57_4850
    private static let stickyID: UInt32 = 1
    private static let holdTabID: UInt32 = 2
    private static let holdShiftTabID: UInt32 = 3
    private static let holdCommandBaseID: UInt32 = 10
    /// The session keys that carry a fixed command, in id order: key code and whether Shift is part of the key.
    /// Shift+Backspace is the quit key, so it is its own entry with the Shift modifier.
    private static let sessionCommandKeys: [(keyCode: UInt16, shift: Bool)] = [
        (SwitcherKey.escape, false),
        (SwitcherKey.returnKey, false),
        (SwitcherKey.leftArrow, false),
        (SwitcherKey.rightArrow, false),
        (SwitcherKey.grave, false),
        (SwitcherKey.backspace, false),
        (SwitcherKey.backspace, true),
    ]
    /// Hop Hints letters: 100 + the letter's row index (0..25).
    private static let hintLetterBaseID: UInt32 = 100
    /// Every id a hold session can register, so the session's keys can all be removed at its end.
    private static let allSessionIDs: [UInt32] =
        (0..<HotKeyTrigger.sessionCommandKeys.count).map { HotKeyTrigger.holdCommandBaseID + UInt32($0) }
        + (0..<26).map { HotKeyTrigger.hintLetterBaseID + UInt32($0) }

    private static let handler: EventHandlerUPP = { _, event, userData in
        guard let event, let userData else { return OSStatus(eventNotHandledErr) }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr, hotKeyID.signature == HotKeyTrigger.signature else {
            return OSStatus(eventNotHandledErr)
        }
        let trigger = Unmanaged<HotKeyTrigger>.fromOpaque(userData).takeUnretainedValue()
        trigger.press(id: hotKeyID.id)
        return noErr
    }

    private let onSticky: () -> Void
    private let onHoldTab: (Bool) -> Void
    private let onHoldCommand: (SwitcherCommand) -> Void
    private var handlerRef: EventHandlerRef?
    /// The status of the last InstallEventHandler attempt. Keys cannot work when it is not noErr.
    private var handlerStatus: OSStatus = noErr
    private var registrations: [UInt32: Registration] = [:]
    private var holdKeysWanted = false
    /// The Hop Hints letters the running hold session registers (empty when no session runs).
    private var holdLetters: [Character] = []
    /// The modifier for the hold keys (Settings). Option+Shift+V never uses it.
    private var holdModifier: AppSettings.HoldModifier = .option
    private let stats: TriggerStats

    init(
        onSticky: @escaping () -> Void,
        onHoldTab: @escaping (Bool) -> Void,
        onHoldCommand: @escaping (SwitcherCommand) -> Void,
        stats: TriggerStats
    ) {
        self.onSticky = onSticky
        self.onHoldTab = onHoldTab
        self.onHoldCommand = onHoldCommand
        self.stats = stats
    }

    /// Changes the hold modifier and registers the keys again. Does nothing when the value is unchanged.
    func setHoldModifier(_ modifier: AppSettings.HoldModifier) {
        guard modifier != holdModifier else { return }
        holdModifier = modifier
        register()
    }

    /// True when Option+Shift+V registered.
    var stickyRegistered: Bool {
        registrations[HotKeyTrigger.stickyID]?.status == noErr
    }

    /// The status of the Option+Tab registration, or nil when it was never attempted.
    var optionTabStatus: OSStatus? {
        registrations[HotKeyTrigger.holdTabID]?.status
    }

    /// The status of the Option+Shift+V registration, or nil when it was never attempted.
    var stickyStatus: OSStatus? {
        registrations[HotKeyTrigger.stickyID]?.status
    }

    /// Unregisters every key, then registers the always-on keys again (launch and re-arm).
    func register() {
        for id in Array(registrations.keys) {
            remove(id: id)
        }
        installHandlerIfNeeded()
        for binding in alwaysOnBindings() {
            add(binding)
        }
        if holdKeysWanted {
            for binding in sessionBindings(letters: holdLetters) {
                add(binding)
            }
        }
        if let status = stickyStatus {
            recordRegistration("Option+Shift+V", status: status)
        }
        if let status = optionTabStatus {
            recordRegistration("\(holdModifier.displayName)+Tab", status: status)
        }
    }

    private func recordRegistration(_ name: String, status: OSStatus) {
        if status == noErr {
            TriggerLog.record("hotkey registered", name)
        } else if status == OSStatus(eventHotKeyExistsErr) {
            TriggerLog.record("hotkey error", "\(name) is taken by another app")
        } else {
            TriggerLog.record("hotkey error", "\(name) failed (status \(status))")
        }
    }

    /// Registers the session keys while a hold session runs, and removes them all when it ends. `letters` are
    /// the Hop Hints letters of the session's rows; each gets an Option+letter key.
    func setHoldKeysEnabled(_ enabled: Bool, letters: [Character] = []) {
        holdKeysWanted = enabled
        holdLetters = enabled ? letters : []
        for id in HotKeyTrigger.allSessionIDs {
            remove(id: id)
        }
        guard enabled else { return }
        for binding in sessionBindings(letters: holdLetters) {
            add(binding)
        }
    }

    private func alwaysOnBindings() -> [Binding] {
        let hold = holdModifier.carbonModifier
        return [
            Binding(
                id: HotKeyTrigger.stickyID,
                keyCode: UInt32(kVK_ANSI_V),
                modifiers: UInt32(optionKey | shiftKey),
                target: .openSticky
            ),
            Binding(
                id: HotKeyTrigger.holdTabID,
                keyCode: UInt32(SwitcherKey.tab),
                modifiers: UInt32(hold),
                target: .holdTab(shift: false)
            ),
            Binding(
                id: HotKeyTrigger.holdShiftTabID,
                keyCode: UInt32(SwitcherKey.tab),
                modifiers: UInt32(hold | shiftKey),
                target: .holdTab(shift: true)
            )
        ]
    }

    /// Hold + Esc, Return, Left, Right, grave, Backspace and Shift+Backspace: the keys a hold session needs.
    /// Each maps to the command the event tap uses for the same key. Then Hold + each Hop Hints letter in `letters`.
    private func sessionBindings(letters: [Character]) -> [Binding] {
        let hold = holdModifier.carbonModifier
        var bindings: [Binding] = []
        for (offset, key) in HotKeyTrigger.sessionCommandKeys.enumerated() {
            guard let command = SwitcherKey.command(keyCode: key.keyCode, shift: key.shift) else { continue }
            bindings.append(Binding(
                id: HotKeyTrigger.holdCommandBaseID + UInt32(offset),
                keyCode: UInt32(key.keyCode),
                modifiers: UInt32(hold) | (key.shift ? UInt32(shiftKey) : 0),
                target: .holdCommand(command)
            ))
        }
        for letter in letters {
            guard let index = HintAssigner.index(forLetter: letter),
                  let keyCode = HintAssigner.keyCode(forLetter: letter) else { continue }
            bindings.append(Binding(
                id: HotKeyTrigger.hintLetterBaseID + UInt32(index),
                keyCode: UInt32(keyCode),
                modifiers: UInt32(hold),
                target: .holdCommand(.hop(letter))
            ))
        }
        return bindings
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            HotKeyTrigger.handler,
            1,
            &spec,
            Unmanaged.passUnretained(self).toOpaque(),
            &handlerRef
        )
    }

    private func add(_ binding: Binding) {
        remove(id: binding.id)
        guard handlerStatus == noErr else {
            registrations[binding.id] = Registration(target: binding.target, ref: nil, status: handlerStatus)
            return
        }
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: HotKeyTrigger.signature, id: binding.id)
        let status = RegisterEventHotKey(
            binding.keyCode,
            binding.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        registrations[binding.id] = Registration(
            target: binding.target,
            ref: status == noErr ? ref : nil,
            status: status
        )
    }

    private func remove(id: UInt32) {
        if let ref = registrations[id]?.ref {
            _ = UnregisterEventHotKey(ref)
        }
        registrations[id] = nil
    }

    private func press(id: UInt32) {
        guard let target = registrations[id]?.target else { return }
        switch target {
        case .openSticky:
            TriggerLog.record("hotkey trigger", "Option+Shift+V")
            onSticky()
        case .holdTab(let shift):
            let key = holdModifier.displayName + (shift ? "+Shift+Tab" : "+Tab")
            TriggerLog.record("hotkey trigger", key)
            stats.recordHotkeyTab()
            onHoldTab(shift)
        case .holdCommand(let command):
            onHoldCommand(command)
        }
    }
}
