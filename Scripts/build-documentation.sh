#!/bin/bash
#
# Builds the DocC documentation of IssuerProvisioning.

set -euo pipefail

readonly NAME="IssuerProvisioning"

usage() {
    cat <<EOF
Usage:
  Scripts/build-documentation.sh <output folder>
      Writes $NAME.doccarchive, which opens in Xcode.
  Scripts/build-documentation.sh --site <repository name> <output folder>
      Writes a website for GitHub Pages, served from https://<owner>.github.io/<repository name>/.
EOF
}

fail() { printf 'error: %s\n' "$1" >&2; exit 1; }

site=""
if [ "${1:-}" = "--site" ]; then
    [ $# -ge 2 ] || { usage >&2; fail "--site needs the repository name"; }
    site="$2"; shift 2
fi
[ $# -eq 1 ] || { usage >&2; exit 1; }
output="$1"
[ ! -e "$output" ] || fail "$output already exists"

root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/$NAME-docs.XXXXXX")"
trap 'rm -rf "$work"' EXIT

# Warnings are errors here, so a broken link is never published.
if ! xcodebuild docbuild -project "$root/$NAME.xcodeproj" -scheme "$NAME" -configuration Release \
    -destination "generic/platform=iOS" -derivedDataPath "$work/derived" \
    OTHER_DOCC_FLAGS=--warnings-as-errors > "$work/build.log" 2>&1; then
    grep -E "error:" "$work/build.log" >&2 || tail -n 30 "$work/build.log" >&2
    fail "the documentation cannot be built"
fi
archive="$work/derived/Build/Products/Release-iphoneos/$NAME.doccarchive"
[ -f "$archive/index.html" ] || fail "the documentation was not built"

if [ -z "$site" ]; then
    mkdir -p "$output"
    ditto "$archive" "$output/$NAME.doccarchive"
    exit 0
fi

"$(xcrun --find docc)" process-archive transform-for-static-hosting "$archive" \
    --hosting-base-path "$site" --output-path "$output" > "$work/site.log" 2>&1 \
    || { cat "$work/site.log" >&2; fail "cannot turn the documentation into a website"; }

# The root of the site opens the documentation.
page="/$site/documentation/$(echo "$NAME" | tr '[:upper:]' '[:lower:]')/"
cat > "$output/index.html" <<EOF
<!DOCTYPE html>
<meta charset="utf-8">
<title>$NAME</title>
<meta http-equiv="refresh" content="0; url=$page">
<a href="$page">$NAME documentation</a>
EOF
