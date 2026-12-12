// AppSettings.swift
// The settings model: one value holding every user setting, with its defaults. It is pure data: no AppKit, no
// UserDefaults. The app's SettingsStore reads and writes it; this file only says what the values are, how they
// decode, and how they map to WindowFilterOptions.
//
// Gotchas:
// - Decoding is resilient. A missing key, an unknown key, or a value of the wrong type falls back to the
//   default for that field. An unknown enum raw value also falls back. Nothing in a stored file can make
//   decoding fail.
// - Out-of-range numbers are clamped, both in init and on assignment (showDelayMilliseconds 0...500).
// - Raw values of the enums are stored in UserDefaults and in JSON. Do not rename them.
// - The defaults are the out-of-the-box behavior. With defaults, WindowFilterOptions and the switcher behave
//   exactly as they did before settings existed (see AppSettingsTests).
// - viewStyle defaults to cards (the grid). A stored list stays a list. A missing or unknown value reads as cards, so
//   an existing user sees the card view after updating; Settings > Look > View switches back.
// - lookPreset defaults to hop when it is missing, so an existing user keeps their theme, density and toggles and
//   reads as Hop. isCustomized is computed from them; nothing is migrated or rewritten.
// - applying(_:) sets the four appearance fields from the preset. The individual fields stay editable afterwards.
// - The Show toggles (showHeader, showHintLetters, showAppIcon, showScreenChip, showKeyHints) are not part of a
//   look. applying(_:) never changes them and isCustomized ignores them. Each one defaults to true and reads as true
//   when missing. PanelLayout (same folder) turns them into the panel's rows and height.

public struct AppSettings: Equatable, Codable, Sendable {
    public enum WindowOrder: String, Codable, CaseIterable, Sendable {
        /// Most recently used first (MRUOrdering). The default.
        case recentlyUsed
        /// Windows grouped by app; apps ordered by their most recent window, windows inside by recency.
        case byApp
        /// Rows keep the owner's arrangement (fixed slots, see ADR 0005). Option+Tab still cycles by recency.
        case custom
    }

    public enum ViewStyle: String, Codable, CaseIterable, Sendable {
        /// A grid of cards: a big icon, the title and the app name on each (CardGrid). The default.
        case cards
        /// One window per row, in a vertical list.
        case list
    }

    public enum HoldModifier: String, Codable, CaseIterable, Sendable {
        case option
        case control

        /// The name shown in the menu and the settings window.
        public var displayName: String {
            switch self {
            case .option: return "Option"
            case .control: return "Control"
            }
        }
    }

    public enum Theme: String, Codable, CaseIterable, Sendable {
        case system
        case dark
        case light
    }

    public enum Density: String, Codable, CaseIterable, Sendable {
        /// 44 pt rows. The default.
        case regular
        /// 36 pt rows.
        case compact
    }

    /// The quick-press delay range, in milliseconds.
    public static let showDelayRange: ClosedRange<Int> = 0...500
    public static let defaultShowDelayMilliseconds = 100

    /// The out-of-the-box settings.
    public static let defaults = AppSettings()

    // General
    public var launchAtLogin: Bool
    public var showMenuBarIcon: Bool

    // Windows
    public var includeMinimized: Bool
    public var includeHidden: Bool
    public var includeFullscreen: Bool
    /// This screen (the default) or all screens. The panel opens on the pointer's screen either way.
    public var screenScope: ScreenScope
    public var excludedBundleIDs: Set<String>
    public var order: WindowOrder
    /// Cards (the default) or the list. A look still sets the colors, density and parts; this sets the shape.
    public var viewStyle: ViewStyle

    // Behavior
    /// How long Option+Tab waits before the panel shows. Clamped to `showDelayRange`.
    public var showDelayMilliseconds: Int {
        didSet { showDelayMilliseconds = Self.clampDelay(showDelayMilliseconds) }
    }
    public var holdModifier: HoldModifier

