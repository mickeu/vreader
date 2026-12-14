#!/usr/bin/env python3
"""把一个新的 .swift 文件登记进 project.pbxproj（测试 target 版）。

按「与指定锚点文件相邻」定位，不猜分组：
  - PBXBuildFile 定义：追加在锚点那条 PBXBuildFile 之后
  - PBXFileReference 定义：追加在锚点那条 PBXFileReference 之后
  - 所属 PBXGroup children：追加在锚点那条 children 之后
  - 唯一 PBXSourcesBuildPhase：追加在锚点那条 in Sources 之后

用法: add_source_to_target.py <新文件名.swift> <锚点文件名.swift>
"""
import re
import sys
import hashlib

new_name, anchor = sys.argv[1], sys.argv[2]
assert new_name.endswith(".swift") and anchor.endswith(".swift")
path = "vreader.xcodeproj/project.pbxproj"


def uid(seed: str) -> str:
    return hashlib.md5(("vreader-push:" + seed).encode()).hexdigest().upper()[:24]


with open(path, "r", encoding="utf-8") as f:
    lines = f.read().split("\n")

if any(new_name in l for l in lines):
    sys.exit("already registered: " + new_name)

build_uid = uid(new_name + ":build")
file_uid = uid(new_name + ":file")
for u in (build_uid, file_uid):
    if any(u in l for l in lines):
        sys.exit("uid collision: " + u)

inserts = []  # (index_after, text)


def find(pred, what):
    hits = [i for i, l in enumerate(lines) if pred(l)]
    if len(hits) != 1:
        sys.exit("%s: expected 1 match, got %d" % (what, len(hits)))
    return hits[0]


i_build = find(lambda l: "isa = PBXBuildFile;" in l and ("/* %s in Sources */" % anchor) in l, "build file ref")
i_file = find(lambda l: "isa = PBXFileReference;" in l and ("/* %s */ = {isa = PBXFileReference;" % anchor) in l, "file ref")
i_group = find(lambda l: l.strip().endswith("/* %s */," % anchor), "group child")
i_src = find(lambda l: l.strip().endswith("/* %s in Sources */," % anchor), "sources phase")

inserts.append((i_build, "\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
                % (build_uid, new_name, file_uid, new_name)))
inserts.append((i_file, "\t\t%s /* %s */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = %s; sourceTree = \"<group>\"; };"
                % (file_uid, new_name, new_name)))
inserts.append((i_group, "\t\t\t\t%s /* %s */," % (file_uid, new_name)))
inserts.append((i_src, "\t\t\t\t%s /* %s in Sources */," % (build_uid, new_name)))

for idx, text in sorted(inserts, key=lambda x: -x[0]):
    lines.insert(idx + 1, text)

with open(path, "w", encoding="utf-8") as f:
    f.write("\n".join(lines))

print("registered %s (build=%s file=%s)" % (new_name, build_uid, file_uid))
