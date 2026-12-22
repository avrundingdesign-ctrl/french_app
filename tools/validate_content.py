#!/usr/bin/env python3
"""Validiert die gebündelten Inhaltsdaten der Français-App.

Prüft Querverweise (Vokabeln, Verben, Grammatikregeln), Übungs-Specs und
didaktische Mindestanforderungen. Läuft ohne Dependencies:

    python3 tools/validate_content.py
    python3 tools/validate_content.py --grammar-report   # Übungen pro Grammatik-Station

Exit-Code 0 = alles OK, 1 = Fehler gefunden. Die gleichen Prüfungen laufen
zusätzlich als Unit-Tests in der App (ContentTests) — dieses Skript ist der
schnelle Weg ohne Xcode und der Haken für CI/pre-commit.
"""

import json
import os
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from merge_content import unit_stats  # noqa: E402
from station_words import UNIT_TYPES, dialogue_lines, split_line  # noqa: E402

# FRENCHAPP_CONTENT_DIR: eine Kopie prüfen (merge_content.py --check).
CONTENT_DIR = Path(
    os.environ.get("FRENCHAPP_CONTENT_DIR")
    or Path(__file__).resolve().parent.parent / "FrenchApp" / "Resources" / "Content"
)

VALID_TENSES = {
    "present", "imparfait", "passeCompose", "plusQueParfait",
    "futurProche", "futurSimple", "futurAnterieur",
    "conditionnel", "conditionnelPasse", "subjonctifPresent",
}
VALID_LEVELS = {"A1", "A2", "B1", "B2", "C1"}
# Deutsch-Kurs (Gegenrichtung): eigene Tempora des GermanConjugator.
VALID_TENSES_DE = {
    "praesens", "perfekt", "praeteritum", "plusquamperfekt", "futur",
    "konjunktiv2", "imperativ",
}
VALID_GERMAN_VERB_TYPES = {"weak", "strong", "mixed", "modal", "irregular"}
INSEPARABLE_PREFIXES = ("be", "ge", "er", "ver", "zer", "ent", "emp", "miss")
EXAM_SECTION_KINDS = ["listening", "reading", "language", "writing"]
# Prüfungsfragen brauchen keinen Lektionskontext — Vokabel-Typen sind tabu.
EXAM_QUESTION_TYPES = {"mcSentence", "cloze", "translate", "wordOrder", "conjugation", "errorCorrection"}
# Grammatik-Stationen: gleiche Typen wie GrammarPractice.grammarSpecTypes in der App.
GRAMMAR_PRACTICE_TYPES = {"cloze", "conjugation", "mcSentence", "errorCorrection", "wordOrder", "translate"}
# Lektionen: alle Typen, die ExerciseSpecType in der App kennt. Ein unbekannter Typ
# lässt die App beim Laden abstürzen — deshalb hier schon ein Fehler.
LESSON_TYPES = {
    "vocabIntro", "vocabProd", "matching", "cloze", "conjugation", "wordOrder",
    "mcSentence", "translate", "errorCorrection", "reading", "listening", "dictation",
} | UNIT_TYPES  # scene, tip, speak, roleplay: nur in Lektionen
# Einheiten-Aufbau (grammatik-ausbau/FORMAT-EINHEITEN.md).
LESSON_KINDS = {"words", "sentences", "story", "apply", "checkpoint"}
MOODS = {"happy", "oops", "thinking", "wave", "cheer"}
SCENERY_SWIFT = Path(__file__).resolve().parent.parent / "FrenchApp" / "Views" / "Home" / "RoadScenery.swift"
# Fragen zu Lese-/Hörtexten (siehe ExerciseFactory.contextQuestion).
READING_QUESTION_TYPES = {"mcSentence", "cloze", "translate", "errorCorrection"}
LISTENING_QUESTION_TYPES = {"mcSentence", "cloze", "translate", "dictation"}
# Diktat: nur mit iOS-Tastatur + Akzentleiste tippbar (wie ListeningTrainer.typeable),
# und kurz genug, dass man ihn nach zweimal Hören schreiben kann.
DICTATION_CHARS = set("abcdefghijklmnopqrstuvwxyz0123456789 éèêàçùâîôûëïöüœäß'-")
DICTATION_PUNCTUATION = ".,!?;:…«»\"„“”()’"
DICTATION_WORDS = (2, 12)
# Richtwert: Unter dieser Zahl wiederholen sich Stationsrunden (10 Aufgaben) stark,
# und die 90-%-Hürde heißt dort praktisch „fehlerfrei“. Nur Warnung, kein Fehler.
GRAMMAR_PRACTICE_TARGET = 10
GRAMMAR_REPORT = "--grammar-report" in sys.argv
# Überarbeitete Niveaus (Grammatik-Ausbau): hier muss jede Regel eine gegliederte
# Erklärung haben und jede Station schon beim Öffnen eine volle Runde füllen.
# Kurs-Suffix → Niveaus. Wächst mit jedem überarbeiteten Niveau.
GRAMMAR_REWORKED_LEVELS = {"": {"A1"}, "_de": {"A1"}}
GRAMMAR_MIN_EXAMPLES = 6
# Freitext-Regel (tools/freetext_check.py, KONZEPT.md §2): In diesen Einheiten bzw.
# Niveaus sind Verstöße Fehler, sonst eine Sammelwarnung. Wächst mit dem Umbau.
FREETEXT_STRICT = {"": {"A1", "A2", "B1", "B2"}, "_de": {"A1"}}
# Randbedingungen B4, E1, E2 (grammatik-ausbau/RANDBEDINGUNGEN.md): In diesen Lektionen
# (Lektions-IDs oder ganze Niveaus) und den Stationen, deren erste verknüpfte Lektion hier
# liegt, sind Verstöße Fehler, sonst eine Sammelwarnung je Kurs. Wächst mit dem Umbau.
RULES_STRICT_LESSONS = {"": {"A1"}, "_de": {"A1"}}
# B4: Ganze Sätze tippen (Übersetzen, Diktat — auch als Frage in Lese-/Hörtexten) nur im
# Schlussteil der Lektion und höchstens 4-mal. Einzelne Wörter (Lücke, Konjugieren) überall.
SENTENCE_TYPED_TYPES = {"translate", "dictation"}
CLOSING_TYPES = {"translate", "dictation", "reading", "listening"}
MAX_SENTENCE_TYPED = 4
# „Anwenden“ und Treffpunkt: bis zu 8 und ohne Schlussteil-Pflicht (kaum Neues).
FREE_SENTENCE_KINDS = {"apply", "checkpoint"}
MAX_SENTENCE_TYPED_FREE = 8
# E2: Eine Station hat insgesamt mindestens so viele Aufgaben (beim Öffnen: eine Runde).
GRAMMAR_PRACTICE_TOTAL = 15


def load(name):
    with open(CONTENT_DIR / f"{name}.json", encoding="utf-8") as f:
        return json.load(f)


