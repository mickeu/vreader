#!/usr/bin/env python3
"""从 project.pbxproj 中精确移除某个源文件的所有条目。

用法: remove_source.py <file-name.swift>
按行处理，只有 line 里同时含该文件名才动手；每条对应关系明确，
删完做一次全文件复扫，残留即报错退出。
"""
import sys

name = sys.argv[1]
assert name.endswith(".swift")
path = "vreader.xcodeproj/project.pbxproj"

with open(path, "r", encoding="utf-8") as f:
    lines = f.read().split("\n")

kept = []
removed = []
for line in lines:
    s = line.strip()
    # PBXBuildFile 定义: `<id> /* X.swift in Sources */ = {isa = PBXBuildFile; fileRef = <id> /* X */; };`
    if s.startswith("/*") or s.startswith("}"):
        kept.append(line)
        continue
    if s.endswith("= {isa = PBXBuildFile; fileRef =") or ("isa = PBXBuildFile;" in s and s.endswith("};")):
        if ("/* %s in Sources */" % name) in s:
            removed.append((path, s))
            continue
    # PBXFileReference 定义
    if "isa = PBXFileReference;" in s and ('path = "%s";' % name) in s:
        removed.append((path, s))
        continue
    # PBXGroup children 条目: `<id> /* X.swift */,`
    if s.startswith("/* %s */," % name) or s.endswith("/* %s */," % name):
        removed.append((path, s))
        continue
    # PBXSourcesBuildPhase 条目: `<id> /* X.swift in Sources */,`
    if s.endswith("/* %s in Sources */," % name):
        removed.append((path, s))
        continue
    kept.append(line)

with open(path, "w", encoding="utf-8") as f:
    f.write("\n".join(kept))

left = [l for l in kept if name in l]
print("removed %d lines" % len(removed))
for _, r in removed:
    print("  -", r.strip()[:110])
if left:
    print("RESIDUAL %d:" % len(left))
    for l in left:
        print("  !", l.strip()[:140])
    sys.exit(1)
print("no residual")
