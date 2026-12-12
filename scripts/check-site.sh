#!/bin/sh
# Checks the static landing page in site/. It runs offline and fetches nothing. scripts/check.sh calls it.
# It checks, in order:
#   1. site/index.html exists and has exactly one <h1>,
#   2. every src= and href= that holds an http(s) URL is a link to github.com/jovylle/macwindowhopper (or a path under
#      it) or to the canonical URL https://jovylle.github.io/macwindowhopper/,
#   3. every <img> has alt=,
#   4. every file the page references under assets/ exists,
#   5. the site folder is under 6 MB,
#   6. every <source> video is an .mp4, and no <video> sets src=,
#   7. no <script> has a src.
# It also prints the other http(s) URLs in the page (JSON-LD and the Open Graph image) so a reviewer can read them.
# It prints one line per rule and exits 1 if any rule failed, 0 otherwise.
#
# Gotchas:
# - These are grep patterns, not an HTML parser. The page is joined into one line first, so a tag that spans lines is
#   still matched whole. A tag written with single quotes around an attribute is not matched; the page uses double quotes.
# - The external-URL rule applies to src= and href= only. The JSON-LD @context and the og:image content are listed for
#   review, not enforced here.
# - Pipelines that find nothing return 1. Each one ends in "|| true" so set -e does not stop the script.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SITE=site
PAGE="$SITE/index.html"
MAX_KIB=6144
FAILURES=0
fail() {
    echo "FAIL: $1" >&2
    FAILURES=$((FAILURES + 1))
}
pass() {
    echo "ok: $1"
}

if [ ! -f "$PAGE" ]; then
    echo "FAIL: $PAGE does not exist" >&2
    exit 1
fi

FLAT="$(tr '\n' ' ' < "$PAGE")"

echo "== site/index.html"

# 1. One h1.
h1_count="$(printf '%s\n' "$FLAT" | grep -o '<h1[ >]' | wc -l | tr -d ' ' || true)"
if [ "$h1_count" = "1" ]; then
    pass "exactly one <h1>"
else
    fail "expected exactly one <h1>, found $h1_count"
fi

# 2. External links in src= and href= (github.com/jovylle/macwindowhopper and the canonical URL only).
allowed='^(src|href)="(https://github\.com/jovylle/macwindowhopper([/#?][^"]*)?|https://jovylle\.github\.io/macwindowhopper/)"$'
attrs="$(printf '%s\n' "$FLAT" | grep -oE '(src|href)="https?://[^"]*"' || true)"
bad_links="$(printf '%s\n' "$attrs" | grep -vE "$allowed" | grep . || true)"
if [ -z "$bad_links" ]; then
    pass "every src= and href= URL is a jovylle/macwindowhopper GitHub link or the canonical URL"
else
    fail "src= or href= points to another http(s) URL:
$bad_links"
fi

# 3. Every <img> has alt=.
imgs="$(printf '%s\n' "$FLAT" | grep -o '<img[^>]*>' || true)"
no_alt="$(printf '%s\n' "$imgs" | grep -v ' alt="' | grep . || true)"
if [ -z "$no_alt" ]; then
    pass "every <img> has alt="
else
    fail "an <img> has no alt=:
$no_alt"
fi

# 4. Every file referenced under assets/ exists (relative to site/).
refs="$(printf '%s\n' "$FLAT" | grep -oE 'assets/[^" >)]+' | sort -u || true)"
missing=""
for ref in $refs; do
    if [ ! -f "$SITE/$ref" ]; then
        missing="$missing
$ref"
    fi
done
if [ -z "$missing" ]; then
    count="$(printf '%s\n' "$refs" | grep -c . || true)"
    pass "all $count file(s) referenced under assets/ exist"
else
    fail "referenced file(s) missing under site/:$missing"
fi

# 5. Folder size.
kib="$(du -sk "$SITE" | awk '{print $1}')"
if [ "$kib" -le "$MAX_KIB" ]; then
    pass "site/ is ${kib} KiB (limit ${MAX_KIB} KiB)"
else
    fail "site/ is ${kib} KiB, over the ${MAX_KIB} KiB (6 MB) limit"
fi

# 6. Video: every <source> is an mp4, and no <video> sets src=.
sources="$(printf '%s\n' "$FLAT" | grep -o '<source[^>]*>' || true)"
if [ -z "$sources" ]; then
    fail "no <source> element found for the video"
else
    not_mp4="$(printf '%s\n' "$sources" | grep -v '\.mp4"' | grep . || true)"
    if [ -z "$not_mp4" ]; then
        pass "the video <source> is an .mp4 file"
    else
        fail "a video <source> is not an .mp4 file:
$not_mp4"
    fi
fi
video_src="$(printf '%s\n' "$FLAT" | grep -o '<video[^>]*src=' || true)"
if [ -z "$video_src" ]; then
    pass "<video> uses <source> children, not src="
else
    fail "<video> sets src= directly; use a <source> child"
fi

# 7. No script with a src.
script_src="$(printf '%s\n' "$FLAT" | grep -o '<script[^>]*>' | grep ' src=' || true)"
if [ -z "$script_src" ]; then
    pass "no <script> has a src"
else
    fail "a <script> has a src:
$script_src"
fi

# For review: every other http(s) URL in the page.
echo "== http(s) URLs in the page (listed for review)"
printf '%s\n' "$FLAT" | grep -oE 'https?://[^" <>)]*' | sort -u | sed 's/^/  /' || true

if [ "$FAILURES" -gt 0 ]; then
    echo "site: $FAILURES rule(s) failed" >&2
    exit 1
fi
echo "site: all rules passed"
