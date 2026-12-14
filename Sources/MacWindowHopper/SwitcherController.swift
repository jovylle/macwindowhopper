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
// - While a hold session runs, the hotkey trigger is asked to register Option+Esc/Return/arrows/grave/Backspace
//   (onHoldSessionChanged), and removes them when the session ends.
// - Actions: Backspace closes the selected window (AXPress on its close button) and Shift+Backspace quits its app.
//   The session stays open. 150 ms later the list is read again with the same settings, the selection keeps its
//   index (clamped), and the panel is redrawn. Close and quit keys are ignored until that reload has run.
// - Escape cancels the session. Up and Down move the selection in a sticky session. With the card view (Settings >
//   Look > View, the default) all four arrows move to the neighbouring card as drawn (CardGrid), Tab still walks the
//   cycle, and a hold session captures Up and Down as well (capturesVerticalArrows). Under Secure Event Input the
//   hotkey fallback registers Left and Right only, so Up and Down need the event tap there.
// - Shift+Up and Shift+Down arrive as .moveUp and .moveDown. In a sticky session with the custom order they move the
//   selected window one slot (moveSelected, ADR 0005). In every other case they act as Up and Down (previous and next).
// - Custom order moves (keys and drags) both go through moveRow(from:to:). A drag in the panel never commits: the
//   press commits only on release without a drag (HopHintsView). A drag in a hold session does not end the session;
//   if Option is released during the drag, the session commits as usual, and the drop that follows is ignored.
// - Custom order: the rows follow the stored slots (ArrangementStore), but Option+Tab and Tab walk the cycle (rowCycle),
//   which is the recency order of the same windows. The selection indexes the cycle, and selectedRow maps it to a row.
//   Every other order uses an identity cycle, so selectedRow equals the selection index. Hop letters and clicks use rows.
// - Show settings (copied with the session): Hint letters off means no letters are registered with the hotkey
//   trigger, holdHint returns false and a letter key does nothing. Other Show settings only change what is drawn
//   (PanelLayout, HopHintsView).
// - Footer notices (a window that cannot be closed) show for 1.5 s and are cleared with the session.
// - The list is fixed when the session starts. It uses the screen under the pointer at that moment, or every
//   screen when Settings say All screens. The panel still opens on the pointer's screen in both cases. The screens
//   are read once per session (listingScreens), so each window's screenIndex matches the array the panel uses.
// - Hop Hints: row N has the letter HintAssigner.letter(forIndex: N). A hint letter commits its row at once.
//   During a hold session the event tap swallows Option+letter (holdHint) and the hotkey trigger registers the
//   same letters, so the list's letters are the only ones that are taken. Sticky sessions get plain letters.
// - Only windows on screen right now are listed, plus any minimized or hidden-app windows the settings include
//   (WindowFilter). `MacWindowHopper --list` prints the list with the default settings (ListCommand).
// - The MRU order is updated when an app activates (its focused window), when a session starts (the frontmost app's
//   focused window, the one the user is leaving; a switch inside one app does not activate it) and when we raise a
//   window. Never sort by CG z-order here. The "by app" order (Settings) regroups that MRU order (AppGrouping).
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
    /// The custom order's stored slots. Read when a session lists windows; written when the order changes.
    private let arrangement: ArrangementStore
    /// Read only: holdTab does nothing while a Diagnostics shortcut check runs (TriggerStats.isChecking).
    private let checks: TriggerStats
    /// The settings copied at the start of the current session (or the defaults while idle).
    private var session = AppSettings.defaults
    private var phase: Phase = .idle
    /// The windows the panel shows, in row order (slot order in custom, otherwise the recency or by-app order).
    private var windows: [SwitchableWindow] = []
    /// The row indexes in the order Option+Tab visits them. Identity for every order except custom (ArrangedCycle).
    private var rowCycle: [Int] = []
    /// The listed windows in recency order, before any custom slot order is applied. Used to rebuild the custom rows.
    private var recentWindows: [SwitchableWindow] = []
    /// The custom order's placement for the current listing (rows, their slots, the stored arrangement). nil otherwise.
    private var customPlacement: WindowArrangement.Placement?
    /// The selection indexes rowCycle, not the rows. selectedRow is the row it points at.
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

    init(settings: SettingsStore, checks: TriggerStats, arrangement: ArrangementStore) {
        self.settings = settings
        self.checks = checks
        self.arrangement = arrangement
        panel.onCommand = { [weak self] command in self?.handle(command) }
        panel.onRowClick = { [weak self] index in self?.commit(index: index) }
        panel.onMove = { [weak self] from, to in self?.moveRow(from: from, to: to) }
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

    /// True while a hold session shows cards: Up and Down are then captured too, because they move between grid rows.
    var capturesVerticalArrows: Bool {
        isHoldSessionActive && isCards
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
            noteFrontmostFocus()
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

    /// Keys pressed during a hold session: arrows, grave, Return, Esc, and Backspace.
    func holdCommand(_ command: SwitcherCommand) {
        handle(command)
    }

    /// Option+letter during a hold session. Returns true when the letter is a hint of a listed row, so the
    /// event tap swallows the key; false lets the key through to the app underneath. Always false with Hint letters off.
    func holdHint(_ letter: Character) -> Bool {
        guard session.showHintLetters,
              isHoldSessionActive,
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
            commit(index: selectedRow)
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
        noteFrontmostFocus()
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
                panel.select(selectedRow)
            }
        case .commit:
            commit(index: selectedRow)
        case .cancel:
            endSession()
        case .hop(let letter):
            // A Hop Hints letter jumps to its row, only while Hint letters are on.
            guard session.showHintLetters,
                  let index = HintAssigner.index(forLetter: letter),
                  windows.indices.contains(index) else {
                return
            }
            commit(index: index)
        case .closeWindow:
            closeSelected()
        case .quitApp:
            quitSelected()
        case .left, .right, .up, .down:
            navigate(command)
        case .moveUp, .moveDown, .moveLeft, .moveRight:
            // Shift plus an arrow moves the selected window in a sticky custom session (ADR 0005). Elsewhere it acts
            // as the plain arrow.
            moveOrNavigate(command)
        }
    }

    private var isCards: Bool {
        session.viewStyle == .cards
    }

    /// The grid direction an arrow command means, or nil for a command that is not an arrow.
    private func direction(of command: SwitcherCommand) -> GridDirection? {
        switch command {
        case .left, .moveLeft: return .left
        case .right, .moveRight: return .right
        case .up, .moveUp: return .up
        case .down, .moveDown: return .down
        default: return nil
        }
    }

    /// An arrow key. In the list, Left and Up are previous and Right and Down are next. In the cards they move to the
    /// neighbouring card by what is drawn (CardGrid), which in the custom order is not the Tab cycle.
    private func navigate(_ command: SwitcherCommand) {
        guard let direction = direction(of: command) else { return }
        guard isCards else {
            handle(direction == .left || direction == .up ? .previous : .next)
            return
        }
        guard !windows.isEmpty else { return }
        let target = CardGrid(count: windows.count).neighbor(of: selectedRow, direction)
        if let position = rowCycle.firstIndex(of: target) {
            selection = SwitcherSelection(count: windows.count, index: position)
        }
        if case .pending = phase {
            showHolding()
        } else {
            panel.select(selectedRow)
        }
    }

    /// Shift plus an arrow: moves the selected window in a sticky custom session (ADR 0005), a card or a grid row in
    /// the card view and a row in the list. In any other session it is the plain arrow.
    private func moveOrNavigate(_ command: SwitcherCommand) {
        guard phase == .sticky, session.order == .custom, let direction = direction(of: command) else {
            switch command {
            case .moveUp: navigate(.up)
            case .moveDown: navigate(.down)
            case .moveLeft: navigate(.left)
            default: navigate(.right)
            }
            return
        }
        let columns = CardGrid(count: windows.count).columns
        switch direction {
        case .left: moveSelected(by: -1)
        case .right: moveSelected(by: 1)
        case .up: moveSelected(by: isCards ? -columns : -1)
        case .down: moveSelected(by: isCards ? columns : 1)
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

    /// Rebuilds the list with the same settings, on the screen the panel is already on. The selection
    /// keeps its index, clamped to the rows that remain. With no rows left, the panel shows its message.
    /// In the custom order the selection follows the selected window when it is still listed.
    private func reloadAfterAction() {
        reloadPending = false
        guard phase != .idle else { return }
        let index = selection.index
        let keptID = session.order == .custom ? selectedWindow?.candidate.id : nil
        load(on: listingScreen)
        selection = SwitcherSelection(count: windows.count, index: index)
        if let keptID, let position = cyclePosition(ofWindow: keptID) {
            selection = SwitcherSelection(count: windows.count, index: position)
        }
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

    private var selectedRow: Int {
        rowCycle.indices.contains(selection.index) ? rowCycle[selection.index] : 0
    }

    private var selectedWindow: SwitchableWindow? {
        windows.indices.contains(selectedRow) ? windows[selectedRow] : nil
    }

    /// The cycle position of the window with `id`, or nil when it is not listed.
    private func cyclePosition(ofWindow id: UInt32) -> Int? {
        guard let row = windows.firstIndex(where: { $0.candidate.id == id }) else { return nil }
        return rowCycle.firstIndex(of: row)
    }

    /// Moves the selected window `offset` rows in the custom order (ADR 0005). Recency does not change, so the
    /// selection stays on the moved window. At the top or bottom, or where rows have no slot, nothing moves.
    private func moveSelected(by offset: Int) {
        guard windows.indices.contains(selectedRow + offset) else { return }
        moveRow(from: selectedRow, to: selectedRow + offset)
    }

    /// Moves the window in row `from` to row `to` in the custom order (ADR 0005). Used by Shift+Up/Down (moveSelected)
    /// and by a drag in the panel (HopPanelView.onMove), so both change the stored slots the same way. Only a visible
    /// session moves rows; an idle or pending session, or any other order, does nothing. The selection stays on the
    /// moved window. Recency does not change.
    private func moveRow(from: Int, to: Int) {
        guard phase == .sticky || phase == .holding, session.order == .custom else { return }
        guard let placement = customPlacement, windows.indices.contains(from) else { return }
        let target = windows[from]
        let moved = placement.arrangement.moving(from: from, to: to, rowSlots: placement.rowSlots)
        guard moved != placement.arrangement else { return }
        arrangement.save(moved)
        layoutCustomRows()
        if let position = cyclePosition(ofWindow: target.candidate.id) {
            selection = SwitcherSelection(count: windows.count, index: position)
        }
        presentPanel()
    }

    /// Places the listed windows (recentWindows) into the stored slots. The rows follow the slots, new windows go to the
    /// bottom, and the cycle is the recency order of the same windows. The arrangement is saved when matching changed it.
    private func layoutCustomRows() {
        // The raw window title, not the one-line form the row shows, so one window always matches the same entry.
        let entries = recentWindows.map { window in
            WindowArrangement.ArrangementEntry(app: window.candidate.bundleID ?? window.appName, title: window.candidate.title)
        }
        let placement = arrangement.current.placing(entries)
        arrangement.save(placement.arrangement)
        customPlacement = placement
        windows = placement.displayOrder.compactMap { recentWindows.indices.contains($0) ? recentWindows[$0] : nil }
        rowCycle = ArrangedCycle.rowOrder(
            recencyIDs: recentWindows.map { $0.candidate.id },
            rowIDs: windows.map { $0.candidate.id }
        )
    }

    // MARK: Session state changes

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
        let content = HopPanelContent.make(
            windows: windows,
            selectedIndex: selectedRow,
            message: message,
            screen: screen,
            screens: listingScreens,
            showsAllScreens: session.screenScope == .allScreens,
            needsAccessibility: needsAccessibility,
            layout: HopLayout(settings: session),
            notice: notice,
            allowsReorder: session.order == .custom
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
        rowCycle = []
        recentWindows = []
        customPlacement = nil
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
        // With Hint letters off, no letter is registered, so Option+letter reaches the app underneath.
        let letters = session.showHintLetters ? HintAssigner.letters(count: windows.count) : []
        onHoldSessionChanged?(true, letters)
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
        rowCycle = []
        customPlacement = nil
        let snapshot = WindowProvider.snapshot()
        // An empty snapshot means Accessibility is off or the read failed; keep the recency list in that case.
        if !snapshot.isEmpty {
            mru.prune(keeping: Set(snapshot.map { $0.candidate.id }))
        }

        // The screen is set before the trust check so the panel can still show the "grant Accessibility"
        // message. Without a screen, showPanel draws nothing and every trigger looks dead.
        guard let screen = fixedScreen ?? WindowProvider.screenUnderPointer() else {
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
        recentWindows = recent
        switch session.order {
        case .recentlyUsed:
            windows = recent
        case .byApp:
            windows = AppGrouping.groupedByApp(recent) { $0.candidate.processID }
        case .custom:
            layoutCustomRows()
        }
        // Every order except custom visits the rows in their listed order, so the cycle is the identity.
        if session.order != .custom {
            rowCycle = windows.indices.map { $0 }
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

    /// Records the focused window of the frontmost app before a session lists windows. Moving between windows of
    /// one app (a popup and its parent, for example) does not activate the app, so this is the only point that
    /// records the window the user is leaving.
    private func noteFrontmostFocus() {
        guard let frontmost = NSWorkspace.shared.frontmostApplication else { return }
        noteActivated(processID: frontmost.processIdentifier)
    }
}
