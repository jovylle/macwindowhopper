// HotKeyTrigger.swift
// Option+Shift+V opens the sticky switcher through Carbon RegisterEventHotKey. It needs no Accessibility
// permission, so it still works when the event tap cannot run.
//
// Gotchas:
// - Registration can fail when another app already owns the combination. The status is kept so the menu
//   can say so; the menu item and the URL scheme still work.
// - The handler is a C function pointer, so it reaches this object through its user data pointer.
// - The handler is installed once. register() may run again (re-arm) and only re-registers the key.

import AppKit
import Carbon

final class HotKeyTrigger {
    /// Four-character signature "MWHP" that identifies our hotkeys to the event system.
    private static let signature: OSType = 0x4D57_4850
    private static let handler: EventHandlerUPP = { _, _, userData in
        guard let userData else { return OSStatus(eventNotHandledErr) }
        let trigger = Unmanaged<HotKeyTrigger>.fromOpaque(userData).takeUnretainedValue()
        trigger.onPress()
        return noErr
    }

    private let onPress: () -> Void
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    /// The status of the last registration attempt (noErr when registered).
    private(set) var lastStatus: OSStatus = noErr

    init(onPress: @escaping () -> Void) {
        self.onPress = onPress
    }

    var isRegistered: Bool {
        hotKeyRef != nil && lastStatus == noErr
    }

    func register() {
        unregister()
        if handlerRef == nil {
            var spec = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            )
            let installStatus = InstallEventHandler(
                GetApplicationEventTarget(),
                HotKeyTrigger.handler,
                1,
                &spec,
                Unmanaged.passUnretained(self).toOpaque(),
                &handlerRef
            )
            guard installStatus == noErr else {
                lastStatus = installStatus
                return
            }
        }
        let hotKeyID = EventHotKeyID(signature: HotKeyTrigger.signature, id: 1)
        lastStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_V),
            UInt32(optionKey | shiftKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        if lastStatus != noErr {
            hotKeyRef = nil
        }
    }

    func unregister() {
        if let hotKeyRef {
            _ = UnregisterEventHotKey(hotKeyRef)
        }
        hotKeyRef = nil
    }
}