def load_optional(name):
    path = CONTENT_DIR / f"{name}.json"
    if not path.exists():
        return None
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def check_grammar_practice(suffix, rules, check, verbs, errors, lesson_ids=None):
    """Prüft die Übungsbank grammar_practice{suffix}.json (darf fehlen oder leer sein)."""
    name = f"grammar_practice{suffix}"
    data = load_optional(name)
    if data is None:
        return {}
    bank = data.get("exercises")
    if not isinstance(bank, dict):
        errors.append(f"{name}: Feld 'exercises' muss ein Objekt {{Regel-ID: [Übungen]}} sein")
        return {}
    for rule_id, specs in bank.items():
        if rule_id not in rules:
            errors.append(f"{name}: unbekannte Regel-ID {rule_id}")
        if not isinstance(specs, list):
            errors.append(f"{name} {rule_id}: erwartet eine Liste von Übungen")
            continue
        for i, ex in enumerate(specs):
            where = f"{name} {rule_id} ex{i}"
            gate = ex.get("afterLesson")
            if gate is not None and lesson_ids is not None and gate not in lesson_ids:
                errors.append(f"{where}: afterLesson {gate} ist keine Lektion dieses Kurses")
            if ex.get("type") not in GRAMMAR_PRACTICE_TYPES:
                errors.append(f"{where}: Typ {ex.get('type')} hier nicht erlaubt ({sorted(GRAMMAR_PRACTICE_TYPES)})")
                continue
            try:
                check(ex, where, verbs, errors)
            except KeyError as missing:
                errors.append(f"{where}: Pflichtfeld {missing} fehlt")
    return bank


def grammar_practice_counts(rules, course, bank, target_key):
    """Übungen pro Station — gezählt wie GrammarPractice.allExercises in der App:
    Überarbeitete Regeln (mit sections) nur die Übungsbank. Sonst Grammatik-Übungen
    der verknüpften Lektionen + Beispielsätze (≥ 3 Wörter in der Lernsprache) + Bank."""
    counts = {}
    for rule_id, rule in rules.items():
        own = [ex for ex in bank.get(rule_id, []) if ex.get("type") in GRAMMAR_PRACTICE_TYPES]
        if rule.get("sections"):
            counts[rule_id] = len(own)
            continue
        n = len(own)
        for unit in course["units"]:
            for lesson in unit["lessons"]:
                if rule_id in (lesson.get("grammar") or []):
                    n += sum(1 for ex in lesson["exercises"] if ex["type"] in GRAMMAR_PRACTICE_TYPES)
        n += sum(1 for ex in rule["examples"] if len(ex[target_key].split(" ")) >= 3)
        counts[rule_id] = n
    return counts


def sentence_tasks(exercises):
    """B4: Satz-Tippaufgaben einer Lektion als (Index, Unterindex oder None) und der
    Beginn des Schlussteils — des zusammenhängenden Blocks am Lektionsende aus
    translate-, dictation-, reading- und listening-Specs."""
    tasks = []
    for i, ex in enumerate(exercises):
        if ex.get("type") in SENTENCE_TYPED_TYPES:
            tasks.append((i, None))
        elif ex.get("type") in ("reading", "listening"):
            tasks += [(i, k) for k, q in enumerate(ex.get("questions") or [])
                      if q.get("type") in SENTENCE_TYPED_TYPES]
        elif ex.get("type") == "roleplay":
            tasks += [(i, k) for k, turn in enumerate(ex.get("turns") or []) if turn.get("typed")]
    closing = len(exercises)
    while closing > 0 and exercises[closing - 1].get("type") in CLOSING_TYPES:
        closing -= 1
    return tasks, closing


def task_ref(task):
    index, sub = task
    return f"#{index}" + (f".{sub}" if sub is not None else "")


def sentence_limit(lesson):
    return MAX_SENTENCE_TYPED_FREE if lesson.get("kind") in FREE_SENTENCE_KINDS else MAX_SENTENCE_TYPED


def sentence_findings(lesson):
    """B4-Befunde einer Lektion als Texte (leer = eingehalten)."""
    tasks, closing = sentence_tasks(lesson["exercises"])
    out = []
    limit = sentence_limit(lesson)
    if len(tasks) > limit:
        out.append(f"{len(tasks)} Satz-Tippaufgaben, höchstens {limit}")
    early = [] if lesson.get("kind") in FREE_SENTENCE_KINDS else [t for t in tasks if t[0] < closing]
    if early:
        out.append(f"Satz-Tippaufgabe vor dem Schlussteil (ab #{closing}): {', '.join(map(task_ref, early))}")
    return out


def is_strict_lesson(suffix, lesson_id, level):
    strict = RULES_STRICT_LESSONS.get(suffix, set())
    return lesson_id in strict or level in strict


def check_lesson_rules(suffix, label, course, errors, warnings):
    """Randbedingung B4 je Lektion: Fehler in RULES_STRICT_LESSONS, sonst Sammelwarnung."""
    too_many = too_early = 0
    for unit in course["units"]:
        for lesson in unit["lessons"]:
            found = sentence_findings(lesson)
            if is_strict_lesson(suffix, lesson["id"], unit["level"]):
                errors += [f"{lesson['id']}: {f} (B4)" for f in found]
            else:
                too_many += any("höchstens" in f for f in found)
                too_early += any(f.startswith("Satz-Tippaufgabe vor") for f in found)
    if too_many or too_early:
        warnings.append(
            f"{label}: B4 — {too_many} Lektionen mit > {MAX_SENTENCE_TYPED} Satz-Tippaufgaben, "
            f"{too_early} mit einer vor dem Schlussteil (tools/lesson_sheet.py)"
        )


