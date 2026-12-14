#!/usr/bin/env python3
"""Build the content-pack manifest vreader's updater reads.

The reader ships a few files that are content (today: the Foliate engine
bundle). They can be published as one immutable directory per version and
picked up without a new signed build:

    <base>/manifest.json
    <base>/versions/<contentVersion>/<relative path…>

Publish order matters: upload every file of the version directory FIRST, and
only then replace `<base>/manifest.json`. The client never trusts a manifest
that points at files the host does not already serve.

Usage:
    python3 scripts/content_manifest.py dist \\
        --version 20261214-1 \\
        --output dist/manifest.json

`dist` is any directory holding the content files with the relative paths the
app will ask for (`foliate-bundle.js` sits at the root, `assets/foo.png` in a
subdirectory). The output is written for `<base>/manifest.json`; the files
themselves belong under `<base>/versions/<version>/`.

Exit codes: 0 written, 2 bad arguments or no files.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

VERSION = re.compile(r"\d{8}-\d+")


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("content_root", type=Path, help="directory holding the content files")
    parser.add_argument("--version", required=True, help="content version, e.g. 20261214-1")
    parser.add_argument("--output", "-o", type=Path, default=Path("manifest.json"))
    parser.add_argument(
        "--exclude",
        action="append",
        default=[],
        help="relative path to skip (repeatable)",
    )
    args = parser.parse_args()

    if not VERSION.fullmatch(args.version or ""):
        print("error: --version must be YYYYMMDD-N", file=sys.stderr)
        return 2

    root = args.content_root.resolve()
    if not root.is_dir():
        print(f"error: not a directory: {root}", file=sys.stderr)
        return 2

    excluded = set(args.exclude)
    files = []
    for path in sorted(p for p in root.rglob("*") if p.is_file()):
        relative = path.relative_to(root).as_posix()
        # The manifest describes the version directory; it never lists itself.
        if relative in excluded or relative == "manifest.json":
            continue
        files.append({"path": relative, "size": path.stat().st_size, "sha256": sha256_of(path)})

    if not files:
        print("error: no content files found", file=sys.stderr)
        return 2

    manifest = {"contentVersion": args.version, "files": files}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {args.output}: {len(files)} files, {sum(f['size'] for f in files)} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
