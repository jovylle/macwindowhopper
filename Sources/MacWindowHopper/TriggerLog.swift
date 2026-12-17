// TriggerLog.swift
// Appends trigger events and errors to ~/Library/Logs/MacWindowHopper/trigger.log: app launch and Accessibility
// state, event tap start/rebuild/failure and disabled timeouts, hotkey registration results, presses seen by each
// trigger path, menu, URL and CLI triggers, re-arms, wake and display changes. Local file only; nothing leaves the
// Mac and no window titles are written.
//
// Gotchas:
// - Appends run on a private serial queue so a trigger handler never waits on the disk. Lines are short, so the
//   order of events a moment apart is kept.
// - The file is capped at maxBytes: before an append when it is at or over the cap, it is trimmed to the newest
//   TriggerLogFile.maxLines lines. TriggerLogFile (Core) holds the line format and trim rule, unit tested.
// - Best effort: failures while creating the folder or writing are ignored, like DebugLog.
// - reveal() creates the folder and an empty file when missing so Finder has something to select.
// - Nothing here logs window titles. Keep it that way: this file is for trigger diagnosis only.

import AppKit
import Foundation
import MacWindowHopperCore

enum TriggerLog {
    static let maxBytes = 64 * 1024
    private static let queue = DispatchQueue(label: "\(AppInfo.bundleIdentifier).trigger-log", qos: .utility)

    static var fileURL: URL {
        DebugLog.directory.appendingPathComponent("trigger.log")
    }

    /// Adds one event line to the log. Safe from any trigger path: the timestamp is taken at once, and the
    /// formatting and disk write happen on the background queue, so the event tap callback never waits.
    static func record(_ event: String, _ detail: String? = nil) {
        let stamp = Date()
        queue.async {
            append(TriggerLogFile.line(date: stamp, event: event, detail: detail))
        }
    }

    /// Shows the log file in Finder, creating an empty file first when there is none yet.
    static func reveal() {
        let manager = FileManager.default
        let url = fileURL
        do {
            try manager.createDirectory(at: DebugLog.directory, withIntermediateDirectories: true)
        } catch {
            // Best effort, like append.
        }
        if !manager.fileExists(atPath: url.path) {
            _ = manager.createFile(atPath: url.path, contents: Data())
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private static func append(_ line: String) {
        let manager = FileManager.default
        let url = fileURL
        do {
            try manager.createDirectory(at: DebugLog.directory, withIntermediateDirectories: true)
            if let attributes = try? manager.attributesOfItem(atPath: url.path),
               let size = attributes[.size] as? Int,
               size >= maxBytes,
               let existing = try? String(contentsOf: url, encoding: .utf8) {
                try TriggerLogFile.trimmed(existing).write(to: url, atomically: true, encoding: .utf8)
            }
            if !manager.fileExists(atPath: url.path) {
                _ = manager.createFile(atPath: url.path, contents: nil)
            }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            _ = try handle.seekToEnd()
            try handle.write(contentsOf: Data(line.utf8))
        } catch {
            return
        }
    }
}
