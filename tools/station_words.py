#!/usr/bin/env python3
"""Grammatik-Stationen gegen Wortschatz und Erklärung prüfen.

    python3 tools/station_words.py --dump g_pronouns          # Kontext für Autoren
    python3 tools/station_words.py --report [--all]           # Befunde der überarbeiteten Regeln
    python3 tools/station_words.py --course de --report       # Deutsch-Kurs

Eine Station darf nur abfragen, was (1) ihre Erklärung nennt und (2) an Wörtern
schon vorkam. „Vorgekommen“ heißt: in einer Lektion bis einschließlich der
Riegel-Lektion (`afterLesson` der Aufgabe, sonst Öffnungs-Lektion der Station) —
als neue Vokabel oder in irgendeinem Text der Lernsprache (Lückentext, Satz,
Lese-/Hörtext, Antwortoptionen; nicht altAnswers, die die App nie zeigt). Frei
getippte Wörter (Lücke ohne Auswahl, translate) müssen zudem bis zum Riegel in einer
Lektion vorgekommen sein — der Erklärtext zählt dafür nur mit seinen Tabellenformen
(BAUPLAN d). Das ist eine Heuristik: Beugungsformen, die nie
wörtlich vorkamen (contents, ils, ont), meldet sie ebenfalls — der Bericht ist zum
Sichten da, kein harter Fehler.

--report prüft nur überarbeitete Regeln (mit `sections`), --all alle mit Bank.
"""

import argparse
import json
import os
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
# FRENCHAPP_CONTENT_DIR: eine Kopie prüfen (merge_content.py --check), wie im Validator.
CONTENT = Path(
    os.environ.get("FRENCHAPP_CONTENT_DIR")
    or Path(__file__).resolve().parent.parent / "FrenchApp" / "Resources" / "Content"
)
# Bausteine des Einheiten-Aufbaus: Hier sind `text`, `passageTitle` und `context` in der
# Muttersprache, `passage` beginnt je Zeile mit dem Sprechernamen.
UNIT_TYPES = {"scene", "tip", "speak", "roleplay"}
# „Paul : Bonjour !“ → Name und Text, wie DialogueLine.split in der App.
SPEAKER_LINE = re.compile(r"^\s*([^:\n]{1,40}?)\s*:\s+(\S.*)$")
GRAMMAR_TYPES = {"cloze", "conjugation", "mcSentence", "errorCorrection", "wordOrder", "translate"}
TOKEN = {
    "fr": re.compile(r"[a-zàâäçéèêëîïôöûùüÿœæ]+", re.I),
    "de": re.compile(r"[a-zäöüß]+", re.I),
}
# Eigennamen der Kursfiguren und Orte gelten als bekannt.
NAMES = {
    "paul", "léa", "julie", "thomas", "marie", "léo", "sophie", "emma", "marco", "ana",
    "martin", "lena", "tom", "meier", "anna", "max", "paris", "lyon", "berlin", "marseille",
    "nice", "bordeaux", "toulouse", "genève", "bruxelles", "rome", "tokyo", "madrid", "londres",
    "monet",
    # Figuren und Orte der DE-Geschichte
    "hugo", "mia", "yilmaz", "deniz", "elif", "ina", "kaiser", "bruno", "claire", "laurent",
    "carlos", "jenny", "weber", "klein", "karl", "jeanne", "hamburg",
}

# Pronomen der Tabellenkarte (Conjugator/GermanConjugator.displayPronoun).
TABLE_PRONOUNS = {
    "fr": {"je", "j", "tu", "il", "elle", "nous", "vous", "ils", "elles"},
    "de": {"ich", "du", "er", "sie", "es", "wir", "ihr"},
}


