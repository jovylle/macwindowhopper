// SwitcherController.swift
// Owns one switcher session: which windows are listed, which tile is selected, and how the session starts
// and ends. Every trigger (event tap, hotkey, menu item, URL) calls into here.
//
// Gotchas:
// - Hold sessions (Hold+Tab, Hold = Option or Control, see Settings) show the panel only after the quick-press
//   delay (Settings, 100 ms by default). Released sooner, the session commits index 1 without ever showing UI.
// - Settings are copied once, when a session starts (`session`). Filter, order, delay, theme, density and the
//   hold key all come from that copy, so a change applies to the next session, never mid-session.
// - Hold sessions never take the keyboard, so keys still reach the app underneath. Sticky sessions (menu,
//   hotkey, URL) make the panel key so Tab, arrows, Return and Esc work.
// - Under Secure Event Input the event tap gets no keys, so Option+Tab also arrives from a Carbon hotkey.
//   One physical press can come through both paths; holdTab drops a second press within 60 ms (PressDeduper).
// - A hold session also polls Option at 60 Hz. When Option is up, it commits as if released. The tap's
//   flagsChanged release and the poll can both fire; the second call finds the session idle and does nothing.
// - While a hold session runs, the hotkey trigger is asked to register Option+Esc/Return/arrows/grave
//   (onHoldSessionChanged), and removes them when the session ends.
// - The list is fixed when the session starts. It uses the screen under the pointer at that moment.
// - Hop Hints: row N has the letter HintAssigner.letter(forIndex: N). A hint letter commits its row at once.
//   During a hold session the event tap swallows Option+letter (holdHint) and the hotkey trigger registers the
//   same letters, so the list's letters are the only ones that are taken. Sticky sessions get plain letters.
// - Only windows on screen right now are listed, plus any minimized or hidden-app windows the settings include
//   (WindowFilter). `MacWindowHopper --list` prints the list with the default settings (ListCommand).
// - The MRU order is updated when an app activates (its focused window) and when we raise a window.
//   Never sort by CG z-order here. The "by app" order (Settings) regroups that MRU order (AppGrouping).
// - Our own windows are never listed, and the switcher never reacts to system windows.

import AppKit
import MacWindowHopperCore

final class SwitcherController: HoldInput {
    private enum Phase: Equatable {
        case idle
        /// Hold session started; the panel appears when the quick-press delay runs out.
        case pending(startedAt: TimeInterval)
        /// Hold session with the panel showing.
        case holding
        /// Sticky session; the panel owns the keyboard.
        case sticky
    }

    private let settings: SettingsStore
    /// The settings copied at the start of the current session (or the defaults while idle).
    private var session = AppSettings.defaults
    private var phase: Phase = .idle
    private var windows: [SwitchableWindow] = []
    private var selection = SwitcherSelection(count: 0)
    private var message: String?
    /// The screen the current list was filtered on; the panel is drawn there.
    private var listingScreen: NSScreen?
    private var mru = MRUOrdering()
    /// True when the last listing failed for lack of Accessibility, so the panel can point at Settings.
    private var needsAccessibility = false
    private var showTimer: Timer?
    private let panel = SwitcherPanel()
    private var tabDeduper = PressDeduper()
    private var releaseDetector = OptionReleaseDetector()
    private var releasePoll: Timer?
    /// Set by AppDelegate. Called with true and the hint letters in use when a hold session starts, and with
    /// false and no letters when it ends, so the hotkey trigger can register the keys the session needs.
    var onHoldSessionChanged: ((Bool, [Character]) -> Void)?

