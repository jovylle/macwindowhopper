// SwitcherController.swift
// Owns one switcher session: which windows are listed, which tile is selected, and how the session starts
// and ends. Every trigger (event tap, hotkey, menu item, URL) calls into here.
//
// Gotchas:
// - Hold sessions (Hold+Tab, Hold = Option or Control, see Settings) show the panel only after the quick-press
//   delay (Settings, 100 ms by default). Released sooner, the session commits index 1 without ever showing UI.
// - Settings are copied once, when a session starts (`session`). Filter, order, delay, look, theme, density and the
//   hold key all come from that copy, so a change applies to the next session, never mid-session.
// - Hold sessions never take the keyboard, so keys still reach the app underneath. Sticky sessions (menu,
//   hotkey, URL) make the panel key so Tab, arrows, Return and Esc work.
// - Under Secure Event Input the event tap gets no keys, so Option+Tab also arrives from a Carbon hotkey.
//   One physical press can come through both paths; holdTab drops a second press within 60 ms (PressDeduper).
// - A hold session also polls Option at 60 Hz. When Option is up, it commits as if released. The tap's
//   flagsChanged release and the poll can both fire; the second call finds the session idle and does nothing.
// - While a hold session runs, the hotkey trigger is asked to register Option+Esc/Return/arrows/grave/slash/
//   Backspace (onHoldSessionChanged), and removes them when the session ends.
// - Actions: Backspace closes the selected window (AXPress on its close button) and Shift+Backspace quits its app.
//   The session stays open. 150 ms later the list is read again with the same settings, the selection keeps its
//   index (clamped), and the panel is redrawn. Close and quit keys are ignored until that reload has run.
// - Search: "/" makes a hold session sticky (Option release no longer commits; the panel takes the keyboard) and
//   opens the query. `allWindows` is the full list in order; `windows` is the filtered list the panel shows and
//   the keys act on. Each query change selects the best match. The first Escape leaves search, the second cancels.
//   Backspace edits the query while searching, so it never closes a window then.
// - Footer notices (a window that cannot be closed) show for 1.5 s and are cleared with the session.
// - The list is fixed when the session starts. It uses the screen under the pointer at that moment, or every
//   screen when Settings say All screens. The panel still opens on the pointer's screen in both cases. The screens
//   are read once per session (listingScreens), so each window's screenIndex matches the array the panel uses.
// - Hop Hints: row N has the letter HintAssigner.letter(forIndex: N). A hint letter commits its row at once.
//   During a hold session the event tap swallows Option+letter (holdHint) and the hotkey trigger registers the
//   same letters, so the list's letters are the only ones that are taken. Sticky sessions get plain letters.
// - Only windows on screen right now are listed, plus any minimized or hidden-app windows the settings include
//   (WindowFilter). `MacWindowHopper --list` prints the list with the default settings (ListCommand).
// - The MRU order is updated when an app activates (its focused window) and when we raise a window.
//   Never sort by CG z-order here. The "by app" order (Settings) regroups that MRU order (AppGrouping).
// - Our own windows are never listed, and the switcher never reacts to system windows.
// - While the Diagnostics "Test Option+Tab" box is on (TriggerStats.isChecking), holdTab returns at once. The trigger
//   counts the press and the switcher does not open. Option+Shift+V and the menu still open it. Nothing else changes.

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
    /// Read only: holdTab does nothing while a Diagnostics shortcut check runs (TriggerStats.isChecking).
    private let checks: TriggerStats
    /// The settings copied at the start of the current session (or the defaults while idle).
    private var session = AppSettings.defaults
    private var phase: Phase = .idle
    /// The windows the panel shows: `allWindows`, filtered by the search query when searching.
    private var windows: [SwitchableWindow] = []
    /// Every window the session allows, in list order (recency or by app). Search filters this list.
    private var allWindows: [SwitchableWindow] = []
    /// Nil when not searching; otherwise the query typed so far.
    private var searchQuery: String?
    private var selection = SwitcherSelection(count: 0)
    private var message: String?
    /// A footer notice (for example "This window cannot be closed"), shown until noticeTimer fires.
    private var notice: String?
    private var noticeTimer: Timer?
    /// True from a close or quit until the reload 150 ms later. Close and quit keys are ignored meanwhile.
    private var reloadPending = false
    /// The screen the current list was filtered on; the panel is drawn there.
    private var listingScreen: NSScreen?
    /// Every screen, read when the listing was made. Window screen indexes refer to this array.
    private var listingScreens: [NSScreen] = []
    private var mru = MRUOrdering()
    /// True when the last listing failed for lack of Accessibility, so the panel can point at Settings.
    private var needsAccessibility = false
    private var showTimer: Timer?
    private let panel = SwitcherPanel()
    private static let reloadDelay: TimeInterval = 0.15
    private static let noticeDuration: TimeInterval = 1.5
    private var tabDeduper = PressDeduper()
    private var releaseDetector = OptionReleaseDetector()
    private var releasePoll: Timer?
    /// Set by AppDelegate. Called with true and the hint letters in use when a hold session starts, and with
    /// false and no letters when it ends, so the hotkey trigger can register the keys the session needs.
    var onHoldSessionChanged: ((Bool, [Character]) -> Void)?

    init(settings: SettingsStore, checks: TriggerStats) {
        self.settings = settings
        self.checks = checks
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

    private var isSearching: Bool {
        searchQuery != nil
    }

    var isHoldSessionActive: Bool {
        switch phase {
        case .pending, .holding: return true
        case .idle, .sticky: return false
        }
    }

    /// Option+Tab (shift = Option+Shift+Tab). Starts a hold session, or moves the selection in one.
    func holdTab(shift: Bool) {
        // A Diagnostics shortcut check: the trigger has already counted this press, so the switcher stays closed.
        guard !checks.isChecking else { return }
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
        activateApp()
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
            // While searching with no match, Return has nothing to switch to, so the session stays open.
            if isSearching, windows.isEmpty { return }
            commit(index: selection.index)
        case .cancel:
            if isSearching {
                exitSearch()
            } else {
                endSession()
            }
        case .hop(let letter):
            if isSearching {
                appendToQuery(letter)
            } else if let index = HintAssigner.index(forLetter: letter), windows.indices.contains(index) {
                commit(index: index)
            }
        case .typed(let character):
            appendToQuery(character)
        case .startSearch:
            startSearch()
        case .closeWindow:
            if isSearching {
                deleteQueryCharacter()
            } else {
                closeSelected()
            }
        case .quitApp:
            quitSelected()
        }
    }

    // MARK: Search

    /// "/": starts search. A hold session becomes sticky first, so the panel can take the keyboard.
    private func startSearch() {
        guard !isSearching else { return }
        becomeSticky()
        searchQuery = ""
        applySearch()
        selection = SwitcherSelection(count: windows.count, index: selection.index)
        presentPanel()
    }

    /// Escape while searching: back to the full list, keeping the selected window when it is still listed.
    private func exitSearch() {
        guard isSearching else { return }
        let selectedID = selectedWindow?.candidate.id
        searchQuery = nil
        applySearch()
        let index = selectedID.flatMap { id in windows.firstIndex { $0.candidate.id == id } } ?? 0
        selection = SwitcherSelection(count: windows.count, index: index)
        presentPanel()
    }

    private func appendToQuery(_ character: Character) {
        guard isSearching, WindowSearch.isTypeable(character) else { return }
        setQuery((searchQuery ?? "") + String(character).lowercased())
    }

    private func deleteQueryCharacter() {
        guard let query = searchQuery, !query.isEmpty else { return }
        setQuery(String(query.dropLast()))
    }

    private func setQuery(_ query: String) {
        searchQuery = query
        applySearch()
        // The best match is first, so every change selects the top row.
        selection = SwitcherSelection(count: windows.count)
        presentPanel()
    }

    /// Filters `allWindows` by the query into `windows` (or copies them all when not searching), and sets the
    /// message for the list that results.
    private func applySearch() {
        if let query = searchQuery {
            let items = allWindows.map { SearchItem(title: $0.candidate.title, appName: $0.appName) }
            windows = WindowSearch.rank(query: query, items: items).map { allWindows[$0] }
        } else {
            windows = allWindows
        }
        if allWindows.isEmpty {
            message = "No windows on this screen"
        } else {
            message = windows.isEmpty ? "No matching windows" : nil
        }
    }

    // MARK: Actions

    private func closeSelected() {
        guard !reloadPending, let target = selectedWindow else { return }
        if WindowActions.closeWindow(target) {
            scheduleReload()
        } else {
            showNotice("This window cannot be closed")
        }
    }

    private func quitSelected() {
        guard !reloadPending, let target = selectedWindow else { return }
        if WindowActions.quitApp(target) {
            scheduleReload()
        } else {
            showNotice("This app cannot be quit")
        }
    }

    /// Reads the list again 150 ms from now, so the closed window or quit app has time to go away.
    private func scheduleReload() {
        reloadPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + SwitcherController.reloadDelay) { [weak self] in
            self?.reloadAfterAction()
        }
    }

    /// Rebuilds the list with the same settings and search, on the screen the panel is already on. The selection
    /// keeps its index, clamped to the rows that remain. With no rows left, the panel shows its message.
    private func reloadAfterAction() {
        reloadPending = false
        guard phase != .idle else { return }
        let index = selection.index
        load(on: listingScreen)
        selection = SwitcherSelection(count: windows.count, index: index)
        presentPanel()
    }

    private func showNotice(_ text: String) {
        notice = text
        noticeTimer?.invalidate()
        noticeTimer = Timer.scheduledTimer(withTimeInterval: SwitcherController.noticeDuration, repeats: false) { [weak self] _ in
            self?.clearNotice()
        }
        presentPanel()
    }

    private func clearNotice() {
        noticeTimer = nil
        notice = nil
        presentPanel()
    }

    private var selectedWindow: SwitchableWindow? {
        windows.indices.contains(selection.index) ? windows[selection.index] : nil
    }

    // MARK: Session state changes

    /// Turns a hold session into a sticky one: Option release no longer commits, and the panel takes the keyboard.
    /// Does nothing when the session is already sticky.
    private func becomeSticky() {
        guard isHoldSessionActive else { return }
        showTimer?.invalidate()
        showTimer = nil
        stopHoldFallback()
        phase = .sticky
        activateApp()
    }

    private func activateApp() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Redraws the panel for the current state. Only a visible session is drawn: a pending hold session stays hidden
    /// until its quick-press delay runs out.
    private func presentPanel() {
        switch phase {
        case .holding:
            showPanel(takeKeyboard: false)
        case .sticky:
            showPanel(takeKeyboard: true)
        case .idle, .pending:
            break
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
            showsAppName: session.showAppName,
            look: session.lookPreset
        )
        let content = HopPanelContent.make(
            windows: windows,
            selectedIndex: selection.index,
            message: message,
            screen: screen,
            screens: listingScreens,
            showsAllScreens: session.screenScope == .allScreens,
            needsAccessibility: needsAccessibility,
            layout: layout,
            searchQuery: searchQuery,
            notice: notice
        )
        panel.appearance = session.theme.panelAppearance
        panel.isSearching = isSearching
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
        allWindows = []
        searchQuery = nil
        message = nil
        notice = nil
        noticeTimer?.invalidate()
        noticeTimer = nil
        listingScreen = nil
        listingScreens = []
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

    /// Reads the windows, keeps the ones the session's settings allow (on the current screen, or on every screen with
    /// All screens), and sorts them by MRU (or by app, when the session's order says so). `fixedScreen` keeps a reload
    /// on the screen already shown.
    private func load(on fixedScreen: NSScreen? = nil) {
        let snapshot = WindowProvider.snapshot()
        // An empty snapshot means Accessibility is off or the read failed; keep the recency list in that case.
        if !snapshot.isEmpty {
            mru.prune(keeping: Set(snapshot.map { $0.candidate.id }))
        }

        // The screen is set before the trust check so the panel can still show the "grant Accessibility"
        // message. Without a screen, showPanel draws nothing and every trigger looks dead.
        guard let screen = fixedScreen ?? WindowProvider.screenUnderPointer() else {
            allWindows = []
            windows = []
            message = "No screen found"
            needsAccessibility = false
            return
        }
        // The screens are read once, so every screen index below refers to the same array.
        let screens = NSScreen.screens
        let pointerIndex = screens.firstIndex(where: { $0 === screen }) ?? -1
        listingScreen = screen
        listingScreens = screens
        DebugLog.writeLastList(ListCommand.report(
            windows: snapshot,
            screens: screens,
            pointerIndex: pointerIndex,
            scope: session.screenScope,
            all: true
        ), appReads: WindowProvider.lastAppReads)
        needsAccessibility = !AXIsProcessTrusted()
        guard !needsAccessibility else {
            allWindows = []
            windows = []
            message = "Grant Accessibility to list windows"
            return
        }
        let listed = WindowFilter.listed(
            snapshot.map(\.candidate),
            screens: screens.map(\.frame),
            pointerScreenIndex: pointerIndex,
            ownProcessID: WindowProvider.ownProcessID,
            options: session.filterOptions
        )
        let byID = Dictionary(snapshot.map { ($0.candidate.id, $0) }, uniquingKeysWith: { first, _ in first })
        let found: [SwitchableWindow] = listed.compactMap { item in
            guard var window = byID[item.candidate.id] else { return nil }
            window.screenIndex = item.screenIndex
            return window
        }
        let recent = mru.sorted(found) { $0.candidate.id }
        switch session.order {
        case .recentlyUsed:
            allWindows = recent
        case .byApp:
            allWindows = AppGrouping.groupedByApp(recent) { $0.candidate.processID }
        }
        applySearch()
    }

    private func noteActivated(processID: pid_t) {
        guard processID != WindowProvider.ownProcessID,
              let windowID = WindowProvider.focusedWindowID(processID: processID) else {
            return
        }
        mru.noteUsed(windowID)
    }
}
