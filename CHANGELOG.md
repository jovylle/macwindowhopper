# Changelog

## 0.2.0 - 2026-12-12

- Card view: the switcher shows windows as a grid of cards, each with a large icon, the title and the app name. It is
  the default. Settings > Look > View switches back to the list. Arrow keys move between cards as drawn.
- Custom window order: drag windows in the switcher to arrange them, and the order is remembered.
- Settings is split into tabs (Look, Show, Windows, General, About) so every control fits on screen.
- Landing page in `site/` (one static HTML file with inline CSS, no scripts), published to GitHub Pages by
  `.github/workflows/pages.yml`. `scripts/check-site.sh` checks it from `scripts/check.sh`.
- README: a Demo section with the GIF, a link to the full-quality MP4 and a link to the website.
- Removed the search feature (`/`, Option+Tab search mode, `--render-demo --search`).
- Removed the Esc cancel hint from the footer. Escape still cancels.
- Show settings: switch off the header, the hint letters (which also disables jump-by-letter), the app icon, the app
  name, the position glyph, the screen-number chip and the key hints. Each defaults to on; presets do not change them.
- `--render-demo --hide <parts>` previews the panel with parts switched off.
- `--render-demo --selected <n>` and `--rows <n>` put the selection on a row and draw the first n fake rows. Both are
  clamped. Without them the render does not change.
- `scripts/export-demo-frames.sh <out-dir>` writes the demo video frames (fake data, transparent 2x panel PNGs).

## 0.1.0 - 2026-12-04

First public release.

- Option+Tab window switcher for the windows on the current screen, with a hold session and a quick press.
- Hop Hints panel: a hint letter per window, a position glyph, and a footer of keys.
- Close a window (Backspace) or quit its app (Shift+Backspace) from the list.
- Most recently used order, or grouped by app.
- Hotkey fallback for Option+Tab while Secure Event Input is on (not yet verified on a real Mac).
- Option+Shift+V and `macwindowhopper://` links for switch, settings, diagnostics and report.
- Settings window: launch at login, screens, excluded apps, quick-press delay, hold key, theme, row density.
- Diagnostics window with a shortcut check and Copy diagnostics.
- Report a problem window. It sends only when you press Send, and only when an endpoint was built in.
- Menu bar only, no Dock icon, no dependencies.
- App icon, `VERSION` file, DMG packaging script, and a CI check.
