"""Lesen/Schreiben der Content-Dateien im jeweiligen Hausstil — damit
Skript-Änderungen nur echte Inhaltsdiffs erzeugen.

- course.json: Lektionen eingerückt, newVocab/grammar einzeilig, jede Übung eine Zeile
- alle anderen: json.dump(indent=2, ensure_ascii=False)
"""

import json
import os
from pathlib import Path

# FRENCHAPP_CONTENT_DIR: andere Kopie bearbeiten (merge_content.py --check).
CONTENT_DIR = Path(
    os.environ.get("FRENCHAPP_CONTENT_DIR")
    or Path(__file__).resolve().parent.parent / "FrenchApp" / "Resources" / "Content"
)


def load(name):
    with open(CONTENT_DIR / f"{name}.json", encoding="utf-8") as f:
        return json.load(f)


def _inline(value):
    return json.dumps(value, ensure_ascii=False)


def dump_compact_course(data):
    out = ['{', '  "units": [']
    units = data["units"]
    for ui, unit in enumerate(units):
        out.append('    {')
        keys = [k for k in unit if k != "lessons"]
        for k in keys:
            out.append(f'      {_inline(k)}: {_inline(unit[k])},')
        out.append('      "lessons": [')
        for li, lesson in enumerate(unit["lessons"]):
            out.append('        {')
            lkeys = [k for k in lesson if k != "exercises"]
            for k in lkeys:
                out.append(f'          {_inline(k)}: {_inline(lesson[k])},')
            out.append('          "exercises": [')
            exs = lesson["exercises"]
            for ei, ex in enumerate(exs):
                out.append('            ' + _inline(ex) + (',' if ei < len(exs) - 1 else ''))
            out.append('          ]')
            out.append('        }' + (',' if li < len(unit["lessons"]) - 1 else ''))
        out.append('      ]')
        out.append('    }' + (',' if ui < len(units) - 1 else ''))
    out.append('  ]')
    out.append('}')
    return "\n".join(out) + "\n"


def _is_scalar(v):
    return not isinstance(v, (dict, list))


def _pretty(value, indent, inline_flat_dicts):
    """indent=2, aber Listen aus Skalaren (und je nach Datei flache Objekte) einzeilig."""
    pad = "  " * indent
    inner = "  " * (indent + 1)
    if isinstance(value, list):
        if all(_is_scalar(v) for v in value):
            return _inline(value)
        items = [inner + _pretty(v, indent + 1, inline_flat_dicts) for v in value]
        return "[\n" + ",\n".join(items) + "\n" + pad + "]"
    if isinstance(value, dict):
        if inline_flat_dicts and value and all(_is_scalar(v) for v in value.values()):
            return _inline(value)
        if not value:
            return "{}"
        items = [f"{inner}{_inline(k)}: {_pretty(v, indent + 1, inline_flat_dicts)}" for k, v in value.items()]
        return "{\n" + ",\n".join(items) + "\n" + pad + "}"
    return _inline(value)


# Dateien mit einzeiligen Skalar-Listen; bei grammar auch flache Objekte (Beispiele).
INLINE_STYLE = {"grammar": True, "exams": False, "challenges": False}


def dump_text(name, data):
    if name == "course":
        return dump_compact_course(data)
    if name in INLINE_STYLE:
        return _pretty(data, 0, INLINE_STYLE[name]) + "\n"
    return json.dumps(data, ensure_ascii=False, indent=2) + "\n"


def save(name, data):
    text = dump_text(name, data)
    json.loads(text)  # muss wieder parsen
    with open(CONTENT_DIR / f"{name}.json", "w", encoding="utf-8") as f:
        f.write(text)


# --- String Catalog (Localizable.xcstrings) im Xcode-Format ---

STRINGS_PATH = CONTENT_DIR.parent / "Localizable.xcstrings"


def _dump_xcstrings(data):
    import re
    out = json.dumps(data, ensure_ascii=False, indent=2, separators=(",", " : "))
    # Xcode schreibt leere Objekte als "{\n\n<einrückung>}".
    return re.sub(
        r"^( *)(.*) : \{\}(,?)$",
        lambda m: f"{m.group(1)}{m.group(2)} : {{\n\n{m.group(1)}}}{m.group(3)}",
        out,
        flags=re.M,
    )


def add_french_strings(translations):
    """Ergänzt deutsche Quelltexte um ihre französische Übersetzung (überschreibt nichts)."""
    with open(STRINGS_PATH, encoding="utf-8") as f:
        data = json.load(f)
    added = []
    for key, french in translations.items():
        entry = data["strings"].setdefault(key, {})
        locs = entry.setdefault("localizations", {})
        if "fr" in locs:
            continue
        locs["fr"] = {"stringUnit": {"state": "translated", "value": french}}
        added.append(key)
    with open(STRINGS_PATH, "w", encoding="utf-8") as f:
        f.write(_dump_xcstrings(data))
    return added