def check_grammar_structure(suffix, title, rules, course, bank, errors, warnings):
    """Gegliederte Erklärungen (sections), Öffnungspunkt (opensAfter) und — für
    überarbeitete Niveaus — Mindestanforderungen an Erklärung und Station."""
    lessons = [l for u in course["units"] for l in u["lessons"]]
    order = [l["id"] for l in lessons]
    linked = {}
    for i, lesson in enumerate(lessons):
        for rule_id in lesson.get("grammar") or []:
            linked.setdefault(rule_id, []).append(i)
    reworked = GRAMMAR_REWORKED_LEVELS.get(suffix, set())
    level_of = {l["id"]: u["level"] for u in course["units"] for l in u["lessons"]}
    missing_text, thin_opening, rows, late = [], [], [], []

    for rule_id, rule in rules.items():
        where = f"Regel {rule_id}"
        opens = rule.get("opensAfter")
        if opens is not None and opens not in order:
            errors.append(f"{where}: opensAfter {opens} ist keine Lektion dieses Kurses")
            continue
        first = linked.get(rule_id, [None])[0]
        # Stationen, deren erste Lektion schon nach den Randbedingungen umgebaut ist.
        strict = first is not None and is_strict_lesson(suffix, order[first], level_of[order[first]])
        # Eine Station darf zusammen mit ihrer Lektion öffnen (opensAfter = die Lektion
        # davor), damit man die Erklärung schon vor der Lektion lesen kann — nicht früher.
        # Die Lektion davor darf auch der Treffpunkt der vorigen Einheit sein.
        if opens is not None and first is not None and order.index(opens) < first - 1:
            errors.append(f"{where}: opensAfter {opens} liegt mehr als eine Lektion vor der ersten verknüpften Lektion")
        # E1: Sie öffnet aber auch nicht später.
        if first is not None and first > 0:
            opening_at = order.index(opens) if opens else first
            if opening_at > first - 1:
                if strict:
                    errors.append(f"{where}: öffnet erst nach {order[opening_at]}, nicht mit ihrer Lektion "
                                  f"{order[first]} — opensAfter {order[first - 1]} (E1)")
                else:
                    late.append(rule_id)

        sections = rule.get("sections")
        if sections is not None:
            if not isinstance(sections, list) or not sections:
                errors.append(f"{where}: sections muss eine nicht-leere Liste sein")
                sections = []
            for k, section in enumerate(sections):
                if not isinstance(section.get("title"), str) or not section["title"].strip():
                    errors.append(f"{where} Abschnitt {k}: Titel fehlt")
                table = section.get("table")
                if table is not None:
                    rows_ = table.get("rows")
                    if not isinstance(rows_, list) or not rows_ or not all(isinstance(r, list) and r for r in rows_):
                        errors.append(f"{where} Abschnitt {k}: Tabelle braucht Zeilen")
                        continue
                    widths = {len(r) for r in rows_}
                    if table.get("headers"):
                        widths.add(len(table["headers"]))
                    if len(widths) != 1:
                        errors.append(f"{where} Abschnitt {k}: Tabellenzeilen unterschiedlich breit {sorted(widths)}")
                for ex in section.get("examples") or []:
                    if not ex.get("fr") or not ex.get("de"):
                        errors.append(f"{where} Abschnitt {k}: Beispiel ohne fr/de")

        if rule["level"] not in reworked and not strict:
            continue
        opening = order.index(opens) if opens else first
        own = [ex for ex in bank.get(rule_id, []) if ex.get("type") in GRAMMAR_PRACTICE_TYPES]
        at_open = sum(1 for ex in own
                      if ex.get("afterLesson") is None or (ex["afterLesson"] in order and order.index(ex["afterLesson"]) <= (opening or 0)))
        has_table = any(sec.get("table") for sec in (sections or []))
        full_text = bool(sections) and has_table and len(rule["examples"]) >= GRAMMAR_MIN_EXAMPLES
        # E2 für umgebaute Stationen: eine volle Runde beim Öffnen, insgesamt genug.
        if strict and at_open < GRAMMAR_PRACTICE_TARGET:
            errors.append(f"{where}: nur {at_open} Aufgaben beim Öffnen, mindestens {GRAMMAR_PRACTICE_TARGET} (E2)")
        if strict and len(own) < GRAMMAR_PRACTICE_TOTAL:
            errors.append(f"{where}: nur {len(own)} Aufgaben in der Übungsbank, mindestens {GRAMMAR_PRACTICE_TOTAL} (E2)")
        if rule["level"] not in reworked:
            continue
        if not full_text:
            missing_text.append(rule_id)
        if at_open < GRAMMAR_PRACTICE_TARGET:
            thin_opening.append(rule_id)
        rows.append((rule, order[opening] if opening is not None else "–", at_open, len(own), full_text))

    if late:
        warnings.append(f"{title}: {len(late)} Stationen öffnen erst nach ihrer Lektion (E1; opensAfter = Lektion davor)")
    for level in sorted(reworked):
        if missing_text:
            warnings.append(
                f"{title} {level}: {len(missing_text)} Regeln noch ohne ausführliche Erklärung "
                f"(sections mit Tabelle + ≥ {GRAMMAR_MIN_EXAMPLES} Beispiele; Details: --grammar-report)"
            )
        if thin_opening:
            warnings.append(
                f"{title} {level}: {len(thin_opening)} Stationen mit < {GRAMMAR_PRACTICE_TARGET} Aufgaben "
                f"beim Öffnen (Details: --grammar-report)"
            )
    if GRAMMAR_REPORT and rows:
        print(f"\n{title} — überarbeitete Stationen: Öffnung nach · Aufgaben beim Öffnen/gesamt · Erklärung")
        for rule, opening, at_open, total, full_text in rows:
            mark = "   " if at_open >= GRAMMAR_PRACTICE_TARGET and full_text else "⚠️ "
            print(f"    {mark}{rule['id']:<24} {opening:<16} {at_open:3d}/{total:<3d} "
                  f"{'ausführlich' if full_text else 'kurz'}")


def report_grammar_practice(title, rules, counts, bank, warnings):
    thin = [r for r, n in counts.items() if n < GRAMMAR_PRACTICE_TARGET]
    if thin:
        warnings.append(
            f"{title}: {len(thin)} von {len(rules)} Grammatik-Stationen mit weniger als "
            f"{GRAMMAR_PRACTICE_TARGET} Übungen (Details: --grammar-report)"
        )
    if not GRAMMAR_REPORT:
        return
    print(f"\n{title} — Übungen pro Grammatik-Station (Richtwert ≥ {GRAMMAR_PRACTICE_TARGET}, davon aus Übungsbank)")
    for level in sorted({r["level"] for r in rules.values()}):
        level_rules = [r for r in rules.values() if r["level"] == level]
        level_thin = sum(1 for r in level_rules if counts[r["id"]] < GRAMMAR_PRACTICE_TARGET)
        print(f"  {level}: {len(level_rules)} Stationen, {level_thin} unter Richtwert")
        for rule in level_rules:
            n = counts[rule["id"]]
            mark = "⚠️ " if n < GRAMMAR_PRACTICE_TARGET else "   "
            from_bank = len(bank.get(rule["id"], []))
            print(f"    {mark}{n:3d} ({from_bank:2d})  {rule['id']:<32} {rule['title']}")


def check_dictation(ex, where, target_key, errors):
    sentence = ex.get(target_key) or ""
    other = "de" if target_key == "fr" else "fr"
    if not sentence or not ex.get(other):
        errors.append(f"{where}: Diktat braucht fr und de")
        return
    words = sentence.split()
    if not DICTATION_WORDS[0] <= len(words) <= DICTATION_WORDS[1]:
        errors.append(f"{where}: Diktat mit {len(words)} Wörtern (erlaubt {DICTATION_WORDS[0]}–{DICTATION_WORDS[1]})")
    cleaned = sentence.lower()
    for ch in DICTATION_PUNCTUATION:
        cleaned = cleaned.replace(ch, " " if ch != "’" else "'")
    odd = sorted(set(cleaned) - DICTATION_CHARS)
    if odd:
        errors.append(f"{where}: Diktat enthält nicht tippbare Zeichen {odd}")