class Course:
    def __init__(self, target):
        self.target = target  # "fr" oder "de" — Lernsprache
        sfx = "" if target == "fr" else "_de"
        load = lambda name: json.loads((CONTENT / f"{name}.json").read_text())
        self.course = load(f"course{sfx}")
        self.rules = {r["id"]: r for r in load(f"grammar{sfx}")["rules"]}
        self.bank = load(f"grammar_practice{sfx}")["exercises"]
        self.vocab = {v["id"]: v for v in load("vocabulary")["vocabulary"]}
        if target == "de":
            for vocab_id, fields in load("vocabulary_de")["updates"].items():
                self.vocab[vocab_id] = {**self.vocab[vocab_id], **fields}
        self.verbs = {v["infinitive"]: v for v in load(f"verbs{sfx}")["verbs"]}
        self.lessons = [l for u in self.course["units"] for l in u["lessons"]]
        self.order = [l["id"] for l in self.lessons]
        self.pos = {lid: i for i, lid in enumerate(self.order)}
        self.unit_of = {l["id"]: u for u in self.course["units"] for l in u["lessons"]}
        self._seen = self._build_seen()

    # -- Texte der Lernsprache -------------------------------------------------

    def tokens(self, text):
        return [t.lower() for t in TOKEN[self.target].findall(text.replace("’", "'"))]

    def unit_texts(self, spec):
        """Texte der Lernsprache in scene, tip, speak und roleplay (ohne Sprechernamen
        und ohne altAnswers)."""
        t = self.target
        kind = spec["type"]
        out = []
        if kind in ("scene", "speak") and spec.get("passage"):
            out += [split_line(line)[1] for line in dialogue_lines(spec["passage"])]
        if kind == "scene":
            out += spec.get("marks") or []
        elif kind in ("tip", "speak"):
            out.append(spec.get(t) or "")
        elif kind == "roleplay":
            for turn in spec.get("turns") or []:
                typed = turn.get("typed") or {}
                options = turn.get("options") or []
                lines = [turn.get("line"), *options, typed]
                lines += [o.get("reaction") for o in options]
                lines += [typed.get("reaction"), typed.get("wrongReaction")]
                out += [line[t] for line in lines if line and line.get(t)]
        return out

    def target_texts(self, spec):
        """Alle Texte einer Übung in der Lernsprache (Lücke mit der Lösung gefüllt).
        Ohne altAnswers: Die App zeigt sie nie, und verlangt werden sie auch nicht."""
        if spec.get("type") in UNIT_TYPES:
            return self.unit_texts(spec)
        out = []
        t = self.target
        if isinstance(spec.get("text"), str):
            out.append(spec["text"].replace("___", spec.get("answer") or ""))
        for key in (t, "passage", "passageTitle", "audioScript"):
            if isinstance(spec.get(key), str):
                out.append(spec[key])
        if spec.get("type") in ("cloze", "errorCorrection", "mcSentence") and spec.get("answer"):
            out.append(spec["answer"])
        for key in ("choices", "distractors"):
            out += [x for x in spec.get(key) or [] if isinstance(x, str)]
        for question in spec.get("questions") or []:
            out += self.target_texts(question)
        return out

    def vocab_text(self, vocab_id):
        item = self.vocab.get(vocab_id)
        if not item:
            return ""
        example = item.get("exampleFR" if self.target == "fr" else "exampleDE", "")
        return f"{item.get(self.target, '')} {example}"

    def present_forms(self, infinitive):
        """Präsensformen, die die Tabellenkarte vor der ersten Konjugation zeigt
        (unregelmäßige aus verbs.json, regelmäßige FR-Verben gebildet)."""
        verb = self.verbs.get(infinitive) or {}
        if verb.get("present"):
            return list(verb["present"])
        if self.target == "fr" and verb.get("group") == 1:
            return [infinitive[:-2] + e for e in ("e", "es", "e", "ons", "ez", "ent")]
        if self.target == "fr" and verb.get("group") == 2:
            return [infinitive[:-2] + e for e in ("is", "is", "it", "issons", "issez", "issent")]
        return []

    def station_table_words(self, first_lesson):
        """Wörter aus den Verbtabellen der Stationen früherer Einheiten (`verbTables` der
        Regeln, deren erste verknüpfte Lektion vor der Einheit liegt, die bei `first_lesson`
        beginnt). Nur für umgebaute Lektionen (mit `kind`): Dort steht die Tabelle in der Station
        statt in einer Konjugationsübung."""
        out = set()
        for rule_id, rule in self.rules.items():
            covering = self.covering(rule_id)
            if not covering or not self.lessons[self.pos[covering[0]]].get("kind"):
                continue
            if self.pos[covering[0]] < self.pos[first_lesson]:
                for infinitive in rule.get("verbTables") or []:
                    forms = self.present_forms(infinitive)
                    for form in forms:
                        out.update(self.tokens(form))
                    if forms:
                        out.update(TABLE_PRONOUNS[self.target])
        return out

    def _build_seen(self):
        seen, result = set(NAMES), []
        unit = None
        for lesson in self.lessons:
            if self.unit_of[lesson["id"]] is not unit:
                unit = self.unit_of[lesson["id"]]
                seen.update(self.station_table_words(lesson["id"]))
            for vocab_id in lesson.get("newVocab", []):
                seen.update(self.tokens(self.vocab_text(vocab_id)))
            for spec in lesson["exercises"]:
                # Konjugation im Präsens: Davor zeigt die App die Tabelle mit allen Formen
                # samt Pronomen.
                if spec.get("type") == "conjugation" and spec.get("tense", "present") in ("present", "praesens"):
                    forms = self.present_forms(spec.get("verb") or "")
                    for form in forms:
                        seen.update(self.tokens(form))
                    if forms:
                        seen.update(TABLE_PRONOUNS[self.target])
                for text in self.target_texts(spec):
                    seen.update(self.tokens(text))
                # Eine Szene markiert ihre Wörter nur, deren Beispielsätze zeigt sie nicht.
                if spec.get("type") == "scene":
                    continue
                for vocab_id in spec.get("vocab") or []:
                    seen.update(self.tokens(self.vocab_text(vocab_id)))
            result.append(set(seen))
        return result

    # -- Stationen --------------------------------------------------------------

    def covering(self, rule_id):
        return [l["id"] for l in self.lessons if rule_id in (l.get("grammar") or [])]

    def opening(self, rule):
        if rule.get("opensAfter") in self.pos:
            return rule["opensAfter"]
        cov = self.covering(rule["id"])
        return cov[0] if cov else None

    def gate_position(self, rule, spec):
        gate = spec.get("afterLesson")
        if gate in self.pos:
            return self.pos[gate]
        opening = self.opening(rule)
        return self.pos[opening] if opening else len(self.order) - 1

    def unknown_words(self, rule, spec):
        """Wörter, die bis zum Riegel nicht vorkamen. Was die Regel selbst erklärt
        (Tabelle, Beispiele — z. B. ils/elles bei den Pronomen), gilt als bekannt,
        ebenso Beugungsformen bekannter Wörter (contents ← content, aimez ← aimer)."""
        seen = self._seen[self.gate_position(rule, spec)] | set(self.tokens(self.rule_text(rule)))
        words = set()
        for text in self.target_texts(spec):
            words.update(w for w in self.tokens(text)
                         if len(w) > 1 and not any(c in seen for c in self.lemma_candidates(w)))
        return sorted(words)

    def lemma_candidates(self, word):
        """Das Wort selbst plus mögliche Grundformen (grobe Endungs-Heuristik)."""
        out = {word}
        if self.target == "fr":
            for ending in ("s", "x", "es", "e", "ée", "ées", "és"):
                if word.endswith(ending) and len(word) > len(ending) + 2:
                    stem = word[: -len(ending)]
                    out |= {stem, stem + "e", stem + "é"}
            for ending in ("e", "es", "ons", "ez", "ent", "é", "ée", "és", "ées", "ais", "ait", "aient"):
                if word.endswith(ending) and len(word) > len(ending) + 2:
                    stem = word[: -len(ending)]
                    stems = {stem}
                    # Stammwechsel: achète ← acheter, préfère ← préférer, appelle ← appeler.
                    if "è" in stem:
                        i = stem.rindex("è")
                        stems |= {stem[:i] + "e" + stem[i + 1:], stem[:i] + "é" + stem[i + 1:]}
                    if stem[-2:] in ("ll", "tt"):
                        stems.add(stem[:-1])
                    # mangeons ← manger, commençons ← commencer.
                    if stem.endswith("ge") and ending[0] in "oa":
                        stems.add(stem[:-1])
                    if stem.endswith("ç"):
                        stems.add(stem[:-1] + "c")
                    for s in stems:
                        out |= {s + "er", s + "ir", s + "re"}
            # Futur/Conditionnel regelmäßiger Verben: travaillerai ← travailler, prendrait ← prendre.
            for ending in ("ai", "as", "a", "ons", "ez", "ont", "ais", "ait", "ions", "iez", "aient"):
                stem = word[: -len(ending)]
                if word.endswith(ending) and len(stem) > 3 and stem.endswith("r"):
                    out |= {stem, stem + "e"}
            # Partizip der Verben auf -indre: atteint ← atteindre, craint ← craindre.
            for ending in ("int", "ints", "inte", "intes"):
                if word.endswith(ending) and len(word) > len(ending) + 2:
                    out.add(word[: -len(ending)] + "indre")
            # Partizip der Verben auf -ir: réussi ← réussir, fini ← finir.
            if word.endswith("i") and len(word) > 3:
                out.add(word + "r")
            # Männliche Form einer bekannten weiblichen: prochain ← (la semaine) prochaine.
            if len(word) > 3:
                out.add(word + "e")
            # Verben auf -ir mit -iss-: finis, finit, finissons, finissez, finissent.
            for ending in ("is", "it", "issons", "issez", "issent", "isse", "isses", "issais", "issait", "issaient"):
                if word.endswith(ending) and len(word) > len(ending) + 2:
                    out.add(word[: -len(ending)] + "ir")
        else:
            for ending in ("e", "en", "n", "er", "es", "s", "st", "t", "et", "est"):
                if word.endswith(ending) and len(word) > len(ending) + 2:
                    stem = word[: -len(ending)]
                    out |= {stem, stem + "en", stem + "n", stem + "e"}
        return out

    def rule_text(self, rule):
        parts = [rule["explanation"], rule.get("typicalMistake") or ""]
        parts += [e["fr"] + " " + e["de"] for e in rule["examples"]]
        for section in rule.get("sections") or []:
            parts += [section["title"], section.get("text") or ""]
            table = section.get("table") or {}
            parts += [" ".join(r) for r in (table.get("rows") or [])] + [" ".join(table.get("headers") or [])]
            parts += [e["fr"] + " " + e["de"] for e in section.get("examples") or []]
        return normalize(" ".join(parts))

    def table_words(self, rule):
        """Fett gesetzte Formen aus den Tabellen der Erklärung (j'**ai**, **le** chat,
        petit**es**) — die Grammatik, die die Station lehrt, nicht die Beispielwörter."""
        out = set()
        for section in rule.get("sections") or []:
            for row in (section.get("table") or {}).get("rows") or []:
                for word in " ".join(row).split():
                    if "**" in word:
                        out.update(self.tokens(word.replace("**", "")))
        return out

    def early_freetext(self, rule, spec):
        """BAUPLAN d: Frei getippte Wörter (Lücke ohne Auswahl, translate) müssen bis
        einschließlich Riegel-Lektion vorgekommen sein. Der Erklärtext zählt hier nicht,
        nur die Formen aus seinen Tabellen (avez, ont …)."""
        t = spec.get("type")
        if t == "cloze" and not spec.get("choices"):
            required = self.tokens(spec.get("answer") or "")
        elif t == "translate":
            required = self.tokens(spec.get(self.target) or "")
        else:
            return []
        seen = self._seen[self.gate_position(rule, spec)]
        table = self.table_words(rule)
        return sorted({w for w in required if len(w) > 1 and w not in table
                       and not any(c in seen for c in self.lemma_candidates(w))})

    def unexplained_answer(self, rule, spec):
        """Lückentext-/MC-Lösung, die in der Erklärung nirgends vorkommt."""
        if spec["type"] not in ("cloze",) or not spec.get("answer"):
            return None
        answer = normalize(spec["answer"]).strip(" '")
        return None if answer in self.rule_text(rule) else spec["answer"]

    def known_vocab_at(self, position):
        """Bis einschließlich Lektion `position` eingeführte Vokabeln (Lernsprache → Deutsch bzw. Französisch)."""
        out = []
        for lesson in self.lessons[: position + 1]:
            for vocab_id in lesson.get("newVocab", []):
                item = self.vocab.get(vocab_id)
                if item:
                    out.append((lesson["id"], item))
        return out


