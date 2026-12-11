#!/usr/bin/env python3
"""Freitext-Regel in Lektionen prüfen: erst vorstellen, dann frei schreiben.

    python3 tools/freetext_check.py                          # Übersicht je Einheit, beide Kurse
    python3 tools/freetext_check.py --course fr --unit a1_u1 # Einzelbefunde einer Einheit
    python3 tools/freetext_check.py --course de --level A1   # Einzelbefunde eines Niveaus
    python3 tools/freetext_check.py --unit a1_u1 --info      # zusätzlich: Wort vor seiner Karte

Regel (grammatik-ausbau/KONZEPT.md §2, Fassung vom 2026-12-11): Eine Freitext-Aufgabe
(Lücke ohne Auswahl, translate, dictation, conjugation — auch als Frage in reading/
listening) darf ein Wort nur verlangen, wenn

  1. es aus einer früheren Lektion bekannt ist, oder
  2. es ein Wort dieser Lektion ist (oder eine Form davon: sont ← être), dessen
     Kartengruppe (vocabIntro/vocabProd/matching) früher in der Lektion kam — dort
     zeigt die App zuerst die Vorstellkarte, dann die Abfrage, oder
  3. es kein Lektionswort ist (Grammatik: Pronomen, Beugungsform) und früher in der
     Lektion schon zu sehen war.

Ein Hinweis mit Grundform macht ein Wort nicht zulässig. Hörtexte (audioScript)
zählen nicht als gezeigt. Außerdem: Jedes neue Lektionswort braucht eine Kartengruppe.

Heuristik wie in station_words.py (Endungen) plus Formtabellen aus verbs(_de).json für
unregelmäßige Verben. Fehlalarme werden hier zentral behandelt (NAMES, Ziffern,
Elision über die Tokenisierung), nicht pro Aufgabe.
"""

import argparse
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from station_words import CONTENT, NAMES, Course  # noqa: E402

CARD_TYPES = {"vocabIntro", "vocabProd", "matching"}
CONTEXT_TYPES = {"reading", "listening"}
# Was die Konjugationsaufgabe vor der Lücke zeigt (Conjugator/GermanConjugator.tablePronouns).
PRONOUNS = {
    "fr": [["je"], ["tu"], ["il", "elle"], ["nous"], ["vous"], ["ils", "elles"]],
    "de": [["ich"], ["du"], ["er", "sie", "es"], ["wir"], ["ihr"], ["sie"]],
}
FUTUR_ENDINGS = ["ai", "as", "a", "ons", "ez", "ont", "ais", "ait", "ions", "iez", "aient"]


class Finding:
    def __init__(self, lesson, index, sub, kind, words, reason, text):
        self.lesson, self.index, self.sub = lesson, index, sub
        self.kind, self.words, self.reason, self.text = kind, words, reason, text

    def where(self):
        return f"#{self.index}" + (f".{self.sub}" if self.sub is not None else "")


