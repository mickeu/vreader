#!/bin/sh
# Parses every Swift file in the reader and writes the failures to a log.
# Runs in the background so a long check never blocks a conversation turn.
# Resolve the app source dir from this script's own location so the check
# works from any checkout, not one machine's absolute path.
cd "$(dirname "$0")/../vreader" || exit 1
OUT=/tmp/parse_all.txt
: > "$OUT"
fail=0
total=0
for f in $(rg --files -g '*.swift' .); do
  total=$((total + 1))
  if ! /usr/local/swift/bin/swift-frontend -parse "$f" >/dev/null 2>/tmp/parse_one.txt; then
    echo "FAIL $f" >> "$OUT"
    head -3 /tmp/parse_one.txt >> "$OUT"
    fail=$((fail + 1))
  fi
done
echo "TOTAL=$total FAILED=$fail" >> "$OUT"
