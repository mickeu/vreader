#!/usr/bin/env python3
"""Localise the 70 remaining user-visible literals found by l10n_ui.py.

Two shapes are handled:
  * `Text("X")` / `Label("X", ...)` and friends -> replace with a key literal.
  * display-name switch arms (`case .foo: return "X"` / `return "X"`) -> wrap
    in String(localized: "key").
Semantic Chinese wording is chosen per screen, not transliterated.
"""
import re, glob, os

ZH = {
    "New conversation": "新对话",
    "Brightness": "亮度", "Theme": "主题", "Font": "字体",
    "Size": "字号", "Line spacing": "行距", "Margin": "边距",
    "Contents": "目录", "Bookmarks": "书签", "All": "全部",
    "Highlights": "高亮", "Notes": "笔记", "Summarize": "总结",
    "Chat": "对话", "Translate": "翻译", "Reading": "阅读",
    "Support": "支持",
    "your notes": "你的笔记", "your highlights": "你的高亮",
    "your bookmarks": "你的书签",
    "All Books": "全部书籍", "Share": "分享",
    "Turn on AI": "打开 AI", "Allow data": "允许发送数据",
    "Add provider": "添加服务商",
    "Pages": "页数", "Reading time": "阅读时长",
    "This session": "本次阅读", "Average session": "平均时长",
    "Actions": "操作", "Enter password": "输入密码",
    "Search in book": "在书中搜索", "More": "更多",
    "System": "系统", "Serif": "衬线", "Monospace": "等宽",
    "Enter API Key": "输入 API 密钥", "Connected": "已连接",
    "Today": "今天", "Yesterday": "昨天",
    "Help & Feedback": "帮助与反馈", "Select": "选择",
    "Delete": "删除", "OK": "好", "Export": "导出",
    "Preview": "预览", "Background": "背景",
    "Import Result": "导入结果", "Search Error": "搜索出错",
    "Profile Error": "配置出错", "Error": "出错", "Delete Book": "删除书籍",
    "Text Selection": "文字选择", "EN": "双语对照",
    "Restore from this backup?": "要从这个备份恢复吗？",
    "Delete this backup?": "要删除这个备份吗？",
    "Font Size": "字号", "Line Spacing": "行距",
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


def key_for(lit):
    slug = re.sub(r"[^a-z0-9]+", ".", lit.lower()).strip(".")
    slug = re.sub(r"\.+", ".", slug)
    return "ui." + slug[:56]


def nearest_context(s, pos):
    """Return the nearest preceding call/switch keyword for classification."""
    head = s[max(0, pos - 160):pos]
    return head.splitlines()[-1] if head.splitlines() else ""


def localise(paths):
    changed = 0
    used_keys = {}
    APIS = ("Text", "Label", "Button", "Section", "TextField", "SecureField",
            "Toggle", "Picker", "Menu", "Link", "Stepper", "Slider",
            "navigationTitle", "accessibilityLabel", "accessibilityHint",
            "accessibilityValue", "confirmationDialog", "alert",
            "sectionHeader", "sectionFooter", "contextMenu")
    for f in paths:
        s = open(f, encoding="utf-8").read()
        o = s
        for lit, zh in ZH.items():
            k = key_for(lit)
            esc = re.escape(lit)
            # A) Text("X") / Button("X") ... with arguments after the string
            for api in APIS:
                s = re.sub(r'\b' + api + r'\(\s*"' + esc + r'"(\s*[,)])',
                           lambda m, k=k, api=api: f'{api}("{k}"' + m.group(1), s)
            # B) string-argument slots: title: "X"
            s = re.sub(r'(\btitle:|\bsubtitle:|\bmessage:|\bheader:|\bfooter:|\bplaceholder:)(\s*)"' + esc + r'"',
                       lambda m, k=k: f'{m.group(1)}{m.group(2)}"{k}"', s)
            # C) display-name returns: `return "X"` (also ternary arms)
            s = re.sub(r'\breturn\s+"' + esc + r'"',
                       lambda m, k=k: f'return String(localized: "{k}")', s)
            # D) ternary / array display labels: `? "X" :` and `: "X"` and `, "X"`
            for pat, rep in (
                (r'\?\s"' + esc + r'"', f'? String(localized: "{k}")'),
                (r':\s"' + esc + r'"', f': String(localized: "{k}")'),
                (r',\s"' + esc + r'"', f', String(localized: "{k}")'),
                (r'\[\s"' + esc + r'"', f'[String(localized: "{k}")'),
            ):
                s = re.sub(pat, rep, s)
            if k in s:
                used_keys[k] = zh
        # a couple of interpolation cases that need a template
        s = s.replace('"Chapter \\(chapters.count + 1)"',
                      'String(format: NSLocalizedString("ui.chapter.number", comment: ""), String(chapters.count + 1))')
        if '"ui.chapter.number"' in s:
            used_keys["ui.chapter.number"] = "第 %@ 章"
        s = s.replace('"Search \\(bookTitle)"',
                      'String(format: NSLocalizedString("ui.search.in.book", comment: ""), bookTitle)')
        if '"ui.search.in.book"' in s:
            used_keys["ui.search.in.book"] = "在《%@》中搜索"
        if s != o:
            open(f, "w", encoding="utf-8").write(s)
            changed += 1
    print(f"files changed: {changed}, keys used: {len(used_keys)}")
    return used_keys


if __name__ == "__main__":
    files = [f for f in glob.glob("vreader/**/*.swift", recursive=True)
             if "/Tests/" not in f and "TestSeeder" not in f]
    keys = localise(files)
    allsrc = "".join(open(f, encoding="utf-8", errors="ignore").read()
                     for f in files)
    for path, table in (("vreader/Resources/en.lproj/Localizable.strings", None),
                        ("vreader/Resources/zh-Hans.lproj/Localizable.strings", ZH)):
        s = open(path, encoding="utf-8").read().rstrip("\n")
        added = 0
        for k, zh in keys.items():
            if f'"{k}"' in s or f'"{k}"' not in allsrc:
                continue
            val = zh if table else next(
                (l for l, z in ZH.items() if key_for(l) == k), zh)
            s += f'\n"{k}" = "{val}";'
            added += 1
        open(path, "w", encoding="utf-8").write(s + "\n")
        print(f"{os.path.basename(path)}: +{added}")