def split_line(line):
    """(Sprecher, Text) einer Dialogzeile; ohne Namen ist der Sprecher leer."""
    match = SPEAKER_LINE.match(line)
    return (match.group(1), match.group(2).strip()) if match else ("", line.strip())


def dialogue_lines(text):
    """Nicht-leere Zeilen, wie die App sie zählt."""
    return [line for line in (text or "").split("\n") if line.strip()]


def normalize(text):
    return re.sub(r"[*_«»„“\"]", "", text.lower().replace("’", "'"))


def summary(spec, target):
    text = spec.get("text") or spec.get("question") or spec.get("de" if target == "fr" else "fr") or spec.get("verb") or ""
    answer = spec.get("answer") or spec.get(target) or ""
    return f"{spec['type']:<15} {text}  →  {answer}"


def dump(course, rule_id):
    rule = course.rules.get(rule_id)
    if not rule:
        raise SystemExit(f"Regel {rule_id} fehlt")
    opening = course.opening(rule)
    print(f"# {rule_id} — {rule['title']} ({rule['level']})")
    print(f"Verknüpfte Lektionen: {', '.join(course.covering(rule_id))}")
    print(f"Station öffnet nach: {opening}" + (" (opensAfter)" if rule.get("opensAfter") else " (erste Lektion)"))
    print("\n## Erklärung heute\n")
    print(rule["explanation"])
    for section in rule.get("sections") or []:
        print(f"\n### {section['title']}\n{section.get('text') or ''}")
        if section.get("table"):
            print(json.dumps(section["table"], ensure_ascii=False))
    print("\nBeispiele:", " | ".join(f"{e['fr']} = {e['de']}" for e in rule["examples"]))
    print("Typischer Fehler:", rule.get("typicalMistake"))
    print("Verbtabellen:", rule.get("verbTables"))

    print("\n## Übungsbank heute (Index · Riegel · unbekannte Wörter · unerklärte Lösung)\n")
    for i, spec in enumerate(course.bank.get(rule_id, [])):
        unknown = course.unknown_words(rule, spec)
        unexplained = course.unexplained_answer(rule, spec)
        early = course.early_freetext(rule, spec)
        flags = []
        if unknown:
            flags.append("unbekannt: " + ", ".join(unknown))
        if unexplained:
            flags.append(f"nicht im Text: {unexplained}")
        if early:
            flags.append("frei getippt vor seiner Lektion: " + ", ".join(early))
        print(f"{i:2d} · {spec.get('afterLesson') or '—':<16} {summary(spec, course.target)}"
              + (f"   ⚠️ {'; '.join(flags)}" if flags else ""))

    print("\n## Lektionen bis Niveau-Ende (Titel · neue Grammatik · neue Wörter)\n")
    level = course.unit_of[opening]["level"] if opening else rule["level"]
    for lesson in course.lessons:
        if course.unit_of[lesson["id"]]["level"] != level:
            continue
        words = [course.vocab[v][course.target] for v in lesson.get("newVocab", []) if v in course.vocab]
        mark = "▶" if lesson["id"] == opening else " "
        print(f"{mark} {lesson['id']:<16} {lesson['title'][:34]:<34} {', '.join(lesson.get('grammar') or [])}")
        print(f"      {', '.join(words)}")

    if opening:
        print(f"\n## Alle Wörter, die beim Öffnen ({opening}) bekannt sind\n")
        seen = sorted(course._seen[course.pos[opening]])
        print(", ".join(seen))


