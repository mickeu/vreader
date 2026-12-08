#!/bin/sh
# Purpose: Fail the build when a localisation key has no translation.
#
# Every UI string is keyed (`lib.toolbar.import`), never an English literal.
# A key present in en.lproj but missing from zh-Hans.lproj renders as the raw
# key on a Chinese device — exactly the "missing translation" the brief
# forbids. This gate compares the two tables key-for-key.
#
# awk only: busybox sed/comm pipelines hang under iSH when several
# process substitutions run at once.
#
# Usage:  scripts/check-l10n-keys.sh [--quiet]
# Exit:   0 = tables match, 1 = drift, 2 = missing file.

set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
EN="$ROOT/vreader/Resources/en.lproj/Localizable.strings"
ZH="$ROOT/vreader/Resources/zh-Hans.lproj/Localizable.strings"

[ -f "$EN" ] || { echo "error: missing $EN" >&2; exit 2; }
[ -f "$ZH" ] || { echo "error: missing $ZH" >&2; exit 2; }

awk 'FILENAME==ARGV[1] { if (match($0, /^"[^"]*"/)) en[substr($0,2,RLENGTH-2)]=1; next }
     { if (match($0, /^"[^"]*"/)) zh[substr($0,2,RLENGTH-2)]=1 }
     END {
       n=0; status=0
       for (k in en) { n++; if (!(k in zh)) { print "MISSING zh-Hans translation: " k > "/dev/stderr"; status=1 } }
       for (k in zh) { if (!(k in en)) { print "zh-Hans key with no en source: " k > "/dev/stderr"; status=1 } }
       printf "RESULT: %d en keys, status=%d\n", n, status
       exit status
     }' "$EN" "$ZH"
