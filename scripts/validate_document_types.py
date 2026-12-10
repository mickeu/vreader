#!/usr/bin/env python3
"""Static validation of XcodeGen Info.plist document-type properties.
Does not invoke XcodeGen or build the app.
"""
from pathlib import Path
import plistlib
import sys

try:
    import yaml
except ImportError as exc:
    raise SystemExit("PyYAML is required: apk add py3-yaml") from exc

root = Path(__file__).resolve().parents[1]
with (root / "project.yml").open("rb") as f:
    project = yaml.safe_load(f)
props = project["targets"]["vreader"]["info"]["properties"]
plist_bytes = plistlib.dumps(props, fmt=plistlib.FMT_XML, sort_keys=False)
built = plistlib.loads(plist_bytes)

expected = {
    "EPUB Book": ("org.idpf.epub-container", "Alternate", ["epub"]),
    "PDF Document": ("com.adobe.pdf", "Alternate", ["pdf"]),
    "Plain Text": ("public.plain-text", "Alternate", ["txt", "text"]),
    "Markdown Document": ("net.daringfireball.markdown", "Alternate", ["md", "markdown"]),
    "Kindle Book": ("com.amazon.azw3,com.amazon.mobi-pocket", "Alternate", ["azw3", "azw", "mobi", "prc"]),
}
errors = []
docs = built.get("CFBundleDocumentTypes", [])
if len(docs) != len(expected):
    errors.append(f"expected {len(expected)} document types, got {len(docs)}")
for item in docs:
    name = item.get("CFBundleTypeName", "<missing>")
    utis = ",".join(item.get("LSItemContentTypes", []))
    rank = item.get("LSHandlerRank")
    exts = item.get("CFBundleTypeExtensions", [])
    print(f"{name}: UTI={utis}; rank={rank}; extensions={','.join(exts)}")
    if name not in expected:
        errors.append(f"unexpected document type: {name}")
        continue
    wanted_uti, wanted_rank, wanted_exts = expected[name]
    if (utis, rank, exts) != (wanted_uti, wanted_rank, wanted_exts):
        errors.append(f"{name}: expected UTI={wanted_uti}, rank={wanted_rank}, extensions={wanted_exts}")

imports = {x.get("UTTypeIdentifier"): x for x in built.get("UTImportedTypeDeclarations", [])}
for uti, exts in {
    "com.amazon.azw3": ["azw3", "azw"],
    "com.amazon.mobi-pocket": ["mobi", "prc"],
}.items():
    actual = imports.get(uti, {}).get("UTTypeTagSpecification", {}).get("public.filename-extension")
    print(f"Imported {uti}: extensions={','.join(actual or [])}")
    if actual != exts:
        errors.append(f"{uti}: expected filename extensions {exts}, got {actual}")

if built.get("LSSupportsOpeningDocumentsInPlace") is not True:
    errors.append("LSSupportsOpeningDocumentsInPlace must be true")
print("LSSupportsOpeningDocumentsInPlace=true")

source = plistlib.load((root / "vreader/SupportingFiles/Info.plist").open("rb"))
for key in ("CFBundleDocumentTypes", "UTImportedTypeDeclarations", "LSSupportsOpeningDocumentsInPlace"):
    if key in source:
        errors.append(f"SupportingFiles/Info.plist must not duplicate generated key: {key}")
print("SupportingFiles/Info.plist: no generated document-type keys")

if errors:
    print("FAIL: " + " | ".join(errors), file=sys.stderr)
    sys.exit(1)
print("PASS")