def check_word_orders(ex, where, target_key, errors):
    """G8: Andere Reihenfolgen bestehen aus genau den Wörtern, die man legen kann."""
    words = sorted(ex[target_key].lower().split())
    for alternative in ex.get("altAnswers") or []:
        if sorted(alternative.lower().split()) != words:
            errors.append(f"{where}: altAnswer {alternative!r} hat andere Wörter als {ex[target_key]!r}")


def filled(value):
    return isinstance(value, str) and bool(value.strip())


def check_line(line, where, errors):
    """Gesprächszeile {fr, de, mood?} — fehlt eine Sprache, lädt die App den Kurs nicht."""
    if not isinstance(line, dict) or not filled(line.get("fr")) or not filled(line.get("de")):
        errors.append(f"{where}: braucht fr und de")
        return
    if line.get("mood") is not None and line["mood"] not in MOODS:
        errors.append(f"{where}: unbekannter mood {line['mood']!r} ({sorted(MOODS)})")


def check_same_lines(first, second, where, names, errors):
    a, b = len(dialogue_lines(first)), len(dialogue_lines(second))
    if a != b:
        errors.append(f"{where}: {names[0]} hat {a} Zeilen, {names[1]} {b}")


def check_turn(turn, where, target_key, errors):
    for key in ("speaker", "task"):
        if not filled(turn.get(key)):
            errors.append(f"{where}: {key} fehlt")
    if turn.get("line") is not None:
        check_line(turn["line"], f"{where} line", errors)
    options, typed = turn.get("options"), turn.get("typed")
    if (options is None) == (typed is None):
        errors.append(f"{where}: genau eins von options und typed")
        return
    if typed is not None:
        check_line(typed, f"{where} typed", errors)
        for key in ("reaction", "wrongReaction"):
            if typed.get(key) is None:
                errors.append(f"{where}: typed ohne {key}")
            else:
                check_line(typed[key], f"{where} {key}", errors)
        return
    if not 2 <= len(options) <= 4:
        errors.append(f"{where}: 2–4 options, hat {len(options)}")
    correct = sum(1 for o in options if o.get("correct") is True)
    if correct != 1:
        errors.append(f"{where}: genau eine Option braucht correct: true, hat {correct}")
    texts = [o.get(target_key) for o in options]
    if len(set(texts)) != len(texts):
        errors.append(f"{where}: doppelte Optionstexte")
    for k, option in enumerate(options):
        check_line(option, f"{where} option {k}", errors)
        if option.get("reaction") is None:
            errors.append(f"{where} option {k}: reaction fehlt")
        else:
            check_line(option["reaction"], f"{where} option {k} reaction", errors)


def check_unit_spec(ex, where, target_key, rules, errors, warnings):
    """scene, tip, speak, roleplay. Vokabel-IDs prüft die Lektionsschleife."""
    t = ex["type"]
    passage, translation = ex.get("passage"), ex.get("translation")
    if t == "scene":
        if not filled(passage) or not filled(translation):
            errors.append(f"{where}: scene braucht passage und translation")
            return
        check_same_lines(passage, translation, where, ("passage", "translation"), errors)
        for line in dialogue_lines(passage):
            if not split_line(line)[0]:
                warnings.append(f"{where}: Zeile ohne „Name : Text“: {line.strip()!r}")
    elif t == "tip":
        if not filled(ex.get("text")):
            errors.append(f"{where}: tip ohne text")
        if not filled(ex.get("fr")) or not filled(ex.get("de")):
            errors.append(f"{where}: tip ohne Beispiel (fr und de)")
        else:
            check_same_lines(ex["fr"], ex["de"], where, ("fr", "de"), errors)
        if ex.get("rule") is not None and ex["rule"] not in rules:
            errors.append(f"{where}: unbekannte Regel {ex['rule']}")
    elif t == "speak":
        if passage is None and ex.get("role") is None:
            if not filled(ex.get("fr")) or not filled(ex.get("de")):
                errors.append(f"{where}: speak braucht fr und de")
            return
        role = ex.get("role")
        if not filled(passage) or not filled(role):
            errors.append(f"{where}: speak als Rolle braucht passage und role")
            return
        if not any(split_line(line)[0] == role for line in dialogue_lines(passage)):
            errors.append(f"{where}: keine Zeile der role {role}")
        check_same_lines(passage, translation, where, ("passage", "translation"), errors)
    else:
        if not filled(ex.get("role")):
            errors.append(f"{where}: roleplay ohne role")
        if not ex.get("turns"):
            errors.append(f"{where}: roleplay ohne turns")
        for k, turn in enumerate(ex.get("turns") or []):
            check_turn(turn, f"{where} turn {k}", target_key, errors)


def scenery_names():
    """Kulissennamen aus den case-Zeilen von `enum SceneryProp` (Postkartenmotive)."""
    names, inside = set(), False
    for line in SCENERY_SWIFT.read_text(encoding="utf-8").splitlines() if SCENERY_SWIFT.exists() else []:
        if line.startswith("enum SceneryProp"):
            inside = True
        elif inside:
            if re.match(r"\s*(var|func) |}", line):
                break
            match = re.match(r"\s*case ([\w, ]+)$", line)
            if match:
                names.update(name.strip() for name in match.group(1).split(",") if name.strip())
    return names


def check_units(label, course, errors, warnings):
    """Einheiten-Aufbau: kind, Treffpunkt, Postkarte und D1 je Einheit."""
    motifs = scenery_names()
    for unit in course["units"]:
        where = f"Einheit {unit['id']}"
        lessons = unit["lessons"]
        postcard = unit.get("postcard")
        if postcard is not None:
            missing = [k for k in ("motif", "from", "fr", "de") if not filled(postcard.get(k))]
            if missing:
                errors.append(f"{where}: postcard ohne {', '.join(missing)}")
            if filled(postcard.get("motif")) and postcard["motif"] not in motifs:
                errors.append(f"{where}: postcard.motif {postcard['motif']!r} ist keine Kulisse (SceneryProp)")
        for i, lesson in enumerate(lessons):
            kind = lesson.get("kind")
            if kind is None:
                continue
            if kind not in LESSON_KINDS:
                errors.append(f"{lesson['id']}: unbekanntes kind {kind!r}")
            if any(ex.get("type") == "conjugation" or
                   any(q.get("type") == "conjugation" for q in ex.get("questions") or [])
                   for ex in lesson["exercises"]):
                warnings.append(f"{label}: {lesson['id']} hat Konjugationsübungen (im neuen Aufbau steht die Tabelle in der Station)")
            if kind != "checkpoint":
                continue
            if i != len(lessons) - 1:
                errors.append(f"{lesson['id']}: checkpoint muss die letzte Lektion der Einheit sein")
            if lesson.get("newVocab"):
                errors.append(f"{lesson['id']}: checkpoint führt keine Wörter ein (newVocab leer)")
            if lesson.get("grammar"):
                errors.append(f"{lesson['id']}: checkpoint verknüpft keine Regeln (grammar fehlt)")
            for key in ("goal", "postcard"):
                if not unit.get(key):
                    errors.append(f"{where}: hat einen Treffpunkt, aber kein {key}")
        if lessons and all(l.get("kind") for l in lessons):
            total, typed, reading, listening = unit_stats(unit)
            found = []
            if total and typed < 0.3 * total:
                found.append(f"getippt {typed / total:.0%} (≥ 30 %)")
            found += [f"kein {name}" for name, there in (("reading", reading), ("listening", listening)) if not there]
            if found:
                warnings.append(f"{label}: {where}: D1 — {', '.join(found)}")


