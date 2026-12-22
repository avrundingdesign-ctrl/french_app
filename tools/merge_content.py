#!/usr/bin/env python3
"""Fügt Inhalts-Fragmente (JSON) in die Content-Dateien ein.

    python3 tools/merge_content.py fragment.json [weitere.json …] [--dry-run | --check]

--dry-run: nur das Protokoll. --check: in eine temporäre Kopie mischen, dort
validieren und pro neuer/geänderter Lektion die Übungsstatistik zeigen — das
Repo bleibt unberührt (zum Prüfen von Fragmenten vor dem Einspielen).

Ein Fragment gehört zu einem Kurs ("course": "fr" oder "de") und darf diese
Schlüssel enthalten (alle optional):

    "vocabulary":      [Vokabel, …]                      neue Einträge in vocabulary.json (geteilt)
    "grammar":         [Regel (+ "after": Regel-ID), …]   neue Regeln in grammar(_de).json
    "moveRules":       [{"id", "level", "after"}, …]      Regel auf anderes Niveau / an andere Stelle
    "units":           [Einheit (+ "after": Einheits-ID), …]  neue Einheiten im Kurs
    "appendExercises": {Lektions-ID: [Spec, …]}           Übungen hinten an eine Lektion
    "exerciseUpdates": {Lektions-ID: {Index: Spec}}       Übung an Ort und Stelle ersetzen (Refs bleiben stabil)
    "lessonVocab":     {Lektions-ID: [Vokabel-ID, …]}     Wörter hinten an newVocab einer Lektion
    "lessonGrammar":   {Lektions-ID: [Regel-ID, …]}       Regeln zusätzlich an eine Lektion binden
    "practice":        {Regel-ID: [Spec, …]}              Übungsbank grammar_practice(_de).json (anhängen)
    "practiceReplace": {Regel-ID: [Spec, …]}              Übungsbank einer Regel komplett ersetzen
    "packs":           [Paket (+ "after": Paket-ID), …]   Wortschatz-Pakete in packs(_de).json
    "exams":           {Prüfungs-ID: {"durationMinutes"?, "sections"?}}  Prüfung ersetzen/ändern
    "ruleUpdates":     {Regel-ID: {Feld: neuer Wert}}     bestehende Regel korrigieren (auch sections, opensAfter)
    "vocabUpdates":    {Vokabel-ID: {Feld: neuer Wert}}   bestehende Vokabel korrigieren (Wert null = Feld löschen);
                                                          mit "course": "de" nur für den Deutschkurs (vocabulary_de.json)
    "unitUpdates":     {Einheits-ID: {Feld: neuer Wert}}  Einheit ändern (goal, postcard …; null löscht;
                                                          nicht `id` und `lessons`)
    "lessonReplace":   {Lektions-ID: {title, kind, newVocab, exercises, grammar?}}  Lektion ganz ersetzen
    "addLessons":      {Einheits-ID: [Lektion, …]}        Lektionen hinten an eine Einheit

lessonReplace: `id` bleibt. Fehlt `grammar`, behält die Lektion ihre Regeln; `"grammar": null`
entfernt sie. Es läuft vor appendExercises, exerciseUpdates, lessonVocab und lessonGrammar und ist
die ausdrückliche Ausnahme von der Regel unten (Format: grammatik-ausbau/FORMAT-EINHEITEN.md).

exerciseUpdates: „Fehler üben“ merkt sich Übungen als Lektion + Index + Unterindex.
Darum nie löschen oder umsortieren — nur ersetzen, und zwar mit gleich vielen
Teilaufgaben: reading/listening behalten ihre Fragenzahl, roleplay seine Schritte,
Kartengruppen (vocabIntro/vocabProd) dürfen nur hinten wachsen, scene/tip bleiben ohne
Bewertung, alles andere bleibt eine Aufgabe.

Danach gilt pro Kurs: Jede Vokabel wird nur einmal eingeführt — Niveau für Niveau,
erst Lektionen, dann Pakete. Spätere Lektionen und Pakete verlieren sie aus `newVocab` bzw. `vocab`
(ihre Übungen bleiben als Wiederholung). So zieht eine neue A1-Lektion ein Wort
aus A2 nach vorn, ohne dass man A2 von Hand anfassen muss. Am Ende läuft
tools/validate_content.py.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import content_io as io  # noqa: E402

ARTICLES = ("le ", "la ", "les ", "l'", "un ", "une ", "des ", "der ", "die ", "das ", "ein ", "eine ")


def norm(text):
    """Vergleichsform: klein, ohne Akzente, ohne Artikel, ohne Klammerzusätze."""
    t = text.lower().replace("’", "'").strip()
    t = t.split("(")[0].strip()
    for article in ARTICLES:
        if t.startswith(article):
            t = t[len(article):]
            break
    t = unicodedata.normalize("NFD", t)
    return "".join(c for c in t if unicodedata.category(c) != "Mn").strip()


UNIT_KEYS = ("id", "title", "level", "icon", "goal", "postcard")
LESSON_KEYS = ("id", "title", "kind", "grammar", "newVocab")


def reorder(target, keys, last):
    """Schlüssel an Ort und Stelle in Hausreihenfolge bringen, `last` ans Ende."""
    ordered = {k: target[k] for k in keys if k in target}
    ordered.update({k: v for k, v in target.items() if k not in ordered and k != last})
    if last in target:
        ordered[last] = target[last]
    target.clear()
    target.update(ordered)


def new_lesson(data, where):
    """Vollständige Lektion aus einem Fragment (Kopie, ohne leere `grammar`)."""
    missing = [k for k in ("id", "title", "newVocab", "exercises") if k not in data]
    if missing:
        raise SystemExit(f"{where}: Feld {', '.join(missing)} fehlt")
    lesson = {k: v for k, v in data.items() if not (k in ("grammar", "kind") and v is None)}
    reorder(lesson, LESSON_KEYS, "exercises")
    return lesson


def restructure_units(fragment, course, log):
    """unitUpdates, lessonReplace und addLessons."""
    units = {u["id"]: u for u in course["units"]}
    for unit_id, fields in fragment.get("unitUpdates", {}).items():
        if unit_id not in units:
            raise SystemExit(f"unitUpdates: Einheit {unit_id} fehlt")
        forbidden = sorted({"id", "lessons"} & set(fields))
        if forbidden:
            raise SystemExit(f"unitUpdates {unit_id}: {', '.join(forbidden)} darf man so nicht ändern")
        unit = units[unit_id]
        for key, value in fields.items():
            if value is None:
                unit.pop(key, None)
            else:
                unit[key] = value
        reorder(unit, UNIT_KEYS, "lessons")
        log.append(f"~ Einheit {unit_id}: {', '.join(fields)}")

    lessons = {l["id"]: l for u in course["units"] for l in u["lessons"]}
    for lesson_id, data in fragment.get("lessonReplace", {}).items():
        if lesson_id not in lessons:
            raise SystemExit(f"lessonReplace: Lektion {lesson_id} fehlt")
        if data.get("id", lesson_id) != lesson_id:
            raise SystemExit(f"lessonReplace {lesson_id}: die id bleibt (nicht {data['id']})")
        old = lessons[lesson_id]
        data = dict(data, id=lesson_id)
        if "grammar" not in data and "grammar" in old:
            data["grammar"] = old["grammar"]
        replacement = new_lesson(data, f"lessonReplace {lesson_id}")
        log.append(f"~ Lektion {lesson_id} ersetzt: {len(old['exercises'])} → {len(replacement['exercises'])} Übungs-Specs")
        old.clear()
        old.update(replacement)

    for unit_id, added in fragment.get("addLessons", {}).items():
        if unit_id not in units:
            raise SystemExit(f"addLessons: Einheit {unit_id} fehlt")
        for data in added:
            lesson = new_lesson(data, f"addLessons {unit_id}")
            if lesson["id"] in lessons:
                raise SystemExit(f"addLessons: Lektion {lesson['id']} existiert schon")
            units[unit_id]["lessons"].append(lesson)
            lessons[lesson["id"]] = lesson
            log.append(f"+ Lektion {lesson['id']} in {unit_id}")


def insert_after(items, item, after_id, what):
    if after_id is None:
        items.append(item)
        return
    for i, existing in enumerate(items):
        if existing["id"] == after_id:
            items.insert(i + 1, item)
            return
    raise SystemExit(f"{what}: Anker {after_id!r} nicht gefunden")


def merge(fragment, files, log):
    course_key = fragment.get("course")
    if course_key not in ("fr", "de"):
        raise SystemExit("Fragment braucht \"course\": \"fr\" oder \"de\"")
    sfx = "" if course_key == "fr" else "_de"
    course = files[f"course{sfx}"]
    rules = files[f"grammar{sfx}"]["rules"]
    packs = files[f"packs{sfx}"]["packs"]
    bank = files[f"grammar_practice{sfx}"]["exercises"]
    vocab = files["vocabulary"]["vocabulary"]

    # Vokabeln
    by_id = {v["id"]: v for v in vocab}
    by_norm = {}
    for v in vocab:
        by_norm.setdefault(norm(v["fr"]), []).append(v["id"])
    for entry in fragment.get("vocabulary", []):
        if entry["id"] in by_id:
            if by_id[entry["id"]] == entry:
                continue
            raise SystemExit(f"Vokabel-ID {entry['id']} existiert schon (anderer Inhalt)")
        twins = [i for i in by_norm.get(norm(entry["fr"]), []) if by_id[i]["pos"] == entry["pos"]]
        if twins and not entry.pop("allowTwin", False):
            raise SystemExit(f"Vokabel {entry['id']} ({entry['fr']}) gibt es schon als {twins} — ID wiederverwenden")
        entry.pop("allowTwin", None)
        vocab.append(entry)
        by_id[entry["id"]] = entry
        by_norm.setdefault(norm(entry["fr"]), []).append(entry["id"])
        log.append(f"+ Vokabel {entry['id']}")

    # Regeln
    for rule in fragment.get("grammar", []):
        rule = dict(rule)
        after = rule.pop("after", None)
        if any(r["id"] == rule["id"] for r in rules):
            raise SystemExit(f"Regel {rule['id']} existiert schon")
        insert_after(rules, rule, after, f"Regel {rule['id']}")
        log.append(f"+ Regel {rule['id']} ({rule['level']})")
    for move in fragment.get("moveRules", []):
        idx = next((i for i, r in enumerate(rules) if r["id"] == move["id"]), None)
        if idx is None:
            raise SystemExit(f"moveRules: Regel {move['id']} fehlt")
        rule = rules.pop(idx)
        rule["level"] = move.get("level", rule["level"])
        insert_after(rules, rule, move.get("after"), f"moveRules {move['id']}")
        log.append(f"~ Regel {move['id']} → {rule['level']} nach {move.get('after')}")

    for rule_id, fields in fragment.get("ruleUpdates", {}).items():
        rule = next((r for r in rules if r["id"] == rule_id), None)
        if rule is None:
            raise SystemExit(f"ruleUpdates: Regel {rule_id} fehlt")
        rule.update(fields)
        log.append(f"~ Regel {rule_id}: {', '.join(fields)}")
    # Im Deutschkurs gehen Korrekturen in vocabulary_de.json: Der Französischkurs bleibt, wie er ist.
    overrides = files["vocabulary_de"]["updates"]
    for vocab_id, fields in fragment.get("vocabUpdates", {}).items():
        if vocab_id not in by_id:
            raise SystemExit(f"vocabUpdates: Vokabel {vocab_id} fehlt")
        if sfx:
            entry = overrides.setdefault(vocab_id, {})
            for key, value in fields.items():
                if key not in ("fr", "de", "note", "exampleFR", "exampleDE"):
                    raise SystemExit(f"vocabUpdates: Feld {key} gibt es im Deutschkurs nicht ({vocab_id})")
                if value is None:
                    entry.pop(key, None)
                else:
                    entry[key] = value
            log.append(f"~ Vokabel {vocab_id} (nur Deutschkurs): {', '.join(fields)}")
            continue
        for key, value in fields.items():
            if value is None:
                by_id[vocab_id].pop(key, None)
            else:
                by_id[vocab_id][key] = value
        log.append(f"~ Vokabel {vocab_id}: {', '.join(fields)}")

    # Einheiten
    for unit in fragment.get("units", []):
        unit = dict(unit)
        after = unit.pop("after", None)
        if any(u["id"] == unit["id"] for u in course["units"]):
            raise SystemExit(f"Einheit {unit['id']} existiert schon")
        insert_after(course["units"], unit, after, f"Einheit {unit['id']}")
        log.append(f"+ Einheit {unit['id']} mit {len(unit['lessons'])} Lektionen")

    restructure_units(fragment, course, log)

    lessons = {l["id"]: l for u in course["units"] for l in u["lessons"]}
    for lesson_id, specs in fragment.get("appendExercises", {}).items():
        if lesson_id not in lessons:
            raise SystemExit(f"appendExercises: Lektion {lesson_id} fehlt")
        lessons[lesson_id]["exercises"].extend(specs)
        log.append(f"+ {len(specs)} Übungen an {lesson_id}")
    for lesson_id, updates in fragment.get("exerciseUpdates", {}).items():
        if lesson_id not in lessons:
            raise SystemExit(f"exerciseUpdates: Lektion {lesson_id} fehlt")
        exercises = lessons[lesson_id]["exercises"]
        for key, spec in updates.items():
            index = int(key)
            if not 0 <= index < len(exercises):
                raise SystemExit(f"exerciseUpdates: {lesson_id} hat keine Übung #{index}")
            check_stable_slots(exercises[index], spec, f"{lesson_id} #{index}")
            exercises[index] = spec
            log.append(f"~ {lesson_id} #{index}: {spec['type']}")
    for lesson_id, vocab_ids in fragment.get("lessonVocab", {}).items():
        if lesson_id not in lessons:
            raise SystemExit(f"lessonVocab: Lektion {lesson_id} fehlt")
        for vocab_id in vocab_ids:
            if vocab_id not in by_id:
                raise SystemExit(f"lessonVocab: Vokabel {vocab_id} fehlt")
            if vocab_id not in lessons[lesson_id]["newVocab"]:
                lessons[lesson_id]["newVocab"].append(vocab_id)
                log.append(f"+ {vocab_id} in {lesson_id}.newVocab")
    for lesson_id, rule_ids in fragment.get("lessonGrammar", {}).items():
        if lesson_id not in lessons:
            raise SystemExit(f"lessonGrammar: Lektion {lesson_id} fehlt")
        lesson = lessons[lesson_id]
        linked = lesson.get("grammar") or []
        for rule_id in rule_ids:
            if rule_id not in linked:
                linked.append(rule_id)
        lesson["grammar"] = linked
        reorder(lesson, LESSON_KEYS, "exercises")
        log.append(f"~ {lesson_id} behandelt jetzt {linked}")

    for rule_id, specs in fragment.get("practiceReplace", {}).items():
        if not any(r["id"] == rule_id for r in rules):
            raise SystemExit(f"practiceReplace: Regel {rule_id} fehlt")
        before = len(bank.get(rule_id, []))
        bank[rule_id] = list(specs)
        log.append(f"~ Bank {rule_id} ersetzt: {before} → {len(specs)} Übungen")
    for rule_id, specs in fragment.get("practice", {}).items():
        bank.setdefault(rule_id, []).extend(specs)
        log.append(f"+ {len(specs)} Bank-Übungen für {rule_id}")

    for pack in fragment.get("packs", []):
        pack = dict(pack)
        after = pack.pop("after", None)
        if any(p["id"] == pack["id"] for p in packs):
            raise SystemExit(f"Paket {pack['id']} existiert schon")
        if after is None and pack.get("level"):
            # Ohne Anker: vor das erste Paket eines höheren Niveaus.
            order = ["A1", "A2", "B1", "B2", "C1"]
            pos = next((i for i, p in enumerate(packs) if order.index(p["level"]) > order.index(pack["level"])), len(packs))
            packs.insert(pos, pack)
        else:
            insert_after(packs, pack, after, f"Paket {pack['id']}")
        log.append(f"+ Paket {pack['id']} ({len(pack['vocab'])} Wörter)")

    exams = files[f"exams{sfx}"]["exams"]
    for exam_id, change in fragment.get("exams", {}).items():
        exam = next((e for e in exams if e["id"] == exam_id), None)
        if exam is None:
            raise SystemExit(f"exams: Prüfung {exam_id} fehlt")
        for key in ("durationMinutes", "sections"):
            if key in change:
                exam[key] = change[key]
        log.append(f"~ Prüfung {exam_id} geändert ({', '.join(change)})")


def slots(spec):
    """Unterindizes, die ExerciseFactory für einen Spec vergibt."""
    t = spec["type"]
    if t in ("vocabIntro", "vocabProd"):
        return len(spec.get("vocab") or [])
    if t in ("reading", "listening"):
        return len(spec.get("questions") or [])
    if t == "roleplay":
        return len(spec.get("turns") or [])
    if t in ("scene", "tip"):
        return 0
    return 1


def check_stable_slots(old, new, where):
    """Ein Ersatz darf keine gespeicherten Refs (Index + Unterindex) verschieben."""
    if old["type"] in ("vocabIntro", "vocabProd") or new["type"] in ("vocabIntro", "vocabProd"):
        before, after = old.get("vocab") or [], new.get("vocab") or []
        if new["type"] != old["type"] or after[: len(before)] != before:
            raise SystemExit(f"exerciseUpdates {where}: Kartengruppe darf nur hinten wachsen ({before} → {after})")
        return
    if slots(new) != slots(old):
        raise SystemExit(
            f"exerciseUpdates {where}: {old['type']} mit {slots(old)} Teilaufgaben → "
            f"{new['type']} mit {slots(new)} — Refs von „Fehler üben“ würden verrutschen"
        )


LEVEL_ORDER = ["A1", "A2", "B1", "B2", "C1"]


def dedupe_introductions(files, log):
    """Pro Kurs: jede Vokabel nur einmal eingeführt — Niveau für Niveau, innerhalb eines
    Niveaus erst die Lektionen (Kursreihenfolge), dann die Pakete. So kann ein A1-Paket ein
    Wort aus einer A2-Lektion nach vorn holen; die A2-Lektion übt es dann als Wiederholung."""
    for sfx, label in (("", "FR"), ("_de", "DE")):
        seen = {}
        units = files[f"course{sfx}"]["units"]
        packs = files[f"packs{sfx}"]["packs"]
        for level in LEVEL_ORDER:
            for unit in (u for u in units if u["level"] == level):
                for lesson in unit["lessons"]:
                    kept = []
                    for vocab_id in lesson["newVocab"]:
                        if vocab_id in seen:
                            log.append(f"{label}: {vocab_id} aus {lesson['id']} entfernt (eingeführt in {seen[vocab_id]})")
                        else:
                            seen[vocab_id] = lesson["id"]
                            kept.append(vocab_id)
                    lesson["newVocab"] = kept
            for pack in (p for p in packs if p["level"] == level):
                kept = []
                for vocab_id in pack["vocab"]:
                    if vocab_id in seen:
                        log.append(f"{label}: {vocab_id} aus Paket {pack['id']} entfernt (eingeführt in {seen[vocab_id]})")
                    else:
                        seen[vocab_id] = pack["id"]
                        kept.append(vocab_id)
                pack["vocab"] = kept


TYPED = {"conjugation", "translate", "dictation"}


def runtime_items(spec):
    """(Anzahl Laufzeit-Übungen, davon getippt) — wie ExerciseFactory sie baut."""
    t = spec["type"]
    if t in ("vocabIntro", "vocabProd"):
        return len(spec.get("vocab") or []), 0
    if t in ("reading", "listening"):
        total = typed = 0
        for q in spec.get("questions") or []:
            n, k = runtime_items(q)
            total, typed = total + n, typed + k
        return total, typed
    if t == "cloze":
        return 1, 0 if spec.get("choices") else 1
    if t == "roleplay":
        turns = spec.get("turns") or []
        return len(turns), sum(1 for turn in turns if turn.get("typed"))
    if t in ("scene", "tip"):
        return 0, 0
    return 1, 1 if t in TYPED else 0


def lesson_stats(lesson):
    total = typed = 0
    kinds = set()
    for spec in lesson["exercises"]:
        n, k = runtime_items(spec)
        total, typed = total + n, typed + k
        kinds.add(spec["type"])
    return total, typed, "reading" in kinds, "listening" in kinds


def unit_stats(unit):
    """D1 über die ganze Einheit: (Übungen, davon getippt, reading, listening)."""
    stats = [lesson_stats(l) for l in unit["lessons"]]
    return (sum(s[0] for s in stats), sum(s[1] for s in stats),
            any(s[2] for s in stats), any(s[3] for s in stats))


def print_stats(files, touched):
    for sfx in ("", "_de"):
        for unit in files[f"course{sfx}"]["units"]:
            for lesson in unit["lessons"]:
                if lesson["id"] not in touched:
                    continue
                total, typed, reading, listening = lesson_stats(lesson)
                share = typed / total if total else 0
                flags = []
                if lesson.get("kind"):  # D1 gilt hier je Einheit (unten)
                    print(f"  {lesson['id']:18} {total:3} Übungen, {typed:2} getippt ({share:4.0%}) {lesson['kind']}")
                    continue
                if total > 28:
                    flags.append("⚠️ > 28 Übungen")
                if share < 0.30:
                    flags.append("⚠️ getippt < 30 %")
                if typed < 7:
                    flags.append("⚠️ < 7 getippte")
                if not reading:
                    flags.append("⚠️ kein reading")
                if not listening:
                    flags.append("⚠️ kein listening")
                print(f"  {lesson['id']:18} {total:3} Übungen, {typed:2} getippt ({share:4.0%}) {' '.join(flags)}")
            if any(l["id"] in touched and l.get("kind") for l in unit["lessons"]):
                total, typed, reading, listening = unit_stats(unit)
                share = typed / total if total else 0
                flags = []
                if share < 0.30:
                    flags.append("⚠️ getippt < 30 %")
                if not reading:
                    flags.append("⚠️ kein reading")
                if not listening:
                    flags.append("⚠️ kein listening")
                print(f"  Einheit {unit['id']}: {total} Übungen, {typed} getippt ({share:.0%}), "
                      f"reading {'ja' if reading else 'nein'}, listening {'ja' if listening else 'nein'} {' '.join(flags)}")


FILES = [
    "vocabulary", "vocabulary_de", "course", "course_de", "grammar", "grammar_de", "packs", "packs_de",
    "grammar_practice", "grammar_practice_de", "exams", "exams_de",
]


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    dry_run = "--dry-run" in sys.argv
    if not args:
        print(__doc__)
        return 2
    check = "--check" in sys.argv
    files = {name: io.load(name) for name in FILES}
    log = []
    touched = set()
    for path in args:
        with open(path, encoding="utf-8") as f:
            fragment = json.load(f)
        touched |= {l["id"] for u in fragment.get("units", []) for l in u["lessons"]}
        touched |= set(fragment.get("lessonReplace", {}))
        touched |= {l.get("id") for added in fragment.get("addLessons", {}).values() for l in added}
        touched |= set(fragment.get("appendExercises", {}))
        touched |= set(fragment.get("exerciseUpdates", {})) | set(fragment.get("lessonVocab", {}))
        merge(fragment, files, log)
    dedupe_introductions(files, log)
    print("\n".join(log), flush=True)
    if dry_run:
        print("(Probelauf — nichts geschrieben)")
        return 0
    validator = Path(__file__).resolve().parent / "validate_content.py"
    if check:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "Content"
            shutil.copytree(io.CONTENT_DIR, target)
            env = dict(os.environ, FRENCHAPP_CONTENT_DIR=str(target))
            io.CONTENT_DIR = target
            for name in FILES:
                io.save(name, files[name])
            print("\nÜbungsstatistik:")
            print_stats(files, touched)
            print(flush=True)
            extra = ["--grammar-report"] if "--grammar-report" in sys.argv else []
            return subprocess.call([sys.executable, "-B", str(validator), *extra], env=env)
    for name in FILES:
        io.save(name, files[name])
    return subprocess.call([sys.executable, "-B", str(validator)])


if __name__ == "__main__":
    sys.exit(main())
