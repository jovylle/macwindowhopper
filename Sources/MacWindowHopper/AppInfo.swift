// AppInfo.swift
// The ONE place for the product's name, bundle identifier, URL scheme and tagline. scripts/build-app.sh
// reads these lines with sed to write Info.plist, so a rename is a one-line change here.
//
// Gotchas:
// - Keep each value on its own line in the exact `static let name = "value"` form; the script depends on it.
// - repositoryURL is shown in the Settings window's About section (plain text, not a live link).

enum AppInfo {
    static let displayName = "MacWindowHopper"
    static let bundleIdentifier = "com.jovylle.macwindowhopper"
    static let urlScheme = "macwindowhopper"
    static let tagline = "Hold Option and Tab to hop between windows on the current screen."
    static let repositoryURL = "https://github.com/jovylle/macwindowhopper"
}
