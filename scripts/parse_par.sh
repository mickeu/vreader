#!/bin/sh
# Parses every Swift file in parallel and records the failures.
#
# One file at a time took over ten minutes under emulation; the frontend is
# mostly waiting on its own startup, so running several at once is the only way
# to get a usable signal in a single pass.
# Resolve the app source dir from this script's own location so the check
# works from any checkout, not one machine's absolute path.
cd "$(dirname "$0")/../vreader" || exit 1
OUT=/tmp/parse_results.txt
: > "$OUT"
xargs -a /tmp/swiftfiles.txt -P 8 -I{} sh -c \
  '/usr/local/swift/bin/swift-frontend -parse "{}" >/dev/null 2>/tmp/pe.txt || { echo "FAIL {}" >> /tmp/parse_results.txt; head -3 /tmp/pe.txt >> /tmp/parse_results.txt; }' 
echo "DONE $(grep -c '^FAIL' /tmp/parse_results.txt) failures" >> "$OUT"
