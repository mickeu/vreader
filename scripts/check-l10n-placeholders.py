"""Fail when a translation loses or reorders its interpolation placeholders.

`\\(x)` is a Swift interpolation the app fills at runtime; `{n}` and `{{k}}`
are format slots. A translation that drops one renders the user an empty hole,
so this compares the placeholder SEQUENCE of every key across en and zh-Hans.
"""
import re, sys

TABLE = 'vreader/Resources/'
PLACEHOLDER = re.compile(r'\\\([^()]*(?:\([^()]*\)[^()]*)*\)|\{\{[^}]*\}\}|%[@lds]')

def load(path):
    out = {}
    for line in open(path, encoding='utf-8'):
        m = re.match(r'^"([^"]+)" = "(.*)";$', line)
        if m:
            out[m.group(1)] = m.group(2)
    return out

en = load(TABLE + 'en.lproj/Localizable.strings')
zh = load(TABLE + 'zh-Hans.lproj/Localizable.strings')

problems = 0
for key, english in en.items():
    e = PLACEHOLDER.findall(english)
    z = PLACEHOLDER.findall(zh.get(key, ''))
    if e != z:
        problems += 1
        print(f'MISMATCH {key}\n  en: {e}\n  zh: {z}')

print(f'RESULT: {len(en)} keys, {problems} placeholder mismatches')
sys.exit(1 if problems else 0)
