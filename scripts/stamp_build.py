#!/usr/bin/env python3
"""Stamp a fresh CURRENT_PROJECT_VERSION into the project spec.

Run from the repository root during CI, before `xcodegen generate`.

Why this exists as a file rather than an inline heredoc in the workflow: a
heredoc body inside a YAML `run: |` block breaks the block scalar, and GitHub
answers that with a workflow whose name is the file path and which fails before
it ever reaches a runner. That is exactly how the build silently stopped
producing packages.
"""

from __future__ import annotations

import os
import re
import sys
import time
from pathlib import Path


def stamp(build: str) -> None:
    spec = Path("project.yml")
    text = spec.read_text()
    updated, count = re.subn(
        r"CURRENT_PROJECT_VERSION: .*",
        f"CURRENT_PROJECT_VERSION: {build}",
        text,
        count=1,
    )
    if count != 1:
        raise SystemExit("project.yml: CURRENT_PROJECT_VERSION not found")
    spec.write_text(updated)

    # The checked-in project is regenerated below, but stamping it too keeps a
    # local build reproducible from either entry point.
    pbx = Path("vreader.xcodeproj/project.pbxproj")
    if pbx.exists():
        original = pbx.read_text()
        stamped = re.sub(
            r"CURRENT_PROJECT_VERSION = [0-9]+;",
            f"CURRENT_PROJECT_VERSION = {build};",
            original,
        )
        if stamped != original:
            pbx.write_text(stamped)


def main() -> None:
    # A short, monotonic counter: `github.run_number` in CI, 1 upward locally.
    # A timestamp was unreadable on the About screen and the reader asked for
    # "Build 01"-style numbering.
    build = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("BUILD_NUMBER", "1")
    build = "".join(ch for ch in build if ch.isdigit()) or "1"
    stamp(build)
    print(f"build {build}")


if __name__ == "__main__":
    main()
