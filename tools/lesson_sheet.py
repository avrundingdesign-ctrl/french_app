#!/usr/bin/env python3
"""Blatt einer Lektion oder Station: so, wie der Lernende sie erlebt.

    python3 tools/lesson_sheet.py --course fr --lesson 3          # Nr. im Kurs (ab 1) oder ID
    python3 tools/lesson_sheet.py --lesson 1-10                   # mehrere Lektionen
    python3 tools/lesson_sheet.py --unit a1_u1                    # ganze Einheit mit Summen
    python3 tools/lesson_sheet.py --station g_avoir               # Station: Öffnung, Bank, Erklärung

Je Schritt eine Zeile (Markdown-Tabelle): Nummer, Ref (Spec-Index.Frage), Art, Inhalt,
Lösung, Befunde. Vorstell- und Tabellenkarten stehen an ihrem Platz wie in
ExerciseFactory.exercises(for:):

- Vorstellkarten vor der ersten Kartengruppe (vocabIntro, vocabProd, matching) mit dem
  neuen Wort,
- die Tabellenkarte vor der ersten Konjugation eines Verbs in einer Zeit, kursweit
  (DE: eine unbekannte Zeit wie „present“ zählt als „praesens“).

✎ = ein Wort tippen (Lücke ohne Auswahl, Konjugieren), ✎✎ = einen Satz tippen
(Übersetzen, Diktat). Befunde: Freitext-Regel (tools/freetext_check.py) und
Randbedingung B4 (Satz-Tippaufgaben nur im Schlussteil, höchstens 4; in „apply“ und
Treffpunkt höchstens 8, überall). Szene, Hinweis, Karte und Tabelle sind unbewertet.
Französische Verbformen wie in der App (FrenchApp/Services/Conjugator.swift).
Regeln: grammatik-ausbau/RANDBEDINGUNGEN.md.
"""

import argparse
import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from freetext_check import CARD_TYPES, Checker  # noqa: E402
from station_words import CONTENT, GRAMMAR_TYPES, dialogue_lines, normalize  # noqa: E402
from merge_content import slots  # noqa: E402
import validate_content as vc  # noqa: E402

PRONOUNS = {
    "fr": ["je", "tu", "il/elle", "nous", "vous", "ils/elles"],
    "de": ["ich", "du", "er/sie/es", "wir", "ihr", "sie/Sie"],
}
KINDS = {
    "vocabIntro": "Quiz",
    "vocabProd": "Quiz (Produktion)",
    "matching": "Zuordnen",
    "wordOrder": "Satzbau",
    "mcSentence": "Satz-MC",
    "errorCorrection": "Fehler finden",
    "conjugation": "Konjugieren ✎",
    "translate": "Übersetzen ✎✎",
    "dictation": "Diktat ✎✎",
}


UNSCORED = {"Karte", "Tabelle", "Szene", "Hinweis"}


