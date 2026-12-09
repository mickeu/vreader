#!/usr/bin/env python3
"""Full-sweep localisation audit: every user-visible English literal in Swift
sources that is not routed through a key. Exit 1 when anything is left."""
import re, glob, sys

KEY_RE = re.compile(r"^[a-z][a-zA-Z0-9]*\.[a-zA-Z0-9._]+$")
SKIP_CTX = ("accessibilityIdentifier", "seed", "assert", "print(", "Logger",
            "logger", ".log(", "XCTAssert")


def english(lit):
    body = re.sub(r"\\\([^)]*\)", "", lit)
    body = re.sub(r"%[@d]", "", body)
    if not re.search(r"[A-Za-z]", body):
        return False
    if re.fullmatch(r"[a-z0-9_.\-]+", body) and "." in body:
        return False
    if re.fullmatch(r"[a-z0-9_\-]+", body):
        return False
    if re.fullmatch(r"[A-Z][A-Z0-9_]{1,15}", body):
        return False
    if re.fullmatch(r"[A-Za-z]+\d+[A-Za-z0-9\-]*", body):
        return False
    return True


left = []
for f in sorted(glob.glob("vreader/**/*.swift", recursive=True)):
    if "/Tests/" in f or f.endswith("TestSeeder.swift"):
        continue
    s = open(f, encoding="utf-8", errors="ignore").read()
    s = re.sub(r"/\*.*?\*/", "", s, flags=re.S)
    s = re.sub(r"//.*", "", s)
    for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', s):
        lit = m.group(1)
        if KEY_RE.match(lit) or not english(lit):
            continue
        line = s[:m.start()].count("\n") + 1
        ctx = s[max(0, m.start() - 70):m.start()].splitlines()[-1]
        if any(t in ctx for t in SKIP_CTX):
            continue
        left.append((f.replace("vreader/", ""), line, lit[:70]))

print(f"未汉化的用户可见英文: {len(left)}")
for f, l, t in left[:100]:
    print(f"  {f}:{l} | {t}")
sys.exit(1 if left else 0)