#!/bin/sh
# Writes the frames for the demo video into <out-dir>: the Hop Hints panel with fake windows and the selection on
# different rows, one file per look, the minimal and glyph-off panels, the Look section, the two Diagnostics renders
# and the report. Fake data only: the renderers read no windows, no preferences and no running apps, take no
# screenshot and never start the app. Builds into .build-check first, then runs that binary, as
# capture-demo-screenshots.sh does. Prints one line per file with its pixel size and its bytes.
#
# Usage: scripts/export-demo-frames.sh [--force] <out-dir>
#   <out-dir> is created when it is missing. A path inside this repository is refused unless it is under /tmp (or
#   /private/tmp) or --force is given. The file names are fixed, so running it again rewrites the same files.
#
# Gotchas:
# - It never uses build/MacWindowHopper.app. The binary is .build-check/release/MacWindowHopper only.
# - The file names are fixed. Files left in <out-dir> from an older run stay there; nothing is deleted.
# - The sel frames pass --rows 6 as the video brief asks. The renderer's default is every fake row (8 on one screen),
#   so the default render is not one of these frames.
# - Sizes come from sips (macOS). The renders are 2x PNGs with no 1x option.
# - The <out-dir> path is read before the script changes to the repository root, so a relative path is relative to
#   the directory you run it from.

set -eu

FORCE=0
if [ "${1:-}" = "--force" ]; then
    FORCE=1
    shift
fi
if [ "$#" -ne 1 ] || [ -z "$1" ]; then
    echo "usage: scripts/export-demo-frames.sh [--force] <out-dir>" >&2
    exit 2
fi
case "$1" in
    /*) WANT="$1" ;;
    *) WANT="$PWD/$1" ;;
esac

ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"

case "$WANT" in
    /tmp/*|/private/tmp/*) UNDER_TMP=1 ;;
    *) UNDER_TMP=0 ;;
esac
case "$WANT" in
    "$ROOT"|"$ROOT"/*)
        if [ "$UNDER_TMP" -eq 0 ] && [ "$FORCE" -eq 0 ]; then
            echo "export: refusing to write inside the repository ($WANT). Use a path under /tmp, or pass --force." >&2
            exit 2
        fi
        ;;
esac

cd "$ROOT"
swift build -c release -Xswiftc -warnings-as-errors --scratch-path .build-check
BIN="$ROOT/.build-check/release/MacWindowHopper"

if [ -e "$WANT" ] && [ ! -d "$WANT" ]; then
    echo "export: $WANT exists and is not a directory" >&2
    exit 2
fi
mkdir -p "$WANT"
OUT="$(cd "$WANT" && pwd -P)"

# render <command> <file name> <demo flags...>: one PNG, then one line with its size and bytes.
render() {
    cmd="$1"
    name="$2"
    shift 2
    if ! "$BIN" "$cmd" "$OUT/$name" "$@" >/dev/null; then
        echo "export: FAILED $name ($cmd)" >&2
        exit 1
    fi
    size="$(sips -g pixelWidth -g pixelHeight "$OUT/$name" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w"x"h}')"
    bytes="$(wc -c < "$OUT/$name" | tr -d '[:space:]')"
    echo "export: $name ${size} px, ${bytes} bytes"
}

count=0
for i in 0 1 2 3; do
    render --render-demo "panel-dark-sel$i.png" --dark --rows 6 --selected "$i"
    count=$((count + 1))
done
render --render-demo "panel-dark-rows3.png" --dark --rows 3 --selected 1
count=$((count + 1))
for preset in hop compact mono ocean paper neon; do
    render --render-demo "preset-$preset-dark.png" --dark --preset "$preset" --selected 1
    count=$((count + 1))
done
render --render-demo "panel-minimal.png" --dark --hide header,hints,icon,appname,glyph,chip,footer --selected 1
count=$((count + 1))
render --render-demo "panel-glyphoff.png" --dark --hide glyph --selected 1
count=$((count + 1))
render --render-demo-settings "settings-look-dark.png" --section look --dark
count=$((count + 1))
render --render-demo-diagnostics "diagnostics-ok.png"
count=$((count + 1))
render --render-demo-diagnostics "diagnostics-secure.png" --secure-input
count=$((count + 1))
render --render-demo-report "report.png"
count=$((count + 1))

echo "export: $count files in $OUT"
