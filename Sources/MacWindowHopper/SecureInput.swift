// SecureInput.swift
// The menu's Secure Event Input line: whether it is on, and which app holds it. It only reads. Nothing here
// changes a setting or stops the holder.
//
// Gotchas:
// - IsSecureEventInputEnabled() decides on or off. The holder comes from the IORegistry property
//   IOConsoleUsers on the root entry. That property is not a documented API, so any failure shows
//   "holder unknown" instead of an error.
// - Only the first IOConsoleUsers entry is read, as the diagnostic was specified. With several console
//   sessions the holder may be in a later entry, which shows as "holder unknown".
// - The pid is resolved to a name with NSRunningApplication. If the holder quit since, the line shows "pid N".
// - reading() and statusText() share one holder lookup, so the menu line and the Diagnostics window cannot disagree.

import AppKit
import Carbon
import IOKit

enum SecureInput {
    private static let holderKey = "kCGSSessionSecureInputPID"

    /// Whether Secure Event Input is on, and the holder's label when it is known: the app name or "pid N".
    /// The holder is nil when the input is on but the holder is unknown, and when the input is off.
    static func reading() -> (isOn: Bool, holder: String?) {
        guard IsSecureEventInputEnabled() else { return (false, nil) }
        return (true, holderLabel())
    }

    /// "Secure input: off", "Secure input: ON (held by <app>)", "... (held by pid N)" or "... (holder unknown)".
    static func statusText() -> String {
        let current = reading()
        guard current.isOn else { return "Secure input: off" }
        guard let holder = current.holder else { return "Secure input: ON (holder unknown)" }
        return "Secure input: ON (held by \(holder))"
    }

    /// The holder's app name, or "pid N" when that app is gone. Nil when the holder cannot be read.
    private static func holderLabel() -> String? {
        guard let pid = holderPID() else { return nil }
        if let name = NSRunningApplication(processIdentifier: pid)?.localizedName, !name.isEmpty {
            return name
        }
        return "pid \(pid)"
    }

    /// The pid stored under kCGSSessionSecureInputPID in the first IOConsoleUsers dictionary, or nil.
    private static func holderPID() -> pid_t? {
        let root = IORegistryEntryFromPath(kIOMainPortDefault, "IOService:/")
        guard root != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(root) }
        guard let value = IORegistryEntryCreateCFProperty(
            root,
            "IOConsoleUsers" as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue(),
            let users = value as? [[String: Any]],
            let first = users.first,
            let pid = first[holderKey] as? NSNumber
        else {
            return nil
        }
        return pid.int32Value
    }
}