class FrenchForms:
    """Nachbau von Conjugator.swift — bei Änderungen dort hier nachziehen."""

    E_GRAVE = {"acheter", "lever", "promener", "emmener", "amener", "peser"}
    ACCENT_GRAVE = {"préférer", "espérer", "répéter", "compléter", "posséder", "protéger"}
    DOUBLING = {"appeler", "jeter", "rappeler", "rejeter"}
    Y_TO_I = {"payer", "essayer", "employer", "envoyer", "nettoyer"}
    ER_LIKE_IR = {"offrir", "ouvrir", "découvrir", "souffrir"}
    COMPOUND = {"passeCompose": "present", "plusQueParfait": "imparfait",
                "futurAnterieur": "futurSimple", "conditionnelPasse": "conditionnel"}
    IMPARFAIT_ENDINGS = ["ais", "ais", "ait", "ions", "iez", "aient"]

    def __init__(self, verbs):
        self.verbs = verbs  # Infinitiv → Eintrag aus verbs.json

    @staticmethod
    def is_reflexive(infinitive):
        return infinitive.startswith(("se ", "s'"))

    @staticmethod
    def base(infinitive):
        if infinitive.startswith("se "):
            return infinitive[3:]
        return infinitive[2:] if infinitive.startswith("s'") else infinitive

    @staticmethod
    def vowel_sound(form):
        return bool(form) and form[0].lower() in "aeiouâàéèêëîïôöûüh"

    def reflexive_pronoun(self, person, before):
        pronoun = ["me", "te", "se", "nous", "vous", "se"][person]
        if pronoun in ("me", "te", "se") and self.vowel_sound(before):
            return pronoun[0] + "'"
        return pronoun + " "

    @staticmethod
    def grave_stem(stem):
        for i in range(len(stem) - 1, -1, -1):
            if stem[i] in "eé":
                return stem[:i] + "è" + stem[i + 1:]
        return stem

    def base_present(self, verb):
        if verb.get("present"):
            return verb["present"]
        base = self.base(verb["infinitive"])
        stem = base[:-2]
        endings = ["e", "es", "e", "ons", "ez", "ent"]
        if base in self.ER_LIKE_IR:
            return [stem + e for e in endings]
        if verb.get("group") == 2:
            return [stem + e for e in ("is", "is", "it", "issons", "issez", "issent")]
        if verb.get("group") != 1:
            return []
        stems = [stem] * 6
        changed = None
        if base in self.E_GRAVE | self.ACCENT_GRAVE:
            changed = self.grave_stem(stem)
        elif base in self.DOUBLING:
            changed = stem + stem[-1]
        elif base in self.Y_TO_I:
            changed = stem[:-1] + "i"
        if changed:
            for i in (0, 1, 2, 5):
                stems[i] = changed
        if base.endswith("ger"):
            stems[3] = stem + "e"
        elif base.endswith("cer"):
            stems[3] = stem[:-1] + "ç"
        return [s + e for s, e in zip(stems, endings)]

    def imparfait(self, verb):
        if self.base(verb["infinitive"]) == "être":
            stem = "ét"
        else:
            present = self.base_present(verb)
            if len(present) != 6 or not present[3].endswith("ons"):
                return None
            stem = present[3][:-3]
        out = []
        for ending in self.IMPARFAIT_ENDINGS:
            s = stem
            if ending.startswith("i"):
                if s.endswith("ge"):
                    s = s[:-1]
                if s.endswith("ç"):
                    s = s[:-1] + "c"
            out.append(s + ending)
        return out

    def subjonctif(self, verb):
        if verb.get("subjonctif"):
            return verb["subjonctif"]
        present, imparfait = self.base_present(verb), self.imparfait(verb)
        if len(present) != 6 or not present[5].endswith("ent") or not imparfait:
            return None
        stem = present[5][:-3]
        return [stem + "e", stem + "es", stem + "e", imparfait[3], imparfait[4], stem + "ent"]

    def futur_stem(self, verb):
        if verb.get("futurStem"):
            return verb["futurStem"]
        base = self.base(verb["infinitive"])
        if base in self.E_GRAVE:
            return self.grave_stem(base[:-2]) + "er"
        if base in self.DOUBLING:
            return base[:-2] + base[:-2][-1] + "er"
        if base in self.Y_TO_I:
            return base[:-3] + "ier"
        return base[:-1] if base.endswith("re") else base

    def participle(self, verb):
        if verb.get("participle"):
            return verb["participle"]
        stem = self.base(verb["infinitive"])[:-2]
        return stem + {1: "é", 2: "i"}.get(verb.get("group"), "")

    def uses_etre(self, verb):
        return verb.get("auxiliary") == "être" or self.is_reflexive(verb["infinitive"])

    def form(self, infinitive, tense, person):
        """Form ohne Subjektpronomen, mit Reflexivpronomen („me lève“); None = unbekannt."""
        verb = self.verbs.get(infinitive)
        if not verb or person not in range(6):
            return None
        reflexive = self.is_reflexive(infinitive)

        def with_reflexive(form):
            return self.reflexive_pronoun(person, form) + form if reflexive else form

        if tense in self.COMPOUND:
            aux_verb = "être" if self.uses_etre(verb) else "avoir"
            aux = self.form(aux_verb, self.COMPOUND[tense], person)
            if aux is None:
                return None
            agreed = self.participle(verb) + ("s" if self.uses_etre(verb) and person in (3, 5) else "")
            return with_reflexive(aux) + " " + agreed
        if tense == "futurProche":
            aller = (self.verbs.get("aller") or {}).get("present")
            if not aller:
                return None
            return aller[person] + " " + with_reflexive(self.base(infinitive))
        if tense == "present":
            forms = self.base_present(verb)
        elif tense == "imparfait":
            forms = self.imparfait(verb)
        elif tense == "subjonctifPresent":
            forms = self.subjonctif(verb)
        elif tense == "futurSimple":
            forms = [self.futur_stem(verb) + e for e in ("ai", "as", "a", "ons", "ez", "ont")]
        elif tense == "conditionnel":
            forms = [self.futur_stem(verb) + e for e in self.IMPARFAIT_ENDINGS]
        else:
            return None
        return with_reflexive(forms[person]) if forms and len(forms) == 6 else None

    def pronoun(self, person, form, tense, table=False):
        """Subjektpronomen wie in der Tabellenkarte bzw. der Aufgabe (dort il statt il/elle)."""
        base = ["je", "tu", "il/elle" if table else "il", "nous", "vous", "ils/elles" if table else "ils"][person]
        if person == 0 and self.vowel_sound(form):
            base = "j'"
        if tense != "subjonctifPresent":
            return base
        return ("qu'" if base.startswith("il") else "que ") + base

    def table(self, infinitive, tense):
        """„je me lève, tu te lèves, …“ wie Conjugator.table, None = unbekannt."""
        verb, out = self.verbs.get(infinitive), []
        for person in range(6):
            form = self.form(infinitive, tense, person)
            if form is None:
                return None
            if tense in self.COMPOUND and self.uses_etre(verb):
                if person in (3, 5):
                    form = form[:-1] + "(e)s"
                else:
                    form += "(e)(s)" if person == 4 else "(e)"
            pronoun = self.pronoun(person, form, tense, table=True)
            out.append(pronoun + ("" if pronoun.endswith("'") else " ") + form)
        return ", ".join(out)


