import os, re, glob

ROOT = '/var/minis/workspace/vreader-push/vreader'
files = [f for f in glob.glob(ROOT + '/**/*.swift', recursive=True)]
files = [f for f in files if 'Tests' not in f and 'Spike' not in f]

# 需要玻璃的"浮在内容之上"的交互面
PATS = {
    '按钮(圆形/胶囊)': re.compile(r'Circle\(\)\s*\.fill|Capsule\(\)\s*\.fill'),
    '输入框背景':      re.compile(r'TextField\('),
    '滑动条容器':      re.compile(r'DragGesture\(minimumDistance'),
    '浮层/悬浮条':     re.compile(r'\.overlay\(alignment: \.(top|bottom)'),
    '弹窗/面板':       re.compile(r'\.sheet\(|presentationDetents'),
    '菜单':            re.compile(r'\bMenu\s*\{'),
    '徽章/标签':       re.compile(r'\.padding\(\.horizontal, \d+\)\s*\.background\('),
}

has_glass = re.compile(r'glassEffect\(')

rows = []
for f in files:
    src = open(f, encoding='utf-8', errors='ignore').read()
    rel = f.replace(ROOT + '/', '')
    for name, pat in PATS.items():
        n = len(pat.findall(src))
        if n:
            rows.append((rel, name, n, bool(has_glass.search(src))))

print(f'{"文件":52} {"类型":18} 数量 玻璃')
print('-' * 90)
by_type = {}
for rel, name, n, g in sorted(rows):
    print(f'{rel:52} {name:18} {n:4} {"有" if g else "无"}')
    by_type.setdefault(name, [0, 0])
    by_type[name][0] += n
    if not g:
        by_type[name][1] += n

print()
print('=== 汇总（总数 / 无玻璃数） ===')
for k, (total, missing) in by_type.items():
    print(f'{k:18} {total:4} / 缺 {missing}')
