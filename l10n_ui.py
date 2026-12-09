#!/usr/bin/env python3
"""Sweep ONLY string literals that actually reach the screen.

Heuristic that keeps false positives near zero:
  * the literal sits inside a known UI-rendering call (Text/Label/Button/...),
    OR is assigned to a `title/subtitle/message/header/footer` argument;
  * AND it contains a run of English words (>=2 letters each, >=1 space),
    or is a known short UI word (All/OK/Error/Cancel/Save/...);
  * literals that are pure identifiers, symbols, formats, URLs, hex, or that
    sit next to accessibilityIdentifier/print/logger are dropped.
"""
import re, glob, sys

KEY = re.compile(r"^[a-z][a-zA-Z0-9]*\.[a-zA-Z0-9._]+$")
APIS = ("Text", "Label", "Button", "Section", "TextField", "SecureField",
        "Toggle", "Picker", "Menu", "Link", "Stepper", "Slider",
        "navigationTitle", "accessibilityLabel", "accessibilityHint",
        "accessibilityValue", "confirmationDialog", "alert",
        "sectionHeader", "sectionFooter", "contextMenu")
ARG = ("title", "subtitle", "message", "header", "footer", "label", "placeholder")
SHORT = {"All", "OK", "Error", "Cancel", "Save", "Done", "Delete", "Edit",
         "Close", "Search", "Retry", "Share", "Copy", "Export", "Import",
         "Preview", "Font", "Background", "Select", "Connected", "Syncing…",
         "Retry", "Today", "Yesterday", "Yes", "No", "None", "Other",
         "Chat", "Summarize", "Translate", "Notes", "Highlights", "Bookmarks",
         "Contents", "Reading", "Support", "Theme", "Brightness", "Size",
         "Margin", "Line spacing", "New conversation", "Help & Feedback"}

SKIP_CTX = ("accessibilityIdentifier", "print(", "Logger", "logger", ".log(",
            "XCTAssert", "assert", "seed", "NSLog", "os_log", "URL(string:",
            "Notification.Name", "UserDefaults", "Keychain", "#selector",
            "CFBundle", "@objc", "String(format:", "%.", "en_US_POSIX",
            "imageLiteral", "systemName:", "systemImage:", "DateFormat")


def is_ui_text(lit):
    body = re.sub(r"\\\([^)]*\)", "", lit)
    if not body or len(body) < 2:
        return False
    if lit in SHORT:
        return True
    if not re.search(r"[A-Za-z]{2,}", body):
        return False
    if KEY.match(body):
        return False
    if re.fullmatch(r"[#0-9a-fA-F]{3,8}", body):
        return False
    if re.fullmatch(r"[a-z0-9_.\-]+", body):
        return False
    if re.fullmatch(r"[A-Z][A-Z0-9_]{1,15}", body):
        return False
    if re.fullmatch(r"[A-Za-z]+\d+[A-Za-z0-9\-]*", body):
        return False
    # needs at least two English words, or a capitalised sentence
    words = re.findall(r"[A-Za-z]{2,}", body)
    if len(words) >= 2:
        return True
    return bool(re.fullmatch(r"[A-Z][A-Za-z'’,!? .\-]{3,}", body))


left = []
for f in sorted(glob.glob("vreader/**/*.swift", recursive=True)):
    if "/Tests/" in f or "TestSeeder" in f:
        continue
    s = open(f, encoding="utf-8", errors="ignore").read()
    s = re.sub(r"/\*.*?\*/", "", s, flags=re.S)
    s = re.sub(r"//[^\n]*", "", s)
    for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', s):
        lit = m.group(1)
        if KEY.match(lit) or not is_ui_text(lit):
            continue
        before = s[max(0, m.start() - 90):m.start()]
        before_line = before.splitlines()[-1]
        if any(t in before for t in SKIP_CTX):
            continue
        call = re.search(r"(\w+)\s*\(\s*$", before_line + " ")
        name = call.group(1) if call else ""
        argm = re.search(r"(\w+)\s*:\s*$", before_line + " ")
        argn = argm.group(1) if argm else ""
        if name not in APIS and argn not in ARG and lit not in SHORT:
            continue
        line = s[:m.start()].count("\n") + 1
        left.append((f.replace("vreader/", ""), line, lit))

seen = set()
uniq = []
for f, l, t in left:
    k = (f.split("/")[-1], t)
    if k in seen:
        continue
    seen.add(k)
    uniq.append((f, l, t))

print(f"用户可见的英文文案（去重）: {len(uniq)}")
for f, l, t in uniq:
    print(f"  {f}:{l} | {t}")
sys.exit(1 if uniq else 0)