class Step:
    def __init__(self, ref, kind, content, solution, typed=0):
        self.ref, self.kind, self.content, self.solution, self.typed = ref, kind, content, solution, typed
        self.notes = []

    @property
    def scored(self):
        return self.kind not in UNSCORED


def cell(text):
    return str(text or "").replace("|", "\\|").replace("\n", " / ").strip()


def ref_text(ref):
    index, sub = ref
    return f"#{index}" + (f".{sub}" if sub is not None else "")


class Sheet:
    def __init__(self, target):
        self.checker = Checker(target)
        self.c = self.checker.c
        self.target = target
        self.native = "de" if target == "fr" else "fr"
        sfx = "" if target == "fr" else "_de"
        verbs = json.loads((CONTENT / f"verbs{sfx}.json").read_text())["verbs"]
        self.verbs = {v["infinitive"]: v for v in verbs}
        self.french = FrenchForms(self.verbs) if target == "fr" else None

    # -- Lektion -----------------------------------------------------------------

    def lesson_position(self, key):
        if key.isdigit():
            n = int(key)
            if not 1 <= n <= len(self.c.lessons):
                raise SystemExit(f"Lektion {n} gibt es nicht (1–{len(self.c.lessons)})")
            return n - 1
        if key not in self.c.pos:
            raise SystemExit(f"Lektion {key} gibt es nicht")
        return self.c.pos[key]

    def tense(self, spec):
        if self.target == "fr":
            t = spec.get("tense") or "present"
            return t if t in vc.VALID_TENSES else "present"
        t = spec.get("tense") or "praesens"
        return t if t in vc.VALID_TENSES_DE else "praesens"

    def conjugation_key(self, spec):
        if spec.get("type") != "conjugation" or not spec.get("verb"):
            return None
        return f"{spec['verb']}|{self.tense(spec)}"

    def form(self, infinitive, tense, person):
        """FR wie die App konjugiert; DE nur die Präsensliste aus verbs_de.json."""
        if self.french:
            return self.french.form(infinitive, tense, person)
        verb = self.verbs.get(infinitive) or {}
        if tense == "praesens" and verb.get("present"):
            return verb["present"][person]
        return None

    def build(self, spec, lesson, index):
        """Bewertete Schritte eines Specs (wie ExerciseFactory.build)."""
        t = spec["type"]
        tg, nt = self.target, self.native
        steps = []
        if t in ("vocabIntro", "vocabProd"):
            for sub, vocab_id in enumerate(spec.get("vocab") or []):
                item = self.c.vocab.get(vocab_id)
                if not item:
                    continue
                if t == "vocabIntro":
                    steps.append(Step((index, sub), KINDS[t], item[tg], item[nt]))
                else:
                    steps.append(Step((index, sub), KINDS[t], item[nt], item[tg]))
        elif t == "matching":
            ids = spec["vocab"] if spec.get("vocab") is not None else lesson["newVocab"][:6]
            items = [self.c.vocab[v] for v in ids if v in self.c.vocab]
            if len(items) >= 3:
                steps.append(Step((index, None), KINDS[t], ", ".join(i[tg] for i in items),
                                  ", ".join(f"{i[tg]} – {i[nt]}" for i in items)))
        elif t == "scene":
            steps.append(Step((index, None), "Szene", "\n".join(dialogue_lines(spec.get("passage"))),
                              "\n".join(dialogue_lines(spec.get("translation")))))
        elif t == "tip":
            title = f"{spec['passageTitle']}: " if spec.get("passageTitle") else ""
            rule = f" → {spec['rule']}" if spec.get("rule") else ""
            steps.append(Step((index, None), "Hinweis", f"{title}{spec.get('text')} · {cell(spec.get(tg))}{rule}",
                              spec.get(nt)))
        elif t == "speak":
            if spec.get("passage"):
                steps.append(Step((index, None), "Sprechen", f"Rolle {spec.get('role')}:\n" +
                                  "\n".join(dialogue_lines(spec["passage"])),
                                  "\n".join(dialogue_lines(spec.get("translation")))))
            else:
                steps.append(Step((index, None), "Sprechen", spec.get(tg), spec.get(nt)))
        elif t == "roleplay":
            steps += [self.turn(spec, turn, (index, sub)) for sub, turn in enumerate(spec.get("turns") or [])]
        elif t in ("reading", "listening", "dictation"):
            label = "Lesetext" if t == "reading" else "Hörtext"
            questions = [spec] if t == "dictation" else spec.get("questions") or []
            for sub, q in enumerate(questions):
                step = self.single(q, (index, sub if t != "dictation" else None))
                if step:
                    if t != "dictation":
                        step.kind = f"{label}: {step.kind}"
                    steps.append(step)
        else:
            step = self.single(spec, (index, None))
            if step:
                steps.append(step)
        return steps

    def turn(self, spec, turn, ref):
        """Ein Schritt in „Du bist Paul“: Partnerzeile, Auftrag, Optionen bzw. Reaktion."""
        tg = self.target
        parts = []
        if turn.get("line"):
            parts.append(f"{turn.get('speaker')}: {turn['line'].get(tg)}")
        parts.append(f"Auftrag: {turn.get('task')}")
        typed = turn.get("typed")
        kind = f"Du bist {spec.get('role')}"
        if typed:
            wrong = (typed.get("wrongReaction") or {}).get(tg)
            parts.append(f"tippen (falsch → {wrong})")
            return Step(ref, kind + " ✎✎", " · ".join(parts), typed.get(tg), typed=2)
        options, solution = [], ""
        for option in turn.get("options") or []:
            if option.get("correct") is True:
                solution = option.get(tg)
                options.append(option.get(tg))
            else:
                options.append(f"{option.get(tg)} (→ {(option.get('reaction') or {}).get(tg)})")
        parts.append(f"[{' / '.join(options)}]")
        return Step(ref, kind, " · ".join(parts), solution)

    def single(self, spec, ref):
        t = spec["type"]
        tg, nt = self.target, self.native
        if t == "cloze":
            if not spec.get("text") or not spec.get("answer"):
                return None
            choices = spec.get("choices") or []
            if len(choices) >= 2:
                return Step(ref, "Lücke (Auswahl)", f"{spec['text']} [{' / '.join(choices)}]", spec["answer"])
            content = spec["text"] + (f" · Hinweis: {spec['hint']}" if spec.get("hint") else "")
            return Step(ref, "Lücke ✎", content, spec["answer"], typed=1)
        if t == "conjugation":
            person = spec.get("person", 0)
            tense = self.tense(spec)
            form = self.form(spec.get("verb"), tense, person) if person in range(6) else None
            pronoun = PRONOUNS[tg][person] if person in range(6) else "?"
            if self.french and form:
                pronoun = self.french.pronoun(person, form, tense)
            return Step(ref, KINDS[t], f"{pronoun} … ({spec.get('verb')}, {tense})", form or "(Konjugator)", typed=1)
        if t == "translate":
            return Step(ref, KINDS[t], spec.get(nt), spec.get(tg), typed=2)
        if t == "dictation":
            return Step(ref, KINDS[t], f"(hören) {spec.get(nt) or ''}", spec.get(tg), typed=2)
        if t == "wordOrder":
            also = "".join(f" / {a}" for a in spec.get("altAnswers") or [])
            return Step(ref, KINDS[t], spec.get(nt), (spec.get(tg) or "") + also)
        if t == "mcSentence":
            others = " / ".join(spec.get("distractors") or [])
            return Step(ref, KINDS[t], f"{spec.get('question') or spec.get('text') or spec.get(nt) or ''} [{others}]",
                        spec.get("answer"))
        if t == "errorCorrection":
            return Step(ref, KINDS[t], f"✗ {spec.get('text')}", spec.get("answer"))
        return None

    def table_step(self, spec, index):
        verb, tense = spec["verb"], self.tense(spec)
        if self.french:
            shown = self.french.table(verb, tense)
        else:
            forms = [self.form(verb, tense, p) for p in range(6)]
            shown = ", ".join(f"{PRONOUNS[self.target][p]} {f}" for p, f in enumerate(forms)) if all(forms) else None
        return Step((index, None), "Tabelle", f"{verb} · {tense}", shown or "(Konjugator)")

    def conjugated_before(self, position):
        keys = set()
        for lesson in self.c.lessons[:position]:
            keys |= {k for k in map(self.conjugation_key, lesson["exercises"]) if k}
        return keys

    def lesson_steps(self, position):
        lesson = self.c.lessons[position]
        new_words = set(lesson["newVocab"])
        presented, tabled = set(), self.conjugated_before(position)
        steps = []
        for index, spec in enumerate(lesson["exercises"]):
            built = self.build(spec, lesson, index)
            if not built:
                continue
            key = self.conjugation_key(spec)
            if key and key not in tabled:
                tabled.add(key)
                steps.append(self.table_step(spec, index))
            elif spec["type"] in CARD_TYPES:
                ids = spec["vocab"] if spec.get("vocab") is not None else lesson["newVocab"][:6]
                for vocab_id in [v for v in ids if v in new_words and v not in presented]:
                    presented.add(vocab_id)
                    item = self.c.vocab.get(vocab_id)
                    if item:
                        steps.append(Step((index, None), "Karte", item[self.target], item[self.native]))
            steps += built
        return steps

    def lesson_sheet(self, position):
        lesson = self.c.lessons[position]
        unit = self.c.unit_of[lesson["id"]]
        steps = self.lesson_steps(position)
        by_ref = {}
        for step in steps:
            if step.scored:
                by_ref.setdefault(step.ref, step)

        lesson_notes = []
        for f in self.checker.lesson_findings(position):
            text = f"Freitext: {', '.join(f.words)} — {f.reason}"
            step = by_ref.get((f.index, f.sub)) if f.index != "-" else None
            (step.notes if step else lesson_notes).append(text)

        tasks, closing = vc.sentence_tasks(lesson["exercises"])
        limit = vc.sentence_limit(lesson)
        kind = lesson.get("kind")
        anywhere = kind in vc.FREE_SENTENCE_KINDS
        for task in tasks:
            step = by_ref.get(task)
            if step and task[0] < closing and not anywhere:
                step.notes.append("B4: Satz vor dem Schlussteil")
        if len(tasks) > limit:
            lesson_notes.append(f"B4: {len(tasks)} Satz-Tippaufgaben, höchstens {limit}")

        scored = [s for s in steps if s.scored]
        typed = sum(1 for s in scored if s.typed)
        kinds = {spec["type"] for spec in lesson["exercises"]}
        cards = sum(1 for s in steps if s.kind in ("Karte", "Tabelle"))
        others = len(steps) - len(scored) - cards
        d1 = []
        if kind:  # D1 gilt im neuen Aufbau je Einheit
            pass
        elif len(scored) > 28:
            d1.append("> 28 Übungen")
        if not kind:
            if typed < 7 or typed < 0.3 * len(scored):
                d1.append("zu wenig getippt (≥ 7 und ≥ 30 %)")
            d1 += [f"kein {k}" for k in ("reading", "listening") if k not in kinds]

        words = [self.c.vocab[v][self.target] for v in lesson["newVocab"] if v in self.c.vocab]
        out = [
            f"## L{position + 1} · {lesson['id']} · {lesson['title']}",
            "",
            f"- **Einheit:** {unit['level']} {unit['id']} · **Grammatik:** {', '.join(lesson.get('grammar') or []) or '–'}"
            + (f" · **Art:** {kind}" if kind else "")
            + (" · bestanden ab 70 %" if kind == "checkpoint" else ""),
            f"- **Neue Wörter ({len(words)}):** {', '.join(words)}",
            f"- **Schritte:** {len(steps)}, davon {cards} Karten · "
            + (f"{others} Szenen/Hinweise · " if others else "") +
            f"**Übungen:** {len(scored)}, getippt {typed} ({typed / max(len(scored), 1):.0%}) · "
            f"**Satz-Tippaufgaben:** {len(tasks)} (höchstens {limit})"
            + ("" if anywhere else f", Schlussteil ab #{closing}")
            + (f" · ⚠️ D1: {', '.join(d1)}" if d1 else ""),
        ]
        out += [f"- ⚠️ {n}" for n in lesson_notes]
        out += ["", "| Nr | Ref | Art | Inhalt | Lösung | Befunde |", "|---|---|---|---|---|---|"]
        for n, step in enumerate(steps, 1):
            notes = "; ".join(f"⚠️ {x}" for x in step.notes)
            out.append(f"| {n} | {ref_text(step.ref)} | {step.kind} | {cell(step.content)} | "
                       f"{cell(step.solution)} | {cell(notes)} |")
        return "\n".join(out), sum(len(s.notes) for s in steps) + len(lesson_notes)

    # -- Einheit -----------------------------------------------------------------

    def unit_sheet(self, unit_id):
        unit = next((u for u in self.c.course["units"] if u["id"] == unit_id), None)
        if not unit:
            raise SystemExit(f"Einheit {unit_id} gibt es nicht")
        blocks, findings, rows = [], 0, []
        for lesson in unit["lessons"]:
            position = self.c.pos[lesson["id"]]
            text, n = self.lesson_sheet(position)
            blocks.append(text)
            findings += n
            scored = [s for s in self.lesson_steps(position) if s.scored]
            written = sum(slots(spec) for spec in lesson["exercises"] if spec["type"] not in CARD_TYPES)
            rows.append((lesson["id"], len(scored), written, sum(1 for s in scored if s.typed)))
        sums = ["Summe", *(sum(r[i] for r in rows) for i in (1, 2, 3))]
        table = [f"## Einheit {unit_id} · {unit['title']}: Summen", "",
                 "| Lektion | Übungen | geschrieben | getippt |", "|---|---|---|---|"]
        table += ["| " + " | ".join(map(str, row)) + " |" for row in [*rows, sums]]
        return "\n\n".join([*blocks, "\n".join(table)]), findings

    # -- Station -----------------------------------------------------------------

    def station_sheet(self, rule_id, with_text=True):
        c = self.c
        rule = c.rules.get(rule_id)
        if not rule:
            raise SystemExit(f"Regel {rule_id} gibt es nicht")
        covering = c.covering(rule_id)
        opening = c.opening(rule)
        opening_at = c.pos[opening] if opening else None
        bank = [s for s in c.bank.get(rule_id, []) if s.get("type") in GRAMMAR_TYPES]
        at_open = [s for s in bank if s.get("afterLesson") is None
                   or (opening_at is not None and c.pos.get(s["afterLesson"], 10**6) <= opening_at)]
        first = covering[0] if covering else None
        with_lesson = first and opening_at is not None and c.pos[first] - 1 == opening_at
        out = [
            f"## Station {rule_id} · {rule['title']} ({rule['level']})",
            "",
            f"- **Lektionen:** {', '.join(covering) or '–'} · **öffnet nach:** {opening or '–'}"
            + (" (mit ihrer Lektion)" if with_lesson else " ⚠️ E1: nicht mit ihrer Lektion"),
            f"- **Aufgaben beim Öffnen:** {len(at_open)} · **gesamt:** {len(bank)}"
            + ("" if len(at_open) >= vc.GRAMMAR_PRACTICE_TARGET and len(bank) >= vc.GRAMMAR_PRACTICE_TOTAL
               else f" ⚠️ E2: mindestens {vc.GRAMMAR_PRACTICE_TARGET} / {vc.GRAMMAR_PRACTICE_TOTAL}"),
            f"- **Erklärung:** {'gegliedert' if rule.get('sections') else '⚠️ noch ohne Abschnitte'}, "
            f"{len(rule['examples'])} Beispiele, {len(explanation_text(rule))} Zeichen",
        ]
        if with_text:
            out += ["", "### Erklärung", "", rule["explanation"]]
            for section in rule.get("sections") or []:
                out += ["", f"**{section['title']}**", "", section.get("text") or ""]
                table = section.get("table")
                if table:
                    width = len(table["rows"][0])
                    headers = table.get("headers") or [""] * width
                    out += ["", "| " + " | ".join(map(cell, headers)) + " |", "|" + "---|" * width]
                    out += ["| " + " | ".join(map(cell, row)) + " |" for row in table["rows"]]
            out += ["", "**Beispiele:**", ""] + [f"- {e['fr']} — {e['de']}" for e in rule["examples"]]
            if rule.get("typicalMistake"):
                out += ["", "**Typische Fehler:**", "", rule["typicalMistake"]]
        out += ["", "### Übungsbank", "", "| Nr | Riegel | beim Öffnen | Art | Aufgabe | Lösung | Befunde |",
                "|---|---|---|---|---|---|---|"]
        findings = 0
        for i, spec in enumerate(bank):
            step = self.single(spec, (i, None))
            notes = []
            unknown = c.unknown_words(rule, spec)
            if unknown:
                notes.append("unbekannt: " + ", ".join(unknown))
            unexplained = c.unexplained_answer(rule, spec)
            if unexplained:
                notes.append(f"nicht im Text: {unexplained}")
            early = c.early_freetext(rule, spec)
            if early:
                notes.append("frei getippt vor seiner Lektion: " + ", ".join(early))
            findings += bool(notes)
            gate = spec.get("afterLesson") or "–"
            mark = "✓" if spec in at_open else ""
            out.append(f"| {i} | {gate} | {mark} | {step.kind if step else spec['type']} | "
                       f"{cell(step.content if step else '')} | {cell(step.solution if step else '')} | "
                       f"{cell('; '.join('⚠️ ' + n for n in notes))} |")
        return "\n".join(out), findings


