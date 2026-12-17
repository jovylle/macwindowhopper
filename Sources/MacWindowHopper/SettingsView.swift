// SettingsView.swift
// The Settings window content (SwiftUI): five tabs, Look, Show, Windows, General and About, in a fixed 460 pt by
// 600 pt frame. General holds the General and Behavior sections. Each tab is its own grouped Form, so a tab that is
// taller than the window scrolls instead of making the window taller than the screen. Every control writes straight
// to SettingsStore, so changes apply live. Standard controls only (Toggle, Picker, Stepper, Menu), with the Hop Hints
// accent as the tint. The Look tab is LookSection (LookSection.swift): the look cards and the Customize controls.
//
// Gotchas:
// - Launch at login is SMAppService, not UserDefaults. A failed register or unregister shows its text inline and
//   the toggle keeps the real state; nothing crashes.
// - Hiding the menu bar icon shows a note with the way back (macwindowhopper://settings, or launching the app
//   again). The note is shown while the window is open after the icon was turned off; it is not stored.
// - "Add app..." lists running regular apps that are not excluded yet, read when the menu is built. The render
//   demo passes an empty list, so it reads no running apps.
// - Theme here is only the value; the panel applies it (SwitcherController). This window keeps the system look.
// - Choosing a look sets theme, density, glyph and app name at once (AppSettings.applying). The Customize controls
//   then change one value each; the look stays selected and the card says "Customized".
// - The Show tab toggles the parts of the panel. Presets never change them, so they do not mark the look Customized.
//   The glyph and app name toggles are the same settings the look sets, so changing one does mark it Customized.
// - Order Custom shows "Reset arrangement" on the Windows tab, which clears the stored custom slots
//   (ArrangementStore). The next session lists windows from the cleared state. No other setting changes.
// - The selected tab is view state only. It is not stored, so the window opens on Look each time it is made.
// - About has a Reveal log button (TriggerLog.reveal), which shows the local trigger.log in Finder.

import AppKit
import MacWindowHopperCore
import SwiftUI

/// The running apps the "Add app..." menu offers, and the names of excluded apps.
enum RunningApps {
    struct Choice: Identifiable {
        let bundleID: String
        let name: String
        let icon: NSImage

        var id: String { bundleID }
    }

    /// Regular running apps that are not excluded yet and are not this app, sorted by name.
    static func choices(excluding excluded: Set<String>) -> [Choice] {
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> Choice? in
                guard let bundleID = app.bundleIdentifier,
                      bundleID != AppInfo.bundleIdentifier,
                      !excluded.contains(bundleID),
                      seen.insert(bundleID).inserted else {
                    return nil
                }
                let icon = app.icon ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
                icon.size = NSSize(width: 16, height: 16)
                return Choice(bundleID: bundleID, name: app.localizedName ?? bundleID, icon: icon)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The app's name for a bundle ID: its running name, else its installed name, else the bundle ID.
    static func name(for bundleID: String) -> String {
        if let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleID }),
           let name = running.localizedName {
            return name
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return FileManager.default.displayName(atPath: url.path)
        }
        return bundleID
    }
}

extension AppSettings.Theme {
    var title: String {
        switch self {
        case .system: return "System"
        case .dark: return "Dark"
        case .light: return "Light"
        }
    }
}

extension AppSettings.Density {
    var title: String {
        switch self {
        case .regular: return "Regular"
        case .compact: return "Compact"
        }
    }
}

extension SettingsStore {
    /// A two-way binding to one setting. Writing it goes through `update`, so it is saved and published.
    func binding<Value>(_ keyPath: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.settings[keyPath: keyPath] },
            set: { newValue in self.update { $0[keyPath: keyPath] = newValue } }
        )
    }
}

/// The tabs of the Settings window, in the order they show.
enum SettingsTab: Hashable {
    case look
    case show
    case windows
    case general
    case about
}

struct SettingsView: View {
    /// The fixed width of the window and the tabs.
    static let width: CGFloat = 460
    /// The fixed height of the window content. Each tab scrolls inside it when its content is taller.
    static let height: CGFloat = 600
    /// Hop Hints accent (0xF2A33A), used as the control tint.
    static let accent = Color(red: 0.95, green: 0.64, blue: 0.23)

    @ObservedObject var store: SettingsStore
    /// The custom order's stored slots. "Reset arrangement" clears them.
    let arrangement: ArrangementStore
    /// Returns the apps the "Add app..." menu offers, given the excluded bundle IDs.
    let runningApps: (Set<String>) -> [RunningApps.Choice]

    @State private var tab: SettingsTab = .look
    @State private var loginError: String?
    @State private var showsHiddenIconNote = false