def check_lesson_spec(ex, where, check, verbs, target_key, errors, rules=(), warnings=None):
    """Lektions-Spec: Typ bekannt, Lese-/Hör-/Diktataufgaben samt ihrer Fragen."""
    t = ex.get("type")
    if t not in LESSON_TYPES:
        errors.append(f"{where}: unbekannter Typ {t!r} (die App würde beim Laden abstürzen)")
        return
    if t in UNIT_TYPES:
        check_unit_spec(ex, where, target_key, rules, errors, warnings if warnings is not None else [])
        return
    if t == "dictation":
        check_dictation(ex, where, target_key, errors)
        return
    if t not in ("reading", "listening"):
        check(ex, where, verbs, errors)
        return

    questions = ex.get("questions") or []
    allowed = READING_QUESTION_TYPES if t == "reading" else LISTENING_QUESTION_TYPES
    if t == "reading":
        if not (ex.get("passage") or "").strip():
            errors.append(f"{where}: reading ohne passage")
        if not 2 <= len(questions) <= 4:
            errors.append(f"{where}: reading braucht 2–4 Fragen, hat {len(questions)}")
    else:
        if not 1 <= len(questions) <= 4:
            errors.append(f"{where}: listening braucht 1–4 Fragen, hat {len(questions)}")
        needs_script = any(q.get("type") in ("mcSentence", "translate") for q in questions)
        if needs_script and not (ex.get("audioScript") or "").strip():
            errors.append(f"{where}: listening mit Verständnisfragen braucht audioScript")
        if ex.get("passage"):
            errors.append(f"{where}: listening zeigt keinen Text — passage gehört zu reading")
    for i, question in enumerate(questions):
        q_where = f"{where} q{i}"
        q_type = question.get("type")
        if q_type not in allowed:
            errors.append(f"{q_where}: Typ {q_type!r} in {t} nicht erlaubt ({sorted(allowed)})")
            continue
        try:
            if q_type == "dictation":
                check_dictation(question, q_where, target_key, errors)
            else:
                check(question, q_where, verbs, errors)
        except KeyError as missing:
            errors.append(f"{q_where}: Pflichtfeld {missing} fehlt")


def check_spec(ex, where, verbs, errors):
    """Typ-spezifische Prüfung eines Übungs-Specs (Lektion und Prüfung)."""
    t = ex["type"]
    if t == "conjugation":
        if ex["verb"] not in verbs:
            errors.append(f"{where}: Verb {ex['verb']} fehlt")
        if ex.get("tense", "present") not in VALID_TENSES:
            errors.append(f"{where}: unbekanntes Tempus {ex.get('tense')}")
        if not 0 <= ex.get("person", -1) <= 5:
            errors.append(f"{where}: person fehlt/ungültig")
    elif t == "cloze":
        if "___" not in ex["text"]:
            errors.append(f"{where}: Cloze ohne ___")
        if "choices" in ex:
            if ex["answer"] not in ex["choices"]:
                errors.append(f"{where}: answer nicht in choices")
            if len(set(ex["choices"])) < 3:
                errors.append(f"{where}: weniger als 3 eindeutige choices")
    elif t in ("mcSentence", "errorCorrection"):
        distractors = ex.get("distractors") or []
        if len(set(distractors)) < 2:
            errors.append(f"{where}: weniger als 2 Distraktoren")
        if ex["answer"] in distractors:
            errors.append(f"{where}: answer ist auch Distraktor")
    elif t == "translate":
        if not ex.get("de") or not ex.get("fr"):
            errors.append(f"{where}: translate braucht de und fr")
    elif t == "wordOrder":
        if len(ex["fr"].split(" ")) < 3:
            errors.append(f"{where}: wordOrder unter 3 Wörtern")
        check_word_orders(ex, where, "fr", errors)
    elif t in ("vocabIntro", "vocabProd"):
        if not ex.get("vocab"):
            errors.append(f"{where}: {t} ohne vocab-Liste")


def check_spec_de(ex, where, verbs_de, errors):
    """Spec-Prüfung für den Deutsch-Kurs: de ist Zielsprache, Tempora
    und Personenregeln folgen dem GermanConjugator."""
    t = ex["type"]
    if t == "conjugation":
        verb = verbs_de.get(ex["verb"])
        if verb is None:
            errors.append(f"{where}: Verb {ex['verb']} fehlt in verbs_de")
            return
        tense = ex.get("tense", "praesens")
        if tense not in VALID_TENSES_DE:
            errors.append(f"{where}: unbekanntes Tempus {tense}")
        person = ex.get("person", -1)
        if tense == "imperativ":
            if person not in (1, 4, 5):
                errors.append(f"{where}: Imperativ nur für du/ihr/Sie (1/4/5)")
            if verb["type"] in ("modal",) or (verb.get("present") and not verb.get("imperative")):
                errors.append(f"{where}: {ex['verb']} hat keinen Imperativ")
        elif not 0 <= person <= 5:
            errors.append(f"{where}: person fehlt/ungültig")
        has_praeteritum = bool(
            verb.get("praeteritum") or verb.get("praeteritumStem") or verb["type"] == "weak"
        )
        if tense in ("praeteritum", "plusquamperfekt") and not has_praeteritum:
            errors.append(f"{where}: {ex['verb']} hat kein Präteritum (Tabelle/Stamm/schwache Regel)")
        if tense == "plusquamperfekt" and not verb.get("participle") and verb["type"] != "weak":
            errors.append(f"{where}: {ex['verb']} hat kein Partizip für das Plusquamperfekt")
        if tense == "konjunktiv2" and not verb.get("konjunktivII") and verb["type"] == "modal":
            errors.append(f"{where}: {ex['verb']} (Modalverb) hat kein Konjunktiv-II-Override — würde-Form ist hier falsch")
        if tense == "perfekt" and verb["type"] != "weak" and not verb.get("participle"):
            errors.append(f"{where}: {ex['verb']} hat kein Partizip für das Perfekt")
    elif t == "cloze":
        if "___" not in ex["text"]:
            errors.append(f"{where}: Cloze ohne ___")
        if "choices" in ex:
            if ex["answer"] not in ex["choices"]:
                errors.append(f"{where}: answer nicht in choices")
    elif t in ("mcSentence", "errorCorrection"):
        distractors = ex.get("distractors") or []
        if len(set(distractors)) < 2:
            errors.append(f"{where}: weniger als 2 Distraktoren")
        if ex["answer"] in distractors:
            errors.append(f"{where}: answer ist auch Distraktor")
    elif t == "translate":
        if not ex.get("de") or not ex.get("fr"):
            errors.append(f"{where}: translate braucht de und fr")
    elif t == "wordOrder":
        # Zielsatz ist hier das de-Feld.
        if len(ex["de"].split(" ")) < 3:
            errors.append(f"{where}: wordOrder unter 3 Wörtern")
        check_word_orders(ex, where, "de", errors)
    elif t in ("vocabIntro", "vocabProd"):
        if not ex.get("vocab"):
            errors.append(f"{where}: {t} ohne vocab-Liste")