def explanation_text(rule):
    parts = [rule["explanation"], rule.get("typicalMistake") or ""]
    for section in rule.get("sections") or []:
        parts += [section["title"], section.get("text") or ""]
        for row in (section.get("table") or {}).get("rows") or []:
            parts += row
    parts += [e["fr"] + " " + e["de"] for e in rule["examples"]]
    return normalize(" ".join(parts))


def expand(keys):
    for key in keys:
        if "-" in key and all(p.isdigit() for p in key.split("-", 1)):
            a, b = map(int, key.split("-", 1))
            yield from (str(n) for n in range(a, b + 1))
        else:
            yield key


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--course", choices=["fr", "de"], default="fr", help="Lernsprache des Kurses")
    parser.add_argument("--lesson", action="append", default=[], help="Nr. (ab 1), Bereich 1-10 oder ID")
    parser.add_argument("--unit", action="append", default=[], help="Einheit, z. B. a1_u1: alle Lektionen und Summen")
    parser.add_argument("--station", action="append", default=[], help="Regel-ID, z. B. g_avoir")
    parser.add_argument("--no-text", action="store_true", help="Station ohne Erklärtext")
    args = parser.parse_args()
    if not (args.lesson or args.unit or args.station):
        parser.print_help()
        return 2
    sheet = Sheet(args.course)
    blocks, findings = [], 0
    for key in expand(args.lesson):
        text, n = sheet.lesson_sheet(sheet.lesson_position(key))
        blocks.append(text)
        findings += n
    for unit_id in args.unit:
        text, n = sheet.unit_sheet(unit_id)
        blocks.append(text)
        findings += n
    for rule_id in args.station:
        text, n = sheet.station_sheet(rule_id, with_text=not args.no_text)
        blocks.append(text)
        findings += n
    print("\n\n".join(blocks))
    return 0


if __name__ == "__main__":
    sys.exit(main())
