#!/usr/bin/env python3
"""CI gate for unlocalized user-visible English in Swift production code.

This intentionally scans only presentation sinks: SwiftUI constructors/modifiers
that render text, explicitly named user-facing text-returning properties, and
known pure-String UI helpers receiving localization-key-shaped literals. It does
not scan arbitrary Swift strings, so CSS/HTML/JS, identifiers, routes, colors,
font stacks, debug text, filenames and model data are out of scope.
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "vreader"

# Direct SwiftUI text presentation APIs. The first argument is a string literal.
VISIBLE_CALL = re.compile(
    r'''\b(?:Text|Label|Button|Toggle|Picker|Section|ProgressView|TextField|SecureField|
    navigationTitle|alert|confirmationDialog|accessibilityLabel|accessibilityHint|ContentUnavailableView)\s*
    \(\s*"((?:\\.|[^"\\])*)"''',
    re.X,
)
# Explicitly user-facing computed/returned copy. Keep this list semantic and
# narrow; adding arbitrary `return "..."` reintroduces the old false positives.
USER_COPY = re.compile(
    r'''\b(?:return|case\s+\.\w+\s*:\s*return)\s*"((?:\\.|[^"\\])*)"'''
)
COPY_CONTEXT = re.compile(
    r'''\b(?:warningMessage|errorMessage|exportMessage|importMessage|statusText|statusLabel|
    phaseLabel|remainingLabel|label|text|readout|emptyState|emptyStateCopy|emptyTitle|
    emptyMessage|emptyDetail|noResults|nothingHere|placeholder|subtitle|banner|toast)\b''',
    re.X,
)
KEY = re.compile(r"[a-z0-9][a-z0-9._-]*\Z")
L10N_KEY = re.compile(r"[a-z][a-z0-9_]*(?:\.[a-z0-9_]+)+\Z")
ENGLISH = re.compile(r"[A-Za-z]{2,}")
# Conditional literal branches frequently bypass direct presentation-sink checks.
# Flag only paired English prose literals; SF Symbols, keys and machine tokens are
# excluded below using the same key rule as normal visible calls.
TERNARY_STRINGS = re.compile(
    r'''\?\s*"((?:\\.|[^"\\])*)"\s*:\s*"((?:\\.|[^"\\])*)"'''
)

# Known helpers whose named String arguments are rendered verbatim. A localized
# key passed as a literal here bypasses SwiftUI's LocalizedStringKey overload and
# therefore appears to users as the internal key name.
PURE_STRING_HELPER_ARGUMENT = re.compile(
    r'''\b(?:section|chip|row|cell|iconButton|insetBar|DiagnosticsChip|Option|Step|ChatCitation)\s*\(
    (?:(?!\n).)*?\b(?:label|title|detail|text|placeholder|message|subtitle|sub|value)\s*:\s*
    "([a-z][a-z0-9_]*(?:\.[a-z0-9_]+)+)"''',
    re.X,
)

# Required visible technical designations. Values are file:line -> rationale;
# this is deliberately empty unless a user-visible term truly must stay English.
ALLOW: dict[str, str] = {}
# Literal localization-key arguments intentionally passed to a known pure-String
# helper. Keep empty by default; every exception needs a concrete reason.
BARE_KEY_ALLOW: dict[str, str] = {}

problems: list[tuple[str, str]] = []
for path in SOURCE.rglob("*.swift"):
    if "Tests" in path.parts or "/Tests/" in str(path):
        continue
    lines = path.read_text(encoding="utf-8").splitlines()
    for line_no, line in enumerate(lines, 1):
        matches = list(VISIBLE_CALL.finditer(line))
        # A plain return is a candidate only in an explicitly named UI-copy
        # declaration inside the presentation layer, avoiding service prompts,
        # CSS/HTML payloads and internal model strings.
        if 'Views' in path.parts and COPY_CONTEXT.search(line):
            matches += list(USER_COPY.finditer(line))
        for match in matches:
            value = match.group(1)
            if not ENGLISH.search(value) or KEY.fullmatch(value):
                continue
            location = f"{path.relative_to(ROOT)}:{line_no}"
            if location in ALLOW:
                continue
            problems.append((location, value))
        # Inspect both branches. This is deliberately a default-fail guard:
        # conditional copy is easy to miss because neither branch must be the
        # first argument to a SwiftUI constructor.
        if 'Views' in path.parts and COPY_CONTEXT.search(line):
            for match in TERNARY_STRINGS.finditer(line):
                for value in match.groups():
                    if not ENGLISH.search(value) or KEY.fullmatch(value):
                        continue
                    location = f"{path.relative_to(ROOT)}:{line_no}"
                    if location not in ALLOW:
                        problems.append((location, value))

bare_key_problems: list[tuple[str, str]] = []
for path in SOURCE.rglob("*.swift"):
    if "Tests" in path.parts or "/Tests/" in str(path):
        continue
    for line_no, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        for match in PURE_STRING_HELPER_ARGUMENT.finditer(line):
            value = match.group(1)
            location = f"{path.relative_to(ROOT)}:{line_no}"
            if location not in BARE_KEY_ALLOW:
                bare_key_problems.append((location, value))

if problems or bare_key_problems:
    if problems:
        print("Hard-coded user-visible English found:")
        for location, value in problems:
            print(f'  {location}: "{value}"')
    if bare_key_problems:
        print("Localization keys passed to known pure-String UI helpers:")
        for location, value in bare_key_problems:
            print(f'  {location}: "{value}" (wrap with String(localized:))')
    sys.exit(1)
print("RESULT: 0 unapproved hard-coded user-visible English literals or bare localization-key helper arguments")