def validate_german_course(vocab, errors, warnings):
    """Prüft das _de-Dateiset der Gegenrichtung (Frankophone lernen Deutsch)."""
    verbs_de = {v["infinitive"]: v for v in load("verbs_de")["verbs"]}
    for name, verb in verbs_de.items():
        if verb["type"] not in VALID_GERMAN_VERB_TYPES:
            errors.append(f"verbs_de {name}: unbekannter Typ {verb['type']}")
        if verb["type"] in ("strong", "mixed") and not verb.get("participle"):
            errors.append(f"verbs_de {name}: starkes/gemischtes Verb ohne Partizip")
        if verb["type"] == "irregular" and not verb.get("present"):
            errors.append(f"verbs_de {name}: unregelmäßig ohne Präsenstabelle")
        for key in ("present", "praeteritum", "konjunktivII"):
            if verb.get(key) and len(verb[key]) != 6:
                errors.append(f"verbs_de {name}: {key} braucht 6 Formen")
        if verb.get("imperative") and len(verb["imperative"]) != 3:
            errors.append(f"verbs_de {name}: imperative braucht 3 Formen (du/ihr/Sie)")
        prefix = verb.get("separablePrefix")
        bare = name[5:] if name.startswith("sich ") else name  # Reflexive: "sich anziehen" → "anziehen"
        if prefix and not bare.startswith(prefix):
            errors.append(f"verbs_de {name}: separablePrefix ist kein Präfix des Infinitivs")

    rules_de = {r["id"]: r for r in load("grammar_de")["rules"]}
    for rule_id, rule in rules_de.items():
        if not rule_id.startswith("de_g_"):
            errors.append(f"Regel {rule_id}: de_g_-Präfix fehlt")
        if rule["level"] not in VALID_LEVELS:
            errors.append(f"Regel {rule_id}: ungültiges Niveau")
        for infinitive in rule.get("verbTables") or []:
            if infinitive not in verbs_de:
                errors.append(f"Regel {rule_id}: Verb {infinitive} fehlt in verbs_de")

    course = load("course_de")
    lesson_count = spec_count = 0
    new_vocab: list[str] = []
    lesson_ids: list[str] = []
    for unit in course["units"]:
        if unit["level"] not in VALID_LEVELS:
            errors.append(f"Einheit {unit['id']}: ungültiges Niveau")
        for lesson in unit["lessons"]:
            lesson_count += 1
            lesson_ids.append(lesson["id"])
            if not lesson["id"].startswith("de_"):
                errors.append(f"{lesson['id']}: de_-Präfix fehlt (Kollisionsgefahr mit FR-Kurs)")
            new_vocab += lesson["newVocab"]
            for grammar_id in lesson.get("grammar") or []:
                if grammar_id not in rules_de:
                    errors.append(f"{lesson['id']}: Regel {grammar_id} fehlt")
            for vocab_id in lesson["newVocab"]:
                if vocab_id not in vocab:
                    errors.append(f"{lesson['id']}: Vokabel {vocab_id} fehlt")
            if len(lesson["exercises"]) < 5:
                errors.append(f"{lesson['id']}: nur {len(lesson['exercises'])} Übungs-Specs")
            for i, ex in enumerate(lesson["exercises"]):
                spec_count += 1
                where = f"{lesson['id']} ex{i}"
                for vocab_id in ex.get("vocab") or []:
                    if vocab_id not in vocab:
                        errors.append(f"{where}: Vokabel {vocab_id} fehlt")
                try:
                    check_lesson_spec(ex, where, check_spec_de, verbs_de, "de", errors, rules_de, warnings)
                except KeyError as missing:
                    errors.append(f"{where}: Pflichtfeld {missing} fehlt")

    dupes = {l for l in lesson_ids if lesson_ids.count(l) > 1}
    if dupes:
        errors.append(f"Doppelte DE-Lektions-IDs: {sorted(dupes)}")
    # Duplikatprüfung pro Kurs — der DE-Kurs darf FR-Vokabeln erneut einführen.
    dupes = {v for v in new_vocab if new_vocab.count(v) > 1}
    if dupes:
        errors.append(f"DE-Kurs: Vokabeln mehrfach eingeführt: {sorted(dupes)}")

    check_units("DE-Kurs", course, errors, warnings)
    check_lesson_rules("_de", "DE-Kurs", course, errors, warnings)
    bank_de = check_grammar_practice("_de", rules_de, check_spec_de, verbs_de, errors, set(lesson_ids))
    check_grammar_structure("_de", "DE-Kurs", rules_de, course, bank_de, errors, warnings)
    report_grammar_practice(
        "DE-Kurs", rules_de, grammar_practice_counts(rules_de, course, bank_de, "de"), bank_de, warnings
    )

    exams = load("exams_de")["exams"]
    exam_question_count = 0
    for exam in exams:
        if exam["level"] not in VALID_LEVELS:
            errors.append(f"{exam['id']}: ungültiges Niveau")
        if exam.get("durationMinutes", 0) < 10:
            errors.append(f"{exam['id']}: durationMinutes fehlt/zu kurz")
        kinds = [s["kind"] for s in exam["sections"]]
        if kinds != EXAM_SECTION_KINDS:
            errors.append(f"{exam['id']}: Teile {kinds}, erwartet {EXAM_SECTION_KINDS}")
        for section in exam["sections"]:
            if not section.get("intro"):
                errors.append(f"{exam['id']} {section['kind']}: intro fehlt")
            question_count = 0
            for ti, task in enumerate(section["tasks"]):
                if section["kind"] == "listening" and not task.get("audioScript"):
                    errors.append(f"{exam['id']} listening t{ti}: audioScript fehlt")
                if section["kind"] == "reading" and not task.get("passage"):
                    errors.append(f"{exam['id']} reading t{ti}: passage fehlt")
                for qi, ex in enumerate(task["questions"]):
                    question_count += 1
                    exam_question_count += 1
                    where = f"{exam['id']} {section['kind']} t{ti} q{qi}"
                    if ex["type"] not in EXAM_QUESTION_TYPES:
                        errors.append(f"{where}: Typ {ex['type']} in Prüfungen nicht erlaubt")
                        continue
                    check_spec_de(ex, where, verbs_de, errors)
            if question_count < 4:
                errors.append(f"{exam['id']} {section['kind']}: nur {question_count} Fragen")

    pairs = load("listening_de")["minimalPairs"]
    if len(pairs) < 20:
        errors.append(f"listening_de: nur {len(pairs)} Minimal-Paare — mindestens 20")
    seen_pairs = set()
    for i, pair in enumerate(pairs):
        where = f"listening_de[{i}]"
        if not all(pair.get(k) for k in ("a", "b", "deA", "deB", "contrast")):
            errors.append(f"{where}: Feld fehlt/leer")
            continue
        if pair["a"] == pair["b"]:
            errors.append(f"{where}: a und b identisch")
        key = tuple(sorted((pair["a"], pair["b"])))
        if key in seen_pairs:
            errors.append(f"{where}: Paar {key} doppelt")
        seen_pairs.add(key)

    # Gespiegelte Wortschatz-Pakete des Deutsch-Kurses.
    packs_de = load("packs_de")["packs"]
    pack_ids = [p["id"] for p in packs_de]
    if len(pack_ids) != len(set(pack_ids)):
        errors.append("Doppelte DE-Paket-IDs")
    pack_vocab_de: list[str] = []
    for pack in packs_de:
        if not pack["id"].startswith("de_pack_"):
            errors.append(f"{pack['id']}: de_pack_-Präfix fehlt")
        if pack["level"] not in VALID_LEVELS:
            errors.append(f"{pack['id']}: ungültiges Niveau")
        if len(pack["vocab"]) < 15:
            errors.append(f"{pack['id']}: nur {len(pack['vocab'])} Wörter — mindestens 15")
        for vocab_id in pack["vocab"]:
            pack_vocab_de.append(vocab_id)
            if vocab_id not in vocab:
                errors.append(f"{pack['id']}: Vokabel {vocab_id} fehlt")
            if vocab_id in new_vocab:
                errors.append(f"{pack['id']}: {vocab_id} wird schon von einer DE-Lektion eingeführt")
    dupes = {v for v in pack_vocab_de if pack_vocab_de.count(v) > 1}
    if dupes:
        errors.append(f"Vokabeln in mehreren DE-Paketen: {sorted(dupes)}")

    # challenges_de ist in 5b bewusst leer, muss aber laden.
    load("challenges_de")

    print(
        f"DE-Kurs: {len(verbs_de)} Verben · {len(rules_de)} Regeln · "
        f"{lesson_count} Lektionen · {spec_count} Übungs-Specs · "
        f"{len(exams)} Prüfung(en) mit {exam_question_count} Fragen · {len(pairs)} Minimal-Paare · "
        f"{len(packs_de)} Pakete mit {len(pack_vocab_de)} Wörtern"
    )
    return set(new_vocab) | set(pack_vocab_de)