    var body: some View {
        TabView(selection: $tab) {
            tabForm {
                LookSection(store: store)
            }
            .tabItem { Label("Look", systemImage: "paintbrush") }
            .tag(SettingsTab.look)

            tabForm {
                Section("Show") {
                    Toggle("Header", isOn: store.binding(\.showHeader))
                    Toggle("Hint letters", isOn: store.binding(\.showHintLetters))
                    Toggle("App icon", isOn: store.binding(\.showAppIcon))
                    Toggle("App name", isOn: store.binding(\.showAppName))
                    Toggle("Position glyph", isOn: store.binding(\.showPositionGlyph))
                    Toggle("Screen number (all screens)", isOn: store.binding(\.showScreenChip))
                    Toggle("Key hints at the bottom", isOn: store.binding(\.showKeyHints))
                    Text("Everything here can be switched off. The window title is always shown.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tabItem { Label("Show", systemImage: "eye") }
            .tag(SettingsTab.show)

            tabForm {
                Section("Windows") {
                    Toggle("Include minimized windows", isOn: store.binding(\.includeMinimized))
                    Toggle("Include windows of hidden apps", isOn: store.binding(\.includeHidden))
                    Toggle("Include full-screen windows", isOn: store.binding(\.includeFullscreen))
                    Picker("Screens", selection: store.binding(\.screenScope)) {
                        Text("This screen").tag(ScreenScope.currentScreen)
                        Text("All screens").tag(ScreenScope.allScreens)
                    }
                    Text("Windows on other Spaces cannot be listed; macOS only shows the windows of each display's current Space.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Order", selection: store.binding(\.order)) {
                        Text("Recently used").tag(AppSettings.WindowOrder.recentlyUsed)
                        Text("By app").tag(AppSettings.WindowOrder.byApp)
                        Text("Custom").tag(AppSettings.WindowOrder.custom)
                    }
                    if store.settings.order == .custom {
                        Button("Reset arrangement") {
                            arrangement.reset()
                        }
                    }
                    excludedApps
                }
            }
            .tabItem { Label("Windows", systemImage: "macwindow") }
            .tag(SettingsTab.windows)

            tabForm {
                Section("General") {
                    Toggle("Launch at login", isOn: launchAtLoginBinding)
                    if let loginError {
                        Text(loginError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    Toggle("Show menu bar icon", isOn: menuBarIconBinding)
                    if showsHiddenIconNote {
                        Text("Open Settings again with macwindowhopper://settings or by launching the app again.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Behavior") {
                    Stepper(value: store.binding(\.showDelayMilliseconds), in: AppSettings.showDelayRange, step: 10) {
                        Text("Quick-press delay: \(store.settings.showDelayMilliseconds) ms")
                    }
                    Picker("Hold key", selection: store.binding(\.holdModifier)) {
                        ForEach(AppSettings.HoldModifier.allCases, id: \.self) { modifier in
                            Text(modifier.displayName).tag(modifier)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text("Option+Shift+V always opens the switcher.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tabItem { Label("General", systemImage: "gearshape") }
            .tag(SettingsTab.general)

            tabForm {
                Section("About") {
                    LabeledContent("Name", value: AppInfo.displayName)
                    LabeledContent("Version", value: SettingsView.versionText)
                    LabeledContent("Repository", value: AppInfo.repositoryURL)
                    Button("Reveal log") {
                        TriggerLog.reveal()
                    }
                    Text("Trigger events and errors are saved to ~/Library/Logs/MacWindowHopper/trigger.log on this Mac. Nothing is sent.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tabItem { Label("About", systemImage: "info.circle") }
            .tag(SettingsTab.about)
        }
        .frame(width: SettingsView.width, height: SettingsView.height)
        .tint(SettingsView.accent)
    }

    /// One tab: a grouped Form at the window width. It scrolls when its content is taller than the window.
    private func tabForm<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        Form {
            content()
        }
        .formStyle(.grouped)
        .frame(width: SettingsView.width)
    }

    static var versionText: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "unknown"
    }

    @ViewBuilder
    private var excludedApps: some View {
        let excluded = store.settings.excludedBundleIDs.sorted()
        if excluded.isEmpty {
            Text("No apps excluded")
                .foregroundStyle(.secondary)
        } else {
            ForEach(excluded, id: \.self) { bundleID in
                HStack {
                    Text(RunningApps.name(for: bundleID))
                    Spacer()
                    Button("Remove") {
                        store.update { $0.excludedBundleIDs.remove(bundleID) }
                    }
                }
            }
        }
        let choices = runningApps(store.settings.excludedBundleIDs)
        Menu("Add app...") {
            ForEach(choices) { choice in
                Button {
                    store.update { $0.excludedBundleIDs.insert(choice.bundleID) }
                } label: {
                    Label {
                        Text(choice.name)
                    } icon: {
                        Image(nsImage: choice.icon)
                    }
                }
            }
        }
        .disabled(choices.isEmpty)
    }

    /// The login item follows SMAppService. The store changes only when the system accepted the change.
    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { store.settings.launchAtLogin },
            set: { enabled in
                do {
                    try LoginItem.setEnabled(enabled)
                    loginError = nil
                    store.update { $0.launchAtLogin = enabled }
                } catch {
                    loginError = "Launch at login could not be changed: \(error.localizedDescription)"
                }
            }
        )
    }

    private var menuBarIconBinding: Binding<Bool> {
        Binding(
            get: { store.settings.showMenuBarIcon },
            set: { visible in
                store.update { $0.showMenuBarIcon = visible }
                showsHiddenIconNote = !visible
            }
        )
    }
}
