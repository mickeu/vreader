#!/usr/bin/env python3
"""Localise the remaining literal UI strings: replace with explicit keys, append
en/zh table entries, then verify."""
import re, glob, os

ZH = {
    "Import Result": "导入结果", "OK": "好", "Search Error": "搜索出错",
    "Profile Error": "配置出错", "Restore from this backup?": "要从这个备份恢复吗？",
    "Delete this backup?": "要删除这个备份吗？", "Error": "出错",
    "Delete Book": "删除书籍", "Text Selection": "文字选择", "Background": "背景",
    "Scroll uses continuous vertical scrolling. Paged uses horizontal page turns.":
        "滚动为连续上下滚动；翻页为左右翻页。",
    "Automatically turn pages at the set interval. Pauses on user interaction.":
        "按设定间隔自动翻页，操作时暂停。",
    "Font Size": "字号", "Line Spacing": "行距", "Font": "字体",
    "Adds extra spacing between CJK characters for improved readability.":
        "为中日韩字符增加额外字距，提升可读性。",
    "Convert Chinese text between Simplified and Traditional scripts.":
        "在简体与繁体之间转换中文文本。",
    "Chinese text conversion is not yet available for this book's format.":
        "该书籍格式暂不支持中文简繁转换。",
    "Not supported for this book's format.": "该书籍格式不支持此功能。",
    "Preview": "预览", "Export": "导出", "EN": "双语对照",
}
EN = {k: k for k in ZH}


def key_for(lit: str) -> str:
    for src, dst in (("existing.", ""),):
        lit = lit.replace(src, dst)
    slug = re.sub(r"[^a-z0-9]+", ".", lit.lower()).strip(".")
    slug = re.sub(r"\.+", ".", slug)
    return "ui." + slug[:60]


repl = {}
for lit in ZH:
    repl[lit] = key_for(lit)

# 1. replace call sites
APIS = ("Text|Label|Button|Section|TextField|Toggle|Picker|navigationTitle|"
        "accessibilityLabel|accessibilityHint|accessibilityValue|sectionHeader|"
        "sectionFooter|confirmationDialog|alert")
count = 0
for f in glob.glob("vreader/**/*.swift", recursive=True):
    s = open(f, encoding="utf-8").read(); o = s
    for lit, k in repl.items():
        esc = re.escape(lit)
        s = re.sub(r'\b(' + APIS + r')\(\s*"' + esc + r'"', lambda m, k=k: f'{m.group(1)}("{k}"', s)
    if s != o:
        open(f, "w", encoding="utf-8").write(s); count += 1
print(f"files changed: {count}")

# 2. append table entries (only for keys actually referenced now)
allsrc = "".join(open(f, encoding="utf-8", errors="ignore").read()
                 for f in glob.glob("vreader/**/*.swift", recursive=True))
for path, table in (("vreader/Resources/en.lproj/Localizable.strings", EN),
                    ("vreader/Resources/zh-Hans.lproj/Localizable.strings", ZH)):
    s = open(path, encoding="utf-8").read().rstrip("\n")
    added = 0
    for lit, k in repl.items():
        if f'"{k}"' in s:
            continue
        if f'"{k}"' not in allsrc:
            continue
        s += f'\n"{k}" = "{table[lit]}";'
        added += 1
    open(path, "w", encoding="utf-8").write(s + "\n")
    print(f"{os.path.basename(path)}: +{added}")