def main() -> int:
    errors: list[str] = []
    warnings: list[str] = []

    vocab = {v["id"] for v in load("vocabulary")["vocabulary"]}
    vocab_list = [v["id"] for v in load("vocabulary")["vocabulary"]]
    for vocab_id in load("vocabulary_de")["updates"]:
        if vocab_id not in vocab:
            errors.append(f"vocabulary_de.json: Vokabel {vocab_id} fehlt in vocabulary.json")
    if len(vocab) != len(vocab_list):
        dupes = {v for v in vocab_list if vocab_list.count(v) > 1}
        errors.append(f"Doppelte Vokabel-IDs: {sorted(dupes)}")

    verbs = {v["infinitive"]: v for v in load("verbs")["verbs"]}
    for name, verb in verbs.items():
        if verb["group"] == 3 and "present" not in verb and not name.startswith(("offrir", "ouvrir")):
            # erLike-Verben (offrir/ouvrir) werden regelbasiert generiert.
            if name not in ("offrir", "ouvrir", "découvrir", "souffrir"):
                errors.append(f"Verb {name}: Gruppe 3 ohne Präsensformen")
        if "present" in verb and len(verb["present"]) != 6:
            errors.append(f"Verb {name}: braucht 6 Präsensformen")
        if "subjonctif" in verb and len(verb["subjonctif"]) != 6:
            errors.append(f"Verb {name}: braucht 6 Subjonctif-Formen")

    rules = {r["id"]: r for r in load("grammar")["rules"]}
    for rule_id, rule in rules.items():
        if rule["level"] not in VALID_LEVELS:
            errors.append(f"Regel {rule_id}: ungültiges Niveau {rule['level']}")
        for infinitive in rule.get("verbTables") or []:
            if infinitive not in verbs:
                errors.append(f"Regel {rule_id}: Verb {infinitive} fehlt")

    course = load("course")
    lesson_count = spec_count = 0
    all_new_vocab: list[str] = []
    lesson_ids: list[str] = []
    level_counts: dict[str, int] = {}

    for unit in course["units"]:
        if unit["level"] not in VALID_LEVELS:
            errors.append(f"Einheit {unit['id']}: ungültiges Niveau")
        for lesson in unit["lessons"]:
            lesson_count += 1
            lesson_ids.append(lesson["id"])
            level_counts[unit["level"]] = level_counts.get(unit["level"], 0) + 1
            all_new_vocab += lesson["newVocab"]

            for grammar_id in lesson.get("grammar") or []:
                if grammar_id not in rules:
                    errors.append(f"{lesson['id']}: Regel {grammar_id} fehlt")
            for vocab_id in lesson["newVocab"]:
                if vocab_id not in vocab:
                    errors.append(f"{lesson['id']}: Vokabel {vocab_id} fehlt")

            if len(lesson["exercises"]) < 5:
                errors.append(f"{lesson['id']}: nur {len(lesson['exercises'])} Übungs-Specs")

            for i, ex in enumerate(lesson["exercises"]):
                spec_count += 1
                where = f"{lesson['id']} ex{i}"
                for vocab_id in ex.get("vocab") or []:
                    if vocab_id not in vocab:
                        errors.append(f"{where}: Vokabel {vocab_id} fehlt")
                try:
                    check_lesson_spec(ex, where, check_spec, verbs, "fr", errors, rules, warnings)
                except KeyError as missing:
                    errors.append(f"{where}: Pflichtfeld {missing} fehlt")

    check_units("FR-Kurs", course, errors, warnings)
    check_lesson_rules("", "FR-Kurs", course, errors, warnings)
    bank = check_grammar_practice("", rules, check_spec, verbs, errors, set(lesson_ids))
    check_grammar_structure("", "FR-Kurs", rules, course, bank, errors, warnings)
    report_grammar_practice(
        "FR-Kurs", rules, grammar_practice_counts(rules, course, bank, "fr"), bank, warnings
    )

    # Niveau-Prüfungen (DELF/DALF-Stil)
    exams = load("exams")["exams"]
    exam_levels = [e["level"] for e in exams]
    exam_question_count = 0
    if len(exam_levels) != len(set(exam_levels)):
        errors.append("Mehrere Prüfungen für dasselbe Niveau")
    for exam in exams:
        if exam["level"] not in VALID_LEVELS:
            errors.append(f"{exam['id']}: ungültiges Niveau {exam['level']}")
        if exam.get("durationMinutes", 0) < 10:
            errors.append(f"{exam['id']}: durationMinutes fehlt/zu kurz")
        kinds = [s["kind"] for s in exam["sections"]]
        if kinds != EXAM_SECTION_KINDS:
            errors.append(f"{exam['id']}: Teile {kinds}, erwartet {EXAM_SECTION_KINDS}")
        for section in exam["sections"]:
            if not section.get("intro"):
                errors.append(f"{exam['id']} {section['kind']}: intro fehlt")
            question_count = 0
            for ti, task in enumerate(section["tasks"]):
                if section["kind"] == "listening" and not task.get("audioScript"):
                    errors.append(f"{exam['id']} listening t{ti}: audioScript fehlt")
                if section["kind"] == "reading" and not task.get("passage"):
                    errors.append(f"{exam['id']} reading t{ti}: passage fehlt")
                for qi, ex in enumerate(task["questions"]):
                    question_count += 1
                    exam_question_count += 1
                    where = f"{exam['id']} {section['kind']} t{ti} q{qi}"
                    if ex["type"] not in EXAM_QUESTION_TYPES:
                        errors.append(f"{where}: Typ {ex['type']} in Prüfungen nicht erlaubt")
                        continue
                    check_spec(ex, where, verbs, errors)
            if question_count < 4:
                errors.append(f"{exam['id']} {section['kind']}: nur {question_count} Fragen")

    # Vertiefungskapitel (optionale Komplex-Übungen pro Niveau)
    challenges = load("challenges")["challenges"]
    challenge_levels = [c["level"] for c in challenges]
    challenge_question_count = 0
    if len(challenge_levels) != len(set(challenge_levels)):
        errors.append("Mehrere Vertiefungskapitel für dasselbe Niveau")
    for chapter in challenges:
        if chapter["level"] not in VALID_LEVELS:
            errors.append(f"{chapter['id']}: ungültiges Niveau")
        count = 0
        for ti, task in enumerate(chapter["tasks"]):
            for qi, ex in enumerate(task["questions"]):
                count += 1
                challenge_question_count += 1
                where = f"{chapter['id']} t{ti} q{qi}"
                if ex["type"] not in EXAM_QUESTION_TYPES:
                    errors.append(f"{where}: Typ {ex['type']} hier nicht erlaubt")
                    continue
                check_spec(ex, where, verbs, errors)
        if count < 12:
            errors.append(f"{chapter['id']}: nur {count} Aufgaben — mindestens 12")

    # Wortschatz-Pakete
    packs = load("packs")["packs"]
    pack_ids = [p["id"] for p in packs]
    if len(pack_ids) != len(set(pack_ids)):
        errors.append("Doppelte Paket-IDs")
    pack_vocab: list[str] = []
    for pack in packs:
        if pack["level"] not in VALID_LEVELS:
            errors.append(f"{pack['id']}: ungültiges Niveau")
        if len(pack["vocab"]) < 15:
            errors.append(f"{pack['id']}: nur {len(pack['vocab'])} Wörter — mindestens 15")
        for vocab_id in pack["vocab"]:
            pack_vocab.append(vocab_id)
            if vocab_id not in vocab:
                errors.append(f"{pack['id']}: Vokabel {vocab_id} fehlt")
            if vocab_id in all_new_vocab:
                errors.append(f"{pack['id']}: {vocab_id} wird schon von einer Lektion eingeführt")
    dupes = {v for v in pack_vocab if pack_vocab.count(v) > 1}
    if dupes:
        errors.append(f"Vokabeln in mehreren Paketen: {sorted(dupes)}")

    # Hörtraining: Minimal-Paare
    pairs = load("listening")["minimalPairs"]
    if len(pairs) < 20:
        errors.append(f"Nur {len(pairs)} Minimal-Paare — mindestens 20 erwartet")
    seen_pairs = set()
    for i, pair in enumerate(pairs):
        where = f"minimalPairs[{i}]"
        if not all(pair.get(k) for k in ("a", "b", "deA", "deB", "contrast")):
            errors.append(f"{where}: Feld fehlt/leer")
            continue
        if pair["a"] == pair["b"]:
            errors.append(f"{where}: a und b identisch")
        key = tuple(sorted((pair["a"], pair["b"])))
        if key in seen_pairs:
            errors.append(f"{where}: Paar {key} doppelt")
        seen_pairs.add(key)

    dupes = {l for l in lesson_ids if lesson_ids.count(l) > 1}
    if dupes:
        errors.append(f"Doppelte Lektions-IDs: {sorted(dupes)}")
    dupes = {v for v in all_new_vocab if all_new_vocab.count(v) > 1}
    if dupes:
        errors.append(f"Vokabeln mehrfach eingeführt: {sorted(dupes)}")

    # Gegenrichtung (Frankophone lernen Deutsch) — eigenes Dateiset.
    german_vocab = validate_german_course(vocab, errors, warnings)

    # Freitext-Regel: neue Wörter erst vorstellen, dann frei schreiben.
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import freetext_check
    for suffix, target, label in (("", "fr", "FR"), ("_de", "de", "DE")):
        strict, other = freetext_check.strict_findings(target, FREETEXT_STRICT.get(suffix, set()))
        for f in strict:
            errors.append(f"{label} {f.lesson} {f.where()} {f.kind}: {', '.join(f.words)} — {f.reason} (Freitext-Regel)")
        if other:
            warnings.append(f"{label}: {other} Freitext-Befunde in noch nicht umgebauten Einheiten (tools/freetext_check.py)")

    unused = vocab - set(all_new_vocab) - set(pack_vocab) - german_vocab
    if unused:
        warnings.append(f"{len(unused)} Vokabeln weder in Lektion noch Paket: {sorted(unused)[:10]} …")

    print(
        f"{len(vocab)} Vokabeln · {len(verbs)} Verben · {len(rules)} Regeln · "
        f"{lesson_count} Lektionen {level_counts} · {spec_count} Übungs-Specs · "
        f"{len(exams)} Prüfungen mit {exam_question_count} Fragen · {len(pairs)} Minimal-Paare · "
        f"{len(packs)} Pakete mit {len(pack_vocab)} Wörtern · "
        f"{len(challenges)} Vertiefungen mit {challenge_question_count} Aufgaben"
    )
    for w in warnings:
        print(f"⚠️  {w}")
    if errors:
        print(f"\n❌ {len(errors)} Fehler:")
        for e in errors:
            print(f"   {e}")
        return 1
    print("✅ Alle Prüfungen bestanden")
    return 0


if __name__ == "__main__":
    sys.exit(main())
