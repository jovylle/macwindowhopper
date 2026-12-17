// DebugLog.swift
// Writes the last window list the switcher built to ~/Library/Logs/MacWindowHopper/last-list.txt, so a
// missing window can be explained without a screenshot. Local file only; nothing leaves the Mac.
//
// Gotchas:
// - The file holds window titles, which are personal. It is overwritten on every listing and never sent.
// - Writing is best effort: a failure is ignored, because the switcher must never fail over a log file.
// - `directory` is shared with TriggerLog.swift, which writes trigger.log in the same folder.

import Foundation

enum DebugLog {
    /// Folder for the local diagnostic files, shared with TriggerLog. Nothing in it is sent anywhere.
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/MacWindowHopper", isDirectory: true)

    static func writeLastList(_ text: String, appReads: [String] = []) {
        let directory = DebugLog.directory
        let stamp = ISO8601DateFormatter().string(from: Date())
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let reads = appReads.isEmpty ? "" : "\nAccessibility reads (status 0 = ok):\n" + appReads.joined(separator: "\n") + "\n"
            try "\(stamp)\n\(text)\n\(reads)".write(
                to: directory.appendingPathComponent("last-list.txt"),
                atomically: true,
                encoding: .utf8
            )
        } catch {
            return
        }
    }
}