class Checker:
    def __init__(self, target):
        self.c = Course(target)
        self.target = target
        self.irregular = self._irregular_forms()
        self.unit_of = {l["id"]: u for u in self.c.course["units"] for l in u["lessons"]}

    # -- Formen ----------------------------------------------------------------

    def _irregular_forms(self):
        """Form → Infinitiv, aus den Tabellen unregelmäßiger Verben."""
        sfx = "" if self.target == "fr" else "_de"
        verbs = json.loads((CONTENT / f"verbs{sfx}.json").read_text())["verbs"]
        out = defaultdict(set)

        def add(form, infinitive):
            for token in self.c.tokens(form or ""):
                out[token].add(infinitive.lower())

        for verb in verbs:
            inf = verb["infinitive"]
            for key in ("present", "subjonctif", "praeteritum", "konjunktivII", "imperative"):
                for form in verb.get(key) or []:
                    add(form, inf)
            # Participe présent aus der nous-Form: lisant ← lisons ← lire.
            present = verb.get("present") or []
            if self.target == "fr" and len(present) > 3:
                nous = (self.c.tokens(present[3]) or [""])[-1]
                if nous.endswith("ons"):
                    add(nous[:-3] + "ant", inf)
            add(verb.get("participle"), inf)
            if verb.get("futurStem"):
                for ending in FUTUR_ENDINGS:
                    add(verb["futurStem"] + ending, inf)
            if verb.get("presentStem23"):
                for ending in ("st", "t"):
                    add(verb["presentStem23"] + ending, inf)
            if verb.get("praeteritumStem"):
                for ending in ("", "st", "en", "t"):
                    add(verb["praeteritumStem"] + ending, inf)
        return out

    # Unregelmäßige Formen von Verben ohne Tabelle in verbs.json, die als feste
    # Wendung bekannt sind: il a plu ← il pleut.
    EXTRA_FORMS = {"fr": {"plu": {"pleut"}}, "de": {}}

    def candidates(self, word):
        out = (self.c.lemma_candidates(word) | self.irregular.get(word, set())
               | self.EXTRA_FORMS[self.target].get(word, set()))
        # Vorsilbe + unregelmäßiges Verb: souviens ← viens (venir) → souvenir,
        # comprends ← prends (prendre) → comprendre.
        if self.target == "fr":
            for cut in range(1, 5):
                rest = word[cut:]
                if len(rest) >= 4:
                    out |= {word[:cut] + inf for inf in self.irregular.get(rest, ())}
        return out

    def known_in(self, word, pool):
        return word in NAMES or any(x in pool for x in self.candidates(word))

    # -- Texte -----------------------------------------------------------------

    def vocab_tokens(self, vocab_id, with_example=False):
        item = self.c.vocab.get(vocab_id)
        if not item:
            return []
        text = item.get(self.target, "")
        if with_example:
            text += " " + (item.get("exampleFR" if self.target == "fr" else "exampleDE") or "")
        return self.c.tokens(text)

    def card_ids(self, spec, lesson):
        if spec["type"] == "matching" and not spec.get("vocab"):
            return lesson["newVocab"][:6]
        return spec.get("vocab") or []

    def required(self, spec):
        """Tokens, die frei getippt werden müssen (None = keine Freitext-Aufgabe)."""
        t = spec["type"]
        if t == "cloze" and not spec.get("choices"):
            return self.c.tokens(spec.get("answer") or "")
        if t in ("translate", "dictation"):
            return self.c.tokens(spec.get(self.target) or "")
        if t == "conjugation":
            return [w for w in self.c.tokens(spec.get("verb") or "") if w not in ("se", "s", "sich")]
        return None

    def shown(self, spec, lesson):
        """Tokens, die eine Aufgabe schriftlich zeigt, bevor oder während man antwortet."""
        t = spec["type"]
        if t in CARD_TYPES:
            out = []
            for vocab_id in self.card_ids(spec, lesson):
                out += self.vocab_tokens(vocab_id, with_example=True)
            return out
        if t == "reading":
            return self.c.tokens(spec.get("passage") or "")
        if t == "conjugation":
            person = spec.get("person")
            pronouns = PRONOUNS[self.target][person] if person in range(6) else []
            return pronouns + self.c.tokens(spec.get("verb") or "")
        if t == "cloze" and not spec.get("choices"):
            return self.c.tokens((spec.get("text") or "").replace("___", " "))
        if t in ("translate", "dictation", "listening"):
            return []
        out = []
        for text in self.c.target_texts(spec):
            out += self.c.tokens(text)
        return out

    # -- Prüfung ---------------------------------------------------------------

    def lesson_findings(self, position, info=False):
        lesson = self.c.lessons[position]
        prior = self.c._seen[position - 1] if position else set()
        new_ids = lesson.get("newVocab", [])
        lesson_words = set()
        for vocab_id in new_ids:
            lesson_words.update(self.vocab_tokens(vocab_id))
        lesson_words = {w for w in lesson_words if len(w) > 1 and not self.known_in(w, prior)}

        carded_ids, carded, shown_local, findings = set(), set(), set(), []
        lid = lesson["id"]

        def is_lesson_word(word):
            return any(x in lesson_words for x in self.candidates(word))

        def check(q, index, sub, container_type):
            req = self.required(q)
            if req is None:
                return
            bad_card, bad_never = [], []
            for w in req:
                if len(w) <= 1 or self.known_in(w, prior):
                    continue
                if is_lesson_word(w):
                    if not self.known_in(w, carded):
                        bad_card.append(w)
                elif not self.known_in(w, shown_local):
                    bad_never.append(w)
            kind = q["type"] if container_type is None else f"{container_type}/{q['type']}"
            text = q.get(self.target) or q.get("text") or q.get("verb") or ""
            if bad_card:
                findings.append(Finding(lid, index, sub, kind, sorted(set(bad_card)), "vor seiner Karte", text))
            if bad_never:
                findings.append(Finding(lid, index, sub, kind, sorted(set(bad_never)), "vorher nicht gezeigt", text))

        for index, spec in enumerate(lesson["exercises"]):
            if spec["type"] in CARD_TYPES:
                ids = self.card_ids(spec, lesson)
                carded_ids.update(ids)
                for vocab_id in ids:
                    carded.update(self.vocab_tokens(vocab_id))
            elif info:
                early = [w for w in self.shown(spec, lesson)
                         if len(w) > 1 and is_lesson_word(w) and not self.known_in(w, carded)]
                if early:
                    findings.append(Finding(lid, index, None, spec["type"], sorted(set(early)), "info: vor seiner Karte gezeigt", ""))
            if spec["type"] in CONTEXT_TYPES:
                shown_local.update(self.shown(spec, lesson))
                for sub, q in enumerate(spec.get("questions") or []):
                    check(q, index, sub, spec["type"])
                    shown_local.update(self.shown(q, lesson))
            else:
                check(spec, index, None, None)
                shown_local.update(self.shown(spec, lesson))

        missing = [v for v in new_ids if v not in carded_ids and v in self.c.vocab]
        if missing:
            findings.append(Finding(lid, "-", None, "newVocab", missing, "ohne Kartengruppe", ""))
        return findings

    def selected(self, units=None, levels=None):
        for position, lesson in enumerate(self.c.lessons):
            unit = self.unit_of[lesson["id"]]
            if units and unit["id"] not in units:
                continue
            if levels and unit["level"] not in levels:
                continue
            yield position, lesson, unit

    def findings(self, units=None, levels=None, info=False):
        out = []
        for position, _, _ in self.selected(units, levels):
            out += self.lesson_findings(position, info)
        return out