    init(settings: SettingsStore) {
        self.settings = settings
        panel.onCommand = { [weak self] command in self?.handle(command) }
        panel.onRowClick = { [weak self] index in self?.commit(index: index) }
        panel.onResignKey = { [weak self] in self?.cancelSticky() }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            self?.noteActivated(processID: app.processIdentifier)
        }
        if let frontmost = NSWorkspace.shared.frontmostApplication {
            noteActivated(processID: frontmost.processIdentifier)
        }
    }

    // MARK: Triggers

    var isHoldSessionActive: Bool {
        switch phase {
        case .pending, .holding: return true
        case .idle, .sticky: return false
        }
    }

    /// Option+Tab (shift = Option+Shift+Tab). Starts a hold session, or moves the selection in one.
    func holdTab(shift: Bool) {
        let started = ProcessInfo.processInfo.systemUptime
        // The event tap and the Carbon hotkey can both report one press. Only the first one counts.
        guard tabDeduper.accept(at: started) else { return }
        if case .idle = phase {
            session = settings.current
            load()
            guard !windows.isEmpty || message != nil else { return }
            let opening = SwitcherSelection.openingIndex(count: windows.count)
            selection = SwitcherSelection(count: windows.count, index: opening)
            if shift { selection.previous() }
            phase = .pending(startedAt: started)
            startHoldFallback()
            let delay = TimeInterval(session.showDelayMilliseconds) / 1000
            let remaining = delay - (ProcessInfo.processInfo.systemUptime - started)
            showTimer = Timer.scheduledTimer(withTimeInterval: max(0, remaining), repeats: false) { [weak self] _ in
                self?.showIfStillPending()
            }
            return
        }
        handle(shift ? .previous : .next)
    }

    /// Keys pressed during a hold session: arrows, grave, Return, Esc, and Hop Hints letters.
    func holdCommand(_ command: SwitcherCommand) {
        handle(command)
    }

    /// Option+letter during a hold session. Returns true when the letter is a hint of a listed row, so the
    /// event tap swallows the key; false lets the key through to the app underneath.
    func holdHint(_ letter: Character) -> Bool {
        guard isHoldSessionActive,
              let index = HintAssigner.index(forLetter: letter),
              windows.indices.contains(index) else {
            return false
        }
        commit(index: index)
        return true
    }

    /// Option was released: a quick press commits index 1 silently; a visible session commits its selection.
    func optionReleased() {
        switch phase {
        case .pending, .holding:
            commit(index: selection.index)
        case .idle, .sticky:
            break
        }
    }

    /// Menu bar item, hotkey and URL: open the switcher and let the keyboard drive it.
    func openSticky() {
        if phase != .idle {
            endSession()
        }
        session = settings.current
        load()
        selection = SwitcherSelection(count: windows.count, index: SwitcherSelection.openingIndex(count: windows.count))
        phase = .sticky
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        showPanel(takeKeyboard: true)
    }

    // MARK: Session

    private func handle(_ command: SwitcherCommand) {
        guard phase != .idle else { return }
        switch command {
        case .next, .previous:
            if command == .next { selection.next() } else { selection.previous() }
            if case .pending = phase {
                showHolding()
            } else {
                panel.select(selection.index)
            }
        case .commit:
            commit(index: selection.index)
        case .cancel:
            endSession()
        case .hop(let letter):
            if let index = HintAssigner.index(forLetter: letter), windows.indices.contains(index) {
                commit(index: index)
            }
        }
    }

    private func showIfStillPending() {
        if case .pending = phase {
            showHolding()
        }
    }

    private func showHolding() {
        showTimer?.invalidate()
        showTimer = nil
        phase = .holding
        showPanel(takeKeyboard: false)
    }

    private func showPanel(takeKeyboard: Bool) {
        guard let screen = listingScreen else { return }
        let layout = HopLayout(
            density: session.density,
            showsGlyph: session.showPositionGlyph,
            showsAppName: session.showAppName
        )
        let content = HopPanelContent.make(
            windows: windows,
            selectedIndex: selection.index,
            message: message,
            screen: screen,
            needsAccessibility: needsAccessibility,
            layout: layout
        )
        panel.appearance = session.theme.panelAppearance
        panel.present(content, on: screen, takeKeyboard: takeKeyboard)
    }

    private func commit(index: Int) {
        let target = windows.indices.contains(index) ? windows[index] : nil
        endSession()
        guard let target else { return }
        WindowRaiser.raise(target)
        mru.noteUsed(target.candidate.id)
    }

    private func cancelSticky() {
        if phase == .sticky {
            endSession()
        }
    }

    private func endSession() {
        showTimer?.invalidate()
        showTimer = nil
        stopHoldFallback()
        phase = .idle
        panel.dismiss()
        windows = []
        message = nil
        listingScreen = nil
    }

    /// Secure Event Input can hide the Option release from the event tap. A hold session therefore also polls
    /// the modifier state, and asks the hotkey trigger for the keys it needs.
    private func startHoldFallback() {
        releaseDetector = OptionReleaseDetector()
        releasePoll?.invalidate()
        releasePoll = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.pollOptionState()
        }
        onHoldSessionChanged?(true, HintAssigner.letters(count: windows.count))
    }

    private func stopHoldFallback() {
        guard releasePoll != nil else { return }
        releasePoll?.invalidate()
        releasePoll = nil
        onHoldSessionChanged?(false, [])
    }

    private func pollOptionState() {
        let holdHeld = CGEventSource.flagsState(.combinedSessionState).contains(session.holdModifier.eventFlag)
        if releaseDetector.isReleased(optionHeldNow: holdHeld) {
            optionReleased()
        }
    }

    // MARK: Listing

    /// Reads the windows, keeps the ones the session's settings allow on the current screen, and sorts them by MRU
    /// (or by app, when the session's order says so).
    private func load() {
        let snapshot = WindowProvider.snapshot()
        // An empty snapshot means Accessibility is off or the read failed; keep the recency list in that case.
        if !snapshot.isEmpty {
            mru.prune(keeping: Set(snapshot.map { $0.candidate.id }))
        }

        // The screen is set before the trust check so the panel can still show the "grant Accessibility"
        // message. Without a screen, showPanel draws nothing and every trigger looks dead.
        guard let screen = WindowProvider.screenUnderPointer() else {
            windows = []
            message = "No screen found"
            needsAccessibility = false
            return
        }
        listingScreen = screen
        DebugLog.writeLastList(ListCommand.report(windows: snapshot, screen: screen, all: true))
        needsAccessibility = !AXIsProcessTrusted()
        guard !needsAccessibility else {
            windows = []
            message = "Grant Accessibility to list windows"
            return
        }
        let listed = WindowFilter.listed(
            snapshot.map(\.candidate),
            onScreen: screen.frame,
            ownProcessID: WindowProvider.ownProcessID,
            options: session.filterOptions
        )
        let byID = Dictionary(snapshot.map { ($0.candidate.id, $0) }, uniquingKeysWith: { first, _ in first })
        let found = listed.compactMap { byID[$0.id] }
        let recent = mru.sorted(found) { $0.candidate.id }
        switch session.order {
        case .recentlyUsed:
            windows = recent
        case .byApp:
            windows = AppGrouping.groupedByApp(recent) { $0.candidate.processID }
        }
        message = windows.isEmpty ? "No windows on this screen" : nil
    }

    private func noteActivated(processID: pid_t) {
        guard processID != WindowProvider.ownProcessID,
              let windowID = WindowProvider.focusedWindowID(processID: processID) else {
            return
        }
        mru.noteUsed(windowID)
    }
}
