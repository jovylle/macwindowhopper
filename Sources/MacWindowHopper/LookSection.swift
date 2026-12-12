// LookSection.swift
// The Look section of the Settings form: a two-column grid of look cards, each with a miniature of the switcher, and
// under the grid a Customize disclosure holding Theme and Row density. The parts of the panel that show (glyph, app
// name, header and so on) are in the Show section (SettingsView.swift).
//
// Gotchas:
// - The View picker (Cards or List) sits above the cards. It sets AppSettings.viewStyle; a look does not change it. The
//   miniatures follow it, so the choice shows at once.
// - A card's button wraps only its face (the miniature, name and tagline). The "Customized" note and its
//   "Reset to preset" button sit beside the card, so no button is nested in another.
// - A look that follows the system theme previews in the Settings window's color scheme. Dark and light looks
//   preview their own theme.
// - Arrow keys move focus between cards, two across. The label is "<name>, <tagline>", with ", selected" on the
//   chosen one.
// - A card calls AppSettings.applying(_:) on the stored settings, so the next switcher session uses it. Editing a
//   Customize control afterwards keeps the look and shows "Customized".

import MacWindowHopperCore
import SwiftUI

/// The sizes of one card, in points. The preview is scaled down from the full panel (LookPreviewView).
enum LookCard {
    static let width: CGFloat = 196
    static let previewBoxHeight: CGFloat = 100
    static let previewWidth: CGFloat = 174
    static let previewHeight: CGFloat = 88
    static let cornerRadius: CGFloat = 10
}

/// The miniature preview, as a SwiftUI view.
struct LookPreviewRepresentable: NSViewRepresentable {
    let look: LookPreset
    let dark: Bool
    let style: AppSettings.ViewStyle

    func makeNSView(context: Context) -> LookPreviewView {
        LookPreviewView(frame: .zero)
    }

    func updateNSView(_ view: LookPreviewView, context: Context) {
        view.configure(look, dark: dark, style: style)
    }
}

struct LookSection: View {
    @ObservedObject var store: SettingsStore
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var focusedLook: LookPreset?

    private static let columns = [
        GridItem(.fixed(LookCard.width), spacing: 12, alignment: .top),
        GridItem(.fixed(LookCard.width), spacing: 12, alignment: .top),
    ]

    var body: some View {
        Section("Look") {
            Picker("View", selection: store.binding(\.viewStyle)) {
                Text("Cards").tag(AppSettings.ViewStyle.cards)
                Text("List").tag(AppSettings.ViewStyle.list)
            }
            .pickerStyle(.segmented)
            LazyVGrid(columns: LookSection.columns, alignment: .leading, spacing: 12) {
                ForEach(LookPreset.allCases, id: \.self) { look in
                    card(look)
                }
            }
            .onMoveCommand(perform: moveFocus)
            DisclosureGroup("Customize") {
                Picker("Theme", selection: store.binding(\.theme)) {
                    ForEach(AppSettings.Theme.allCases, id: \.self) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
                Picker("Row density", selection: store.binding(\.density)) {
                    ForEach(AppSettings.Density.allCases, id: \.self) { density in
                        Text(density.title).tag(density)
                    }
                }
            }
        }
    }

    private func card(_ look: LookPreset) -> some View {
        let selected = store.settings.lookPreset == look
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                store.update { $0 = $0.applying(look) }
            } label: {
                face(look, selected: selected)
            }
            .buttonStyle(.plain)
            .focused($focusedLook, equals: look)
            .accessibilityLabel(accessibilityLabel(look, selected: selected))
            .accessibilityAddTraits(selected ? .isSelected : [])

            if selected && store.settings.isCustomized {
                HStack(spacing: 6) {
                    Text("Customized")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Reset to preset") {
                        store.update { $0 = $0.applying($0.lookPreset) }
                    }
                    .controlSize(.small)
                }
            }
        }
        .frame(width: LookCard.width, alignment: .topLeading)
    }

    private func face(_ look: LookPreset, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LookPreviewRepresentable(look: look, dark: isDark(look), style: store.settings.viewStyle)
                .frame(width: LookCard.previewWidth, height: LookCard.previewHeight)
                .accessibilityHidden(true)
                .frame(width: LookCard.width, height: LookCard.previewBoxHeight)
            .background(
                RoundedRectangle(cornerRadius: LookCard.cornerRadius)
                    .fill(Color.secondary.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: LookCard.cornerRadius)
                    .strokeBorder(selected ? SettingsView.accent : Color.clear, lineWidth: 2)
            )

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(look.displayName)
                        .font(.headline)
                    Text(look.tagline)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(SettingsView.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(.top, 6)
        }
        .frame(width: LookCard.width, alignment: .topLeading)
        .contentShape(Rectangle())
    }

    private func accessibilityLabel(_ look: LookPreset, selected: Bool) -> String {
        "\(look.displayName), \(look.tagline)" + (selected ? ", selected" : "")
    }

    /// A look with a fixed theme previews that theme. A look that follows the system previews the Settings window's
    /// color scheme.
    private func isDark(_ look: LookPreset) -> Bool {
        switch look.definition.theme {
        case .dark: return true
        case .light: return false
        case .system: return colorScheme == .dark
        }
    }

    /// Arrow keys move the focus through the cards, two across. Starts from the focused card, else the chosen one.
    private func moveFocus(_ direction: MoveCommandDirection) {
        let looks = LookPreset.allCases
        let start = focusedLook.flatMap { looks.firstIndex(of: $0) }
            ?? looks.firstIndex(of: store.settings.lookPreset)
            ?? 0
        let step: Int
        switch direction {
        case .left: step = -1
        case .right: step = 1
        case .up: step = -2
        case .down: step = 2
        @unknown default: return
        }
        let next = start + step
        guard looks.indices.contains(next) else { return }
        focusedLook = looks[next]
    }
}
