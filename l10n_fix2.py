#!/usr/bin/env python3
"""Localise the remaining user-visible literals — single-pass, linear, no
backtracking-risky regexes (the earlier version catastrophically backtracked on
VReaderApp.swift). Reports progress per file."""
import re, glob, sys

ZH = {
    "New conversation": "新对话",
    "Brightness": "亮度", "Theme": "主题", "Font": "字体",
    "Size": "字号", "Line spacing": "行距", "Margin": "边距",
    "Contents": "目录", "Bookmarks": "书签", "All": "全部",
    "Highlights": "高亮", "Notes": "笔记", "Summarize": "总结",
    "Chat": "对话", "Translate": "翻译", "Reading": "阅读",
    "Support": "支持", "your notes": "你的笔记",
    "your highlights": "你的高亮", "your bookmarks": "你的书签",
    "All Books": "全部书籍", "Share": "分享",
    "Turn on AI": "打开 AI", "Allow data": "允许发送数据",
    "Add provider": "添加服务商", "Pages": "页数",
    "Reading time": "阅读时长", "This session": "本次阅读",
    "Average session": "平均时长", "Actions": "操作",
    "Enter password": "输入密码", "Search in book": "在书中搜索",
    "More": "更多", "System": "系统", "Serif": "衬线",
    "Monospace": "等宽", "Enter API Key": "输入 API 密钥",
    "Connected": "已连接", "Today": "今天", "Yesterday": "昨天",
    "Help & Feedback": "帮助与反馈", "Select": "选择",
    "Delete": "删除", "OK": "好", "Export": "导出",
    "Preview": "预览", "Background": "背景",
    "Import Result": "导入结果", "Search Error": "搜索出错",
    "Profile Error": "配置出错", "Error": "出错",
    "Delete Book": "删除书籍", "Text Selection": "文字选择",
    "EN": "双语对照", "Font Size": "字号", "Line Spacing": "行距",
    "Restore from this backup?": "要从这个备份恢复吗？",
    "Delete this backup?": "要删除这个备份吗？",
    "Scroll uses continuous vertical scrolling. Paged uses horizontal page turns.":
        "滚动为连续上下滚动；翻页为左右翻页。",
    "Automatically turn pages at the set interval. Pauses on user interaction.":
        "按设定间隔自动翻页，操作时暂停。",
    "Adds extra spacing between CJK characters for improved readability.":
        "为中日韩字符增加额外字距，提升可读性。",
    "Convert Chinese text between Simplified and Traditional scripts.":
        "在简体与繁体之间转换中文文本。",
    "Chinese text conversion is not yet available for this book's format.":
        "该书籍格式暂不支持中文简繁转换。",
    "Not supported for this book's format.": "该书籍格式不支持此功能。",
}

# literal -> key  (stable slugs, computed once)
KEY = {}
for lit in ZH:
    slug = re.sub(r"[^a-z0-9]+", ".", lit.lower()).strip(".")
    KEY[lit] = "ui." + re.sub(r"\.+", ".", slug)[:56]

# longest first so "All Books" wins over "All"
ORDER = sorted(ZH, key=len, reverse=True)


def rewrite(src):
    """Single linear pass over every string literal in the file."""
    out = []
    i = 0
    n = len(src)
    in_s = in_c = None       # inside string / comment
    while i < n:
        ch = src[i]
        if in_c == "line":
            out.append(ch)
            if ch == "\n":
                in_c = None
            i += 1
            continue
        if in_c == "block":
            out.append(ch)
            if src.startswith("*/", i):
                out.append("/"); i += 2; in_c = None; continue
            i += 1
            continue
        if in_s:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(src[i + 1]); i += 2; continue
            if ch == '"':
                in_s = None
            i += 1
            continue
        if src.startswith("//", i):
            in_c = "line"; out.append("//"); i += 2; continue
        if src.startswith("/*", i):
            in_c = "block"; out.append("/*"); i += 2; continue
        if ch == '"':
            # read the whole literal
            j = i + 1
            while j < n:
                if src[j] == "\\":
                    j += 2; continue
                if src[j] == '"':
                    break
                j += 1
            lit = src[i + 1:j]
            if lit in ZH:
                out.append(f'"{KEY[lit]}"')
                i = j + 1
                continue
            out.append(src[i:j + 1])
            i = j + 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def main():
    files = [f for f in glob.glob("vreader/**/*.swift", recursive=True)
             if "/Tests/" not in f and "TestSeeder" not in f]
    changed = 0
    for f in files:
        src = open(f, encoding="utf-8").read()
        new = rewrite(src)
        if new != src:
            open(f, "w", encoding="utf-8").write(new)
            changed += 1
            print("changed", f, flush=True)
    print(f"files changed: {changed}", flush=True)
    allsrc = "".join(open(f, encoding="utf-8", errors="ignore").read()
                     for f in files)
    for path, zh in (("vreader/Resources/en.lproj/Localizable.strings", False),
                     ("vreader/Resources/zh-Hans.lproj/Localizable.strings", True)):
        s = open(path, encoding="utf-8").read().rstrip("\n")
        added = 0
        for lit, k in KEY.items():
            if f'"{k}"' in s or f'"{k}"' not in allsrc:
                continue
            s += f'\n"{k}" = "{ZH[lit] if zh else lit}";'
            added += 1
        open(path, "w", encoding="utf-8").write(s + "\n")
        print(f"{path.split('/')[-2]}: +{added}", flush=True)


if __name__ == "__main__":
    main()
