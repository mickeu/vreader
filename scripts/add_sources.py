#!/usr/bin/env python3
"""Add new Swift sources to the vreader app target's pbxproj.

The project lists every file explicitly (no synchronized folder group), so a
new file on disk is invisible to the build until it appears in four places:
PBXBuildFile, PBXFileReference, a PBXGroup that already holds its neighbours,
and the app target's Sources phase.

Group choice is made from the group's OWN directory listing rather than from
its `path` attribute: the same leaf name (`Search`, `Services`, `Reader`)
appears in production and test branches, and rebuilding the full path from
parent links misfires whenever a group is nested differently than assumed.
The group that already contains a file from the same repo directory is
unambiguously the right one.
"""
import hashlib
import os
import re
import sys

ROOT = "/var/minis/workspace/vreader-push"
PROJ = os.path.join(ROOT, "vreader.xcodeproj/project.pbxproj")
APP_TARGET_SOURCES = "50BDD7D268D53AEC3863C4E2"  # Sources phase of the app target
SOURCE_ROOT = os.path.join(ROOT, "vreader")

FILES = [
    "Services/Search/LibraryTXTSearchSession.swift",
    "Services/TXT/TXTDecodedTextMemoryCache.swift",
    "Views/Reader/ReaderPaperTexture.swift",
    "Views/Reader/ReaderTapRegions.swift",
    "Views/Reader/ReaderThemePanel.swift",
    "Views/Reader/SettingsPopoverCards.swift",
    "ViewModels/LibraryTXTSearchViewModel.swift",
    "Views/Library/LibraryTXTSearchResultsView.swift",
]

text = open(PROJ, encoding="utf-8").read()


def make_id(seed: str) -> str:
    return hashlib.md5(seed.encode()).hexdigest().upper()[:24]


def parse_groups():
    """id -> list of child file names (only sourcecode.swift references)."""
    groups = {}
    for match in re.finditer(
        r"\t\t([0-9A-F]{24}) /\* [^*]* \*/ = \{\n\t\t\tisa = PBXGroup;", text
    ):
        gid = match.group(1)
        end = text.index("\n\t\t};", match.start())
        block = text[match.start():end]
        if "children = (" not in block:
            continue
        kids = []
        for ref in re.findall(r"\t{4}([0-9A-F]{24}) /\* ([^*]+?) \*/,", block):
            kids.append(ref[1])
        groups[gid] = kids
    return groups


GROUPS = parse_groups()


def siblings_of(directory):
    """Real .swift files sitting in that repo directory."""
    target = os.path.join(SOURCE_ROOT, directory)
    if not os.path.isdir(target):
        return set()
    return {n for n in os.listdir(target) if n.endswith(".swift")}


def group_for(directory):
    siblings = siblings_of(directory)
    best = None
    best_score = 0
    for gid, kids in GROUPS.items():
        score = len(siblings & set(kids))
        if score > best_score:
            best, best_score = gid, score
    return best, best_score


added = []
for rel in FILES:
    name = rel.rsplit("/", 1)[-1]
    if f"/* {name} */" in text:
        print(f"SKIP already present: {name}")
        continue

    directory = rel.rsplit("/", 1)[0]
    gid, score = group_for(directory)
    if gid is None or score == 0:
        sys.exit(f"no group already holding files from {directory}")

    file_ref = make_id("fileref:" + rel)
    build_file = make_id("buildfile:" + rel)

    text = text.replace(
        "/* End PBXBuildFile section */",
        f"\t\t{build_file} /* {name} in Sources */ = {{isa = PBXBuildFile; "
        f"fileRef = {file_ref} /* {name} */; }};\n"
        "/* End PBXBuildFile section */",
        1,
    )
    text = text.replace(
        "/* End PBXFileReference section */",
        f"\t\t{file_ref} /* {name} */ = {{isa = PBXFileReference; "
        f"lastKnownFileType = sourcecode.swift; path = {name}; "
        f'sourceTree = "<group>"; }};\n'
        "/* End PBXFileReference section */",
        1,
    )

    group_match = re.search(
        r"\t\t" + gid + r" /\* [^*]* \*/ = \{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = \(\n",
        text,
    )
    if group_match is None:
        sys.exit(f"cannot re-locate group {gid} for {name}")
    insert_at = group_match.end()
    text = text[:insert_at] + f"\t\t\t\t{file_ref} /* {name} */,\n" + text[insert_at:]

    anchor = (
        f"\t\t{APP_TARGET_SOURCES} /* Sources */ = {{\n"
        "\t\t\tisa = PBXSourcesBuildPhase;\n"
        "\t\t\tbuildActionMask = 2147483647;\n"
        "\t\t\tfiles = (\n"
    )
    if anchor not in text:
        sys.exit("cannot find app target Sources phase")
    text = text.replace(
        anchor, anchor + f"\t\t\t\t{build_file} /* {name} in Sources */,\n", 1
    )
    added.append(f"{name} -> group {gid} ({score} siblings)")

open(PROJ, "w", encoding="utf-8").write(text)
print("added:")
for line in added:
    print(" ", line)
