#!/usr/bin/env python3
"""Benennt die aus einem .xcresult exportierten Screenshots um.

`xcresulttool export attachments` legt UUID-Dateinamen an und schreibt die
lesbaren Namen nur in eine manifest.json. Dieses Skript zieht die Namen aus
dem Manifest und legt die Bilder unter `docs/screenshots/` ab.

Aufruf (nach dem Export, Anleitung in docs/RELEASE.md):

    python3 tools/collect_screenshots.py [export-verzeichnis] [zielverzeichnis]
"""

import json
import os
import re
import shutil
import sys

DEFAULT_SOURCE = "/tmp/shotexport"
DEFAULT_TARGET = os.path.join(os.path.dirname(__file__), "..", "docs", "screenshots")

# "01_Lernpfad_0_6D8720E6-….png" → "01_Lernpfad.png"
SUFFIX = re.compile(r"_\d+_[0-9A-Fa-f-]{36}\.png$")


def collect(source: str, target: str) -> int:
    manifest_path = os.path.join(source, "manifest.json")
    if not os.path.exists(manifest_path):
        sys.exit(f"Kein manifest.json in {source} — lief der Export?")

    with open(manifest_path) as handle:
        manifest = json.load(handle)

    os.makedirs(target, exist_ok=True)
    copied = 0

    def walk(node):
        nonlocal copied
        if isinstance(node, dict):
            exported = node.get("exportedFileName")
            readable = node.get("suggestedHumanReadableName")
            if exported and readable:
                name = SUFFIX.sub(".png", readable)
                shutil.copyfile(
                    os.path.join(source, exported),
                    os.path.join(target, name),
                )
                print(f"→ {name}")
                copied += 1
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    walk(manifest)
    return copied


if __name__ == "__main__":
    src = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_SOURCE
    dst = sys.argv[2] if len(sys.argv) > 2 else DEFAULT_TARGET
    total = collect(src, dst)
    print(f"{total} Screenshot(s) in {os.path.normpath(dst)}")
    if total == 0:
        sys.exit("Nichts kopiert — Manifest ohne Anhänge?")