    // Appearance
    /// The look the user picked. Choosing it sets theme, density, showPositionGlyph and showAppName (`applying`).
    /// Editing one of those afterwards keeps this value and makes `isCustomized` true.
    public var lookPreset: LookPreset
    public var theme: Theme
    public var density: Density
    public var showPositionGlyph: Bool
    public var showAppName: Bool

    // Show: each piece of the panel can be switched off. Presets do not change these.
    /// The "HOP" header line with the screen name and the window count. Off removes the row.
    public var showHeader: Bool
    /// The hint keycaps. Off also disables jump-by-letter: Hop Hints letters and Option+letter do nothing.
    public var showHintLetters: Bool
    public var showAppIcon: Bool
    /// The screen-number chip. Only drawn when All screens lists more than one screen.
    public var showScreenChip: Bool
    /// The key hints line at the bottom. Off removes the footer, except when it carries a notice.
    public var showKeyHints: Bool

    public init(
        launchAtLogin: Bool = false,
        showMenuBarIcon: Bool = true,
        includeMinimized: Bool = false,
        includeHidden: Bool = false,
        includeFullscreen: Bool = true,
        screenScope: ScreenScope = .currentScreen,
        excludedBundleIDs: Set<String> = [],
        order: WindowOrder = .recentlyUsed,
        viewStyle: ViewStyle = .cards,
        showDelayMilliseconds: Int = AppSettings.defaultShowDelayMilliseconds,
        holdModifier: HoldModifier = .option,
        lookPreset: LookPreset = LookPreset.defaultPreset,
        theme: Theme = .system,
        density: Density = .regular,
        showPositionGlyph: Bool = true,
        showAppName: Bool = true,
        showHeader: Bool = true,
        showHintLetters: Bool = true,
        showAppIcon: Bool = true,
        showScreenChip: Bool = true,
        showKeyHints: Bool = true
    ) {
        self.launchAtLogin = launchAtLogin
        self.showMenuBarIcon = showMenuBarIcon
        self.includeMinimized = includeMinimized
        self.includeHidden = includeHidden
        self.includeFullscreen = includeFullscreen
        self.screenScope = screenScope
        self.excludedBundleIDs = excludedBundleIDs
        self.order = order
        self.viewStyle = viewStyle
        self.showDelayMilliseconds = Self.clampDelay(showDelayMilliseconds)
        self.holdModifier = holdModifier
        self.lookPreset = lookPreset
        self.theme = theme
        self.density = density
        self.showPositionGlyph = showPositionGlyph
        self.showAppName = showAppName
        self.showHeader = showHeader
        self.showHintLetters = showHintLetters
        self.showAppIcon = showAppIcon
        self.showScreenChip = showScreenChip
        self.showKeyHints = showKeyHints
    }

    /// True when the appearance values differ from the selected look's definition: the user changed one of them
    /// after picking the look. Computed, never stored. A user with no stored look reads as Hop, so a stored theme
    /// or density that differs from Hop counts as customized, and their values are kept as they were.
    public var isCustomized: Bool {
        let definition = lookPreset.definition
        return theme != definition.theme
            || density != definition.density
            || showPositionGlyph != definition.showPositionGlyph
            || showAppName != definition.showAppName
    }

    /// A copy with `preset` selected and its theme, density, glyph and app name applied. Every other field is kept.
    public func applying(_ preset: LookPreset) -> AppSettings {
        let definition = preset.definition
        var next = self
        next.lookPreset = preset
        next.theme = definition.theme
        next.density = definition.density
        next.showPositionGlyph = definition.showPositionGlyph
        next.showAppName = definition.showAppName
        return next
    }

    /// The window filter settings this value implies. Everything else in WindowFilterOptions keeps its default.
    public var filterOptions: WindowFilterOptions {
        WindowFilterOptions(
            screenScope: screenScope,
            includeMinimized: includeMinimized,
            includeHidden: includeHidden,
            includeFullscreen: includeFullscreen,
            excludedBundleIDs: excludedBundleIDs
        )
    }

