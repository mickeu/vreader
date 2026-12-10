#!/bin/sh
# CI guard: visible SwiftUI foregrounds must be semantic unless a reviewed
# exception is listed with an explicit opaque backing reason in the allowlist.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
allow="$root/scripts/semantic-contrast-allowlist.txt"
tmp=${TMPDIR:-/tmp}/vreader-semantic-contrast.$$
trap 'rm -f "$tmp"' EXIT
rg -n --glob '*.swift' \
  'foregroundStyle\(\.(white|black|tertiary)\)|foregroundColor\(\.(white|black|tertiary)\)' \
  "$root/vreader" | sed "s|$root/||" > "$tmp" || true
while IFS= read -r hit; do
  key=$(printf '%s\n' "$hit" | cut -d: -f1-2)
  if ! rg -Fxq "$key" "$allow"; then
    echo "$hit" >&2
    exit 1
  fi
done < "$tmp"
# Transparent/glass reader surfaces must resolve tokens through the active
# SwiftUI appearance, never the persisted light-paper value directly.
if rg -n --glob '*.swift' 'theme: settingsStore\.effectiveTheme[),]' \
  "$root/vreader/Views/Reader"; then
  echo 'Reader sheet/chrome theme must use effectiveTheme(for: colorScheme).' >&2
  exit 1
fi