def report(course, include_all):
    findings = 0
    for rule_id, rule in course.rules.items():
        if not (rule.get("sections") or (include_all and course.bank.get(rule_id))):
            continue
        lines = []
        for i, spec in enumerate(course.bank.get(rule_id, [])):
            if spec.get("type") not in GRAMMAR_TYPES:
                continue
            unknown = course.unknown_words(rule, spec)
            unexplained = course.unexplained_answer(rule, spec)
            early = course.early_freetext(rule, spec)
            if unknown or unexplained or early:
                detail = []
                if unknown:
                    detail.append("unbekannt: " + ", ".join(unknown))
                if unexplained:
                    detail.append(f"nicht im Text: {unexplained}")
                if early:
                    detail.append("frei getippt vor seiner Lektion: " + ", ".join(early))
                lines.append(f"   {i:2d} · {summary(spec, course.target)[:70]}  ⚠️ {'; '.join(detail)}")
        if lines:
            findings += len(lines)
            print(f"{rule_id} — {rule['title']}")
            print("\n".join(lines))
    print(f"\n{findings} Befunde (Heuristik — Beugungsformen sind oft Fehlalarme).")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--course", choices=["fr", "de"], default="fr", help="Lernsprache des Kurses")
    parser.add_argument("--dump", metavar="REGEL", help="Kontext einer Regel ausgeben")
    parser.add_argument("--report", action="store_true", help="Befunde der überarbeiteten Regeln")
    parser.add_argument("--all", action="store_true", help="mit --report: alle Regeln mit Bank")
    args = parser.parse_args()
    course = Course(args.course)
    if args.dump:
        dump(course, args.dump)
    elif args.report:
        report(course, args.all)
    else:
        parser.print_help()


if __name__ == "__main__":
    main()