    /// Clamps a delay into `showDelayRange`.
    public static func clampDelay(_ milliseconds: Int) -> Int {
        min(max(milliseconds, showDelayRange.lowerBound), showDelayRange.upperBound)
    }

    // MARK: Codable

    private enum CodingKeys: String, CodingKey {
        case launchAtLogin, showMenuBarIcon
        case includeMinimized, includeHidden, includeFullscreen, screenScope, excludedBundleIDs, order, viewStyle
        case showDelayMilliseconds, holdModifier
        case lookPreset, theme, density, showPositionGlyph, showAppName
        case showHeader, showHintLetters, showAppIcon, showScreenChip, showKeyHints
    }

    /// Reads each field on its own. A field that is missing, of the wrong type, or has an unknown raw value
    /// takes its default. Unknown keys are ignored.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = AppSettings.defaults
        self.init(
            launchAtLogin: Self.value(Bool.self, .launchAtLogin, in: container) ?? fallback.launchAtLogin,
            showMenuBarIcon: Self.value(Bool.self, .showMenuBarIcon, in: container) ?? fallback.showMenuBarIcon,
            includeMinimized: Self.value(Bool.self, .includeMinimized, in: container) ?? fallback.includeMinimized,
            includeHidden: Self.value(Bool.self, .includeHidden, in: container) ?? fallback.includeHidden,
            includeFullscreen: Self.value(Bool.self, .includeFullscreen, in: container) ?? fallback.includeFullscreen,
            screenScope: Self.enumValue(ScreenScope.self, .screenScope, in: container) ?? fallback.screenScope,
            excludedBundleIDs: Self.value(Set<String>.self, .excludedBundleIDs, in: container)
                ?? fallback.excludedBundleIDs,
            order: Self.enumValue(WindowOrder.self, .order, in: container) ?? fallback.order,
            viewStyle: Self.enumValue(ViewStyle.self, .viewStyle, in: container) ?? fallback.viewStyle,
            showDelayMilliseconds: Self.value(Int.self, .showDelayMilliseconds, in: container)
                ?? fallback.showDelayMilliseconds,
            holdModifier: Self.enumValue(HoldModifier.self, .holdModifier, in: container) ?? fallback.holdModifier,
            lookPreset: Self.enumValue(LookPreset.self, .lookPreset, in: container) ?? fallback.lookPreset,
            theme: Self.enumValue(Theme.self, .theme, in: container) ?? fallback.theme,
            density: Self.enumValue(Density.self, .density, in: container) ?? fallback.density,
            showPositionGlyph: Self.value(Bool.self, .showPositionGlyph, in: container)
                ?? fallback.showPositionGlyph,
            showAppName: Self.value(Bool.self, .showAppName, in: container) ?? fallback.showAppName,
            showHeader: Self.value(Bool.self, .showHeader, in: container) ?? fallback.showHeader,
            showHintLetters: Self.value(Bool.self, .showHintLetters, in: container) ?? fallback.showHintLetters,
            showAppIcon: Self.value(Bool.self, .showAppIcon, in: container) ?? fallback.showAppIcon,
            showScreenChip: Self.value(Bool.self, .showScreenChip, in: container) ?? fallback.showScreenChip,
            showKeyHints: Self.value(Bool.self, .showKeyHints, in: container) ?? fallback.showKeyHints
        )
    }

    private static func value<T: Decodable>(
        _ type: T.Type,
        _ key: CodingKeys,
        in container: KeyedDecodingContainer<CodingKeys>
    ) -> T? {
        try? container.decodeIfPresent(T.self, forKey: key)
    }

    private static func enumValue<T: RawRepresentable>(
        _ type: T.Type,
        _ key: CodingKeys,
        in container: KeyedDecodingContainer<CodingKeys>
    ) -> T? where T.RawValue == String {
        guard let raw = value(String.self, key, in: container) else { return nil }
        return T(rawValue: raw)
    }
}
