#!/bin/sh
# Renders the README screenshots into assets/screenshots/ with the demo flags. Fake data only: the renderers read no
# windows, no preferences and no running apps, take no screenshot of the desktop and never start the app.
# Builds into .build-check first, then runs that binary. Run it again after a visual change.
#
# Gotchas:
# - It never uses build/MacWindowHopper.app. The binary is .build-check/release/MacWindowHopper only.
# - The demo renders are 2x PNGs. There is no 1x flag, so a file over 300 KB is reported, not shrunk.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release -Xswiftc -warnings-as-errors --scratch-path .build-check
BIN="$ROOT/.build-check/release/MacWindowHopper"
OUT="$ROOT/assets/screenshots"
mkdir -p "$OUT"

"$BIN" --render-demo "$OUT/hop-hints-dark.png" --dark
"$BIN" --render-demo "$OUT/hop-hints-light.png" --light
"$BIN" --render-demo "$OUT/trim-minimal.png" --dark --hide header,hints,icon,appname,glyph,chip,footer
"$BIN" --render-demo-settings "$OUT/settings-dark.png" --dark
"$BIN" --render-demo-settings "$OUT/settings-light.png" --light
"$BIN" --render-demo-settings "$OUT/look-dark.png" --section look --dark
"$BIN" --render-demo-settings "$OUT/look-light.png" --section look --light
for preset in hop compact mono ocean paper neon; do
    "$BIN" --render-demo "$OUT/preset-$preset-dark.png" --preset "$preset" --dark
done
"$BIN" --render-demo-diagnostics "$OUT/diagnostics.png"
"$BIN" --render-demo-diagnostics "$OUT/diagnostics-secure-input.png" --secure-input
"$BIN" --render-demo-report "$OUT/report.png"

LIMIT=307200
for file in "$OUT"/*.png; do
    bytes="$(wc -c < "$file" | tr -d '[:space:]')"
    if [ "$bytes" -gt "$LIMIT" ]; then
        echo "capture: NOTE $file is $bytes bytes, over 300 KB (demo renders have no 1x flag)"
    else
        echo "capture: $file $bytes bytes"
    fi
done