def strict_findings(target, scopes):
    """Für validate_content.py: Verstöße in den angegebenen Einheiten/Niveaus und die
    Gesamtzahl außerhalb (für die Sammelwarnung)."""
    checker = Checker(target)
    strict, other = [], 0
    for position, _, unit in checker.selected():
        found = [f for f in checker.lesson_findings(position) if not f.reason.startswith("info")]
        if unit["id"] in scopes or unit["level"] in scopes:
            strict += found
        else:
            other += len(found)
    return strict, other


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--course", choices=["fr", "de"], help="nur dieser Kurs (Lernsprache)")
    parser.add_argument("--unit", action="append", help="Einheit(en), z. B. a1_u1 — zeigt Einzelbefunde")
    parser.add_argument("--level", action="append", help="Niveau(s), z. B. A1 — zeigt Einzelbefunde")
    parser.add_argument("--info", action="store_true", help="auch Lektionswörter, die vor ihrer Karte zu sehen sind")
    args = parser.parse_args()

    detail = bool(args.unit or args.level)
    total = 0
    for target in [args.course] if args.course else ["fr", "de"]:
        checker = Checker(target)
        found = checker.findings(args.unit, args.level, args.info)
        rule = [f for f in found if not f.reason.startswith("info")]
        total += len(rule)
        print(f"== {target.upper()}: {len(rule)} Befunde")
        if detail:
            by_lesson = defaultdict(list)
            for f in found:
                by_lesson[f.lesson].append(f)
            for lesson_id, items in by_lesson.items():
                print(f"  {lesson_id}")
                for f in items:
                    print(f"    {f.where():<6} {f.kind:<22} {', '.join(f.words):<24} {f.reason}  {f.text}")
        else:
            per_unit = Counter(checker.unit_of[f.lesson]["id"] for f in rule)
            for unit in checker.c.course["units"]:
                if per_unit.get(unit["id"]):
                    print(f"  {unit['level']} {unit['id']:<20} {per_unit[unit['id']]}")
    return 1 if total and detail else 0


if __name__ == "__main__":
    sys.exit(main())
