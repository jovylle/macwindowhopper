#!/bin/sh
# The one check for this repository. It runs, in order:
#   1. the release build with warnings as errors,
#   2. the unit tests,
#   3. static rules: Core stays pure, no unsafe constructs, no force unwraps (heuristic), no AI attribution in
#      tracked files, no file over 1 MB under Sources, Tests or docs, a "Gotchas:" header in every Swift source,
#      and `sh -n` on every shell script,
#   4. the landing page rules for site/ (scripts/check-site.sh).
# Each failed rule prints a FAIL line with the matches. The script exits 1 if anything failed, 0 otherwise.
#
# Gotchas:
# - Builds and tests use the .build-check and .build-check-test scratch paths. This never touches build/ or the
#   app that may be running from it.
# - The static rules are grep and awk patterns, not a parser. The force-unwrap rule skips lines with a double quote
#   (string literals), so it can miss a force unwrap on such a line. Read the rule before you trust a silent pass.
# - This file names the banned words itself, so it is excluded from the attribution rule.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FAILURES=0
fail() {
    echo "FAIL: $1" >&2
    FAILURES=$((FAILURES + 1))
}
pass() {
    echo "ok: $1"
}

echo "== 1. build (release, warnings as errors)"
if ! swift build -c release -Xswiftc -warnings-as-errors --scratch-path .build-check; then
    echo "FAIL: build did not pass. Fix the errors or warnings above." >&2
    exit 1
fi

echo "== 2. unit tests"
if ! scripts/test.sh --scratch-path .build-check-test; then
    echo "FAIL: unit tests did not pass. Read the failures above." >&2
    exit 1
fi

echo "== 3. static rules"

# Core is pure logic: no UI or system framework imports.
hits="$(grep -rnE '^[[:space:]]*import[[:space:]]+(AppKit|ApplicationServices|SwiftUI|Carbon|IOKit|Cocoa)([[:space:].]|$)' \
    Sources/MacWindowHopperCore || true)"
if [ -n "$hits" ]; then
    fail "Core imports AppKit, ApplicationServices, SwiftUI, Carbon, IOKit or Cocoa:
$hits"
else
    pass "Core imports no UI or system framework"
fi

# Constructs that crash or bypass the type checker.
hits="$(grep -rnE '(^|[^A-Za-z0-9_])try!|(^|[^A-Za-z0-9_])as!|unsafeBitCast|@unchecked|nonisolated\(unsafe\)' \
    Sources Tests || true)"
if [ -n "$hits" ]; then
    fail "banned construct (try!, as!, unsafeBitCast, @unchecked, nonisolated(unsafe)):
$hits"
else
    pass "no try!, as!, unsafeBitCast, @unchecked or nonisolated(unsafe)"
fi

# Force unwrap heuristic: an identifier, ')' or ']' directly followed by '!' (not '!='), in code lines only.
# Lines with a double quote and lines that are comments are skipped; implicitly unwrapped types (String!) match too.
hits="$(grep -rnE --include='*.swift' '[]A-Za-z0-9_)]![^=]|[]A-Za-z0-9_)]!$' Sources Tests 2>/dev/null \
    | grep -v '"' | grep -vE ':[0-9]+:[[:space:]]*//' || true)"
if [ -n "$hits" ]; then
    fail "possible force unwrap (heuristic; use guard or if let):
$hits"
else
    pass "no force-unwrap pattern on lines without string literals (heuristic)"
fi

# No AI attribution in anything git would track (tracked or untracked, not ignored). Binary files are skipped.
hits="$( (git ls-files --cached --others --exclude-standard 2>/dev/null \
        || find . -type f -not -path './.git/*' -not -path './.build*' -not -path './build/*' | sed 's|^\./||') \
    | grep -vE '^scripts/check\.sh$' \
    | while read -r file; do
        [ -f "$file" ] && grep -IinHE 'co-authored-by|generated with|claude|anthropic|chatgpt|openai|copilot|gemini|\bgpt\b' -- "$file" 2>/dev/null || true
    done )"
if [ -n "$hits" ]; then
    fail "AI attribution or AI tool name in a tracked file:
$hits"
else
    pass "no AI attribution or AI tool names in tracked files"
fi

# Files stay small: no file over 1 MiB under Sources, Tests or docs.
hits="$(find Sources Tests docs -type f -size +1048576c 2>/dev/null || true)"
if [ -n "$hits" ]; then
    fail "file over 1 MB:
$hits"
else
    pass "no file over 1 MB under Sources, Tests or docs"
fi

# Every Swift source starts with a comment block that contains "Gotchas:".
missing=""
for file in $(find Sources -name '*.swift'); do
    first="$(head -n 1 "$file")"
    case "$first" in
        //*)
            if ! awk '/^\/\//{ if ($0 ~ /Gotchas:/) ok = 1; next } { exit } END { exit ok ? 0 : 1 }' "$file"; then
                missing="$missing
$file"
            fi
            ;;
        *)
            missing="$missing
$file"
            ;;
    esac
done
if [ -n "$missing" ]; then
    fail "Swift file without a leading comment block containing 'Gotchas:':$missing"
else
    pass "every Swift source in Sources has a header with 'Gotchas:'"
fi

# Shell scripts parse.
bad=""
for file in scripts/*.sh; do
    if ! sh -n "$file" 2>/dev/null; then
        bad="$bad
$file"
    fi
done
if [ -n "$bad" ]; then
    fail "shell syntax error (sh -n):$bad"
else
    pass "every scripts/*.sh passes sh -n"
fi

# Landing page in site/: one h1, external links limited to the project, alt text, referenced files, size, video, scripts.
# The rules live in scripts/check-site.sh, which prints its own ok and FAIL lines.
echo "== 4. landing page (site/)"
if ! scripts/check-site.sh; then
    fail "landing page rules failed. Read the FAIL lines above."
fi

if [ "$FAILURES" -gt 0 ]; then
    echo "check: $FAILURES rule(s) failed" >&2
    exit 1
fi
echo "check: all rules passed"
