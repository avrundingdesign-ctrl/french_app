#!/usr/bin/env python3
"""Tests für tools/generate_speech.py — ohne Netz, mit Fake-Backend.

Aufruf: python3 tools/test_generate_speech.py
"""

import array
import datetime as dt
import json
import math
import sys
import tempfile
import threading
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_speech as gs  # noqa: E402

RATE = 24000


def tone(seconds: float, amplitude: int = 8000) -> bytes:
    samples = array.array("h", (
        int(amplitude * math.sin(2 * math.pi * 220 * i / RATE)) for i in range(int(RATE * seconds))
    ))
    return samples.tobytes()


class FakeBackend:
    """Spricht „Ton“ passend zur Textlänge; Transkript = Text, außer bei `wrong`."""

    name = "gemini"
    can_verify = True

    def __init__(self, wrong=()):
        self.wrong = set(wrong)
        self.calls = []
        self.current = threading.local()  # Runner arbeitet parallel

    def synthesize(self, spoken, language, voice=None):
        self.calls.append(spoken)
        self.current.spoken = spoken
        pcm = gs.silence(RATE, 0.4) + tone(0.3 + len(spoken) / 14) + gs.silence(RATE, 0.4)
        return pcm, RATE, gs.Usage(tts_in=20, tts_out=50)

    def transcribe(self, pcm, rate, language):
        spoken = self.current.spoken
        transcript = "quelque chose de faux" if self.wrong & {"*", spoken} else spoken
        if transcript == spoken and any(ch.isdigit() for ch in spoken):
            transcript = "vingt-cinq"  # Ziffern kommen als Wörter zurück
        return transcript, gs.Usage(verify_in=40)

    def judge(self, pcm, rate, language, expected):
        ok = not (self.wrong & {"*", expected})
        return ok, "YES" if ok else "NO: autre chose", gs.Usage(verify_in=40)


class FakeBatchBackend(FakeBackend):
    """Batch-API im Speicher: Aufträge sind sofort fertig, Antworten wie bei Gemini."""

    def __init__(self, wrong=()):
        super().__init__(wrong)
        self.jobs = {}

    def create_batch(self, items, display_name):
        name = f"batches/test{len(self.jobs)}"
        responses = []
        for item in items:
            pcm, rate, _ = self.synthesize(item.spoken, item.language)
            responses.append({
                "response": {
                    "candidates": [{"content": {"parts": [{"inlineData": {
                        "mimeType": "audio/wav",
                        "data": __import__("base64").b64encode(gs.wav_bytes(pcm, rate)).decode(),
                    }}]}}],
                    "usageMetadata": {"promptTokenCount": 3, "candidatesTokenCount": 40},
                },
                "metadata": {"key": gs.batch_key(item)},
            })
        self.jobs[name] = responses
        return name

    def get_batch(self, name):
        return {"name": name, "metadata": {"state": "BATCH_STATE_SUCCEEDED",
                "output": {"inlinedResponses": {"inlinedResponses": self.jobs[name]}}}}

    def transcribe(self, pcm, rate, language):
        # Im Batch gibt es keinen „aktuellen“ Text pro Thread — Länge verrät ihn.
        return self.by_length(pcm, rate), gs.Usage(verify_in=40)

    def by_length(self, pcm, rate):
        duration = gs.pcm_duration(pcm, rate) - 0.12
        spoken = min(self.calls, key=lambda text: abs((0.3 + len(text) / 14) - duration))
        return "quelque chose de faux" if self.wrong & {"*", spoken} else spoken


class SpokenFormTests(unittest.TestCase):
    def check(self, text, expected, language="fr-FR"):
        self.assertEqual(gs.spoken_form(text, language), expected, text)

    def test_vocab_notation(self):
        self.check("beau / belle", "beau, belle")
        self.check("allemand(e)", "allemand, allemande")
        self.check("quel(le)", "quel, quelle")
        self.check("ne … pas", "ne pas")
        self.check("avoir peur (de)", "avoir peur")
        self.check("l'intelligence artificielle (l'IA)", "l'intelligence artificielle")
        self.check("tomber amoureux/amoureuse (de)", "tomber amoureux, amoureuse")
        self.check("après avoir/être + Partizip", "après avoir, être")
        self.check("bitte (höflich)", "bitte", "de-DE")
        self.check("welche(r)", "welche, welcher", "de-DE")
        self.check("(zu)hören", "hören, zuhören", "de-DE")
        self.check("das (Schlaf-)Zimmer", "das Zimmer, Schlafzimmer", "de-DE")
        self.check("die Tochter; das Mädchen", "die Tochter, das Mädchen", "de-DE")
        self.check("Prost! / Gesundheit!", "Prost! Gesundheit!", "de-DE")
        self.check("vertrauen (jdm.)", "vertrauen", "de-DE")
        self.check("etw. leihen", "etwas leihen", "de-DE")
        self.check("(macht einen Satz zur Frage)", "", "de-DE")
        self.check("bevor (+ Infinitiv)", "bevor", "de-DE")
        self.check("il y a + Zeit", "il y a")
        self.check("avoir (= il a eu)", "avoir")
        self.check("drei + vier = ?", "drei plus vier ist gleich?", "de-DE")
        self.check("2:30 Uhr", "2 Uhr 30", "de-DE")
        self.check("Der Zug fährt um 14:00 Uhr.", "Der Zug fährt um 14 Uhr.", "de-DE")

    def test_parentheses_in_sentences_are_read(self):
        self.check("Es geht (mir) besser.", "Es geht mir besser.", "de-DE")
        self.check("Ich bin dreißig (Jahre alt).", "Ich bin dreißig Jahre alt.", "de-DE")

    def test_explanation_symbols_become_pauses(self):
        self.check("«Il ouvrit la porte.» = Il a ouvert la porte.", "«Il ouvrit la porte.» Il a ouvert la porte.")
        self.check("«Il est fatigué.» + «Il va au lit.» → Il est fatigué, donc il va au lit.",
                   "«Il est fatigué.» «Il va au lit.» Il est fatigué, donc il va au lit.")

    def test_sentences_stay_untouched(self):
        for text in (
            "Bonjour, je m'appelle Léa.",
            "Euh… je ne sais pas, peut-être que nous irons au cinéma ce soir avec mes amis.",
            "Le train à destination de Marseille partira avec un retard de vingt minutes.",
        ):
            self.check(text, text)
        self.check("Il se croyait seul ; or, quelqu'un l'observait.", "Il se croyait seul, or, quelqu'un l'observait.")


class LanguageSuspicionTests(unittest.TestCase):
    def test_german_question_in_french_course(self):
        for text in (
            "Du verlässt eine Bäckerei. Was sagst du?",
            "Wie sagt man das auf Französisch?",
            "«On y va !» bedeutet …",
            "«quarante-quatre» ist …",
            "Setze ein: Les gens sont aussi gentils qu'à Paris. (genauso)",
            "30 Prozent",
            "8:15 Uhr",
        ):
            self.assertIsNotNone(gs.language_suspicion(text, "fr-FR"), text)

    def test_french_is_fine(self):
        for text in ("Je voudrais du pain, s'il vous plaît.", "le chien", "Il est dix heures."):
            self.assertIsNone(gs.language_suspicion(text, "fr-FR"), text)

    def test_french_bits_in_german_course(self):
        self.assertIsNotNone(gs.language_suspicion("Wie sagt man « j'ai faim » ?", "de-DE"))
        self.assertIsNotNone(gs.language_suspicion("C'est le chien et la chatte.", "de-DE"))

    def test_german_is_fine(self):
        for text in ("der Kaffee; das Café", "Ich trinke einen Kaffee im Café.", "die Tochter"):
            self.assertIsNone(gs.language_suspicion(text, "de-DE"), text)


class AudioTests(unittest.TestCase):
    def test_trim_silence_keeps_padding(self):
        pcm = gs.silence(RATE, 0.5) + tone(0.2) + gs.silence(RATE, 0.5)
        trimmed = gs.trim_silence(pcm, RATE)
        self.assertAlmostEqual(gs.pcm_duration(trimmed, RATE), 0.2 + 2 * 0.06, delta=0.02)

    def test_trim_silence_of_silence_is_empty(self):
        self.assertEqual(gs.trim_silence(gs.silence(RATE, 0.3), RATE), b"")

    def test_duration_problem(self):
        self.assertIsNone(gs.duration_problem(1.2, "le chien"))
        self.assertIsNotNone(gs.duration_problem(0.1, "le chien"))
        self.assertIsNotNone(gs.duration_problem(9.0, "le chien"))
        self.assertIsNone(gs.duration_problem(6.0, "Mesdames et messieurs, le train partira en retard."))

    def test_wav_roundtrip_and_aac(self):
        pcm = tone(0.5)
        with tempfile.TemporaryDirectory() as tmp:
            wav = Path(tmp) / "t.wav"
            wav.write_bytes(gs.wav_bytes(pcm, RATE))
            self.assertEqual(gs.read_wav(wav), (pcm, RATE))
            target = Path(tmp) / "fr" / "t.m4a"
            gs.encode_aac(pcm, RATE, target, 32000)
            self.assertGreater(target.stat().st_size, 500)


class HelperTests(unittest.TestCase):
    def test_similarity_ignores_case_and_punctuation(self):
        self.assertEqual(gs.similarity("Le chien.", "le chien"), 1.0)
        self.assertEqual(gs.similarity("C’est l’heure !", "c'est l'heure"), 1.0)
        self.assertLess(gs.similarity("le chat", "le chien"), 0.8)

    def test_clip_path_is_stable_and_separates_languages(self):
        composed, decomposed = "un café", "un café"
        self.assertEqual(gs.clip_path("fr-FR", composed), gs.clip_path("fr-FR", decomposed))
        self.assertTrue(gs.clip_path("fr-FR", "radio").startswith("fr/"))
        self.assertNotEqual(gs.clip_path("fr-FR", "radio")[3:], gs.clip_path("de-DE", "radio")[3:])

    def test_price_switches_in_january(self):
        config = json.loads((gs.CONFIG_PATH).read_text(encoding="utf-8"))
        december = gs.price_for(config, dt.date(2026, 12, 9))
        january = gs.price_for(config, dt.date(2027, 1, 2))
        self.assertLess(december["audio_out"], january["audio_out"])


class PipelineTests(unittest.TestCase):
    """Planen → Erzeugen → Index → erneut planen → Aufräumen, in einem Temp-Ordner."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.saved = {name: getattr(gs, name) for name in
                      ("SPEECH_DIR", "STATE_PATH", "REVIEW_DIR", "AUDIO_DIR", "INDEX_PATH", "BATCHES_PATH")}
        gs.SPEECH_DIR = root / "speech"
        gs.STATE_PATH = gs.SPEECH_DIR / "state.json"
        gs.REVIEW_DIR = gs.SPEECH_DIR / "review"
        gs.AUDIO_DIR = root / "Audio"
        gs.INDEX_PATH = gs.AUDIO_DIR / "index.json"
        gs.BATCHES_PATH = gs.SPEECH_DIR / "batches.json"
        self.config = json.loads(self.saved["SPEECH_DIR"].joinpath("voices.json").read_text(encoding="utf-8"))

    def tearDown(self):
        for name, value in self.saved.items():
            setattr(gs, name, value)
        self.tmp.cleanup()

    def catalog(self, fr, de=()):
        return {"languages": {
            "fr-FR": [{"text": t, "source": "Test"} for t in fr],
            "de-DE": [{"text": t, "source": "Test"} for t in de],
        }}

    def run_pipeline(self, catalog, state, overrides=None, backend=None, prune=True):
        backend = backend or FakeBackend()
        plan = gs.build_plan(catalog, state, self.config, overrides or {}, "gemini")
        gs.apply_plan_to_state(plan, state)
        runner = gs.Runner(backend, self.config, state, verify=True, max_usd=5)
        runner.run(plan.by_action("generate"), workers=2)
        if prune:
            gs.prune(plan, state, {item.language for item in plan.items})
        index = gs.build_index(state)
        return plan, runner, index, backend

    def test_full_cycle(self):
        state = {}
        catalog = self.catalog(["le chien", "beau / belle", "Was sagst du? Eine Bäckerei."], ["der Hund"])
        plan, runner, index, backend = self.run_pipeline(catalog, state)

        self.assertEqual(sorted(backend.calls), ["beau, belle", "der Hund", "le chien"])
        self.assertEqual(set(index["clips"]["fr-FR"]), {"le chien", "beau / belle"})
        self.assertEqual(index["skipped"]["fr-FR"], ["Was sagst du? Eine Bäckerei."])
        for path in index["clips"]["fr-FR"].values():
            self.assertTrue((gs.AUDIO_DIR / path).exists())
        self.assertGreater(runner.spent(), 0)

        # Zweiter Lauf: nichts zu tun.
        plan, _, _, backend = self.run_pipeline(catalog, state)
        self.assertEqual(backend.calls, [])
        self.assertEqual(len(plan.by_action("keep")), 3)

        # Sprechform per Override geändert → nur dieser Text neu.
        _, _, _, backend = self.run_pipeline(catalog, state, overrides={"fr-FR": {"beau / belle": "beau ou belle"}})
        self.assertEqual(backend.calls, ["beau ou belle"])

        # Text entfällt → Aufnahme und Stand werden gelöscht.
        old_file = gs.AUDIO_DIR / index["clips"]["fr-FR"]["le chien"]
        _, _, index, _ = self.run_pipeline(self.catalog(["beau / belle"], ["der Hund"]), state,
                                           overrides={"fr-FR": {"beau / belle": "beau ou belle"}})
        self.assertFalse(old_file.exists())
        self.assertNotIn("le chien", state["fr-FR"])
        self.assertEqual(set(index["clips"]["fr-FR"]), {"beau / belle"})

    def test_failed_verification_goes_to_review_and_can_be_accepted(self):
        state = {}
        catalog = self.catalog(["le chien"])
        _, runner, index, backend = self.run_pipeline(catalog, state, backend=FakeBackend(wrong={"*"}))

        self.assertEqual(len(backend.calls), 2, "einmal neu versucht")
        self.assertEqual(len(runner.failed), 1)
        self.assertEqual(index["clips"]["fr-FR"], {})
        self.assertEqual(index["skipped"]["fr-FR"], ["le chien"])
        review = gs.SPEECH_DIR / state["fr-FR"]["le chien"]["file"]
        self.assertTrue(review.exists())

        # Ohne Freigabe: bleibt übersprungen, kein neuer Versuch.
        plan, _, _, backend = self.run_pipeline(catalog, state)
        self.assertEqual(backend.calls, [])
        self.assertEqual(plan.items[0].action, "skip")

        # Nach dem Anhören freigegeben → Clip wandert in die App.
        _, _, index, backend = self.run_pipeline(catalog, state, overrides={"fr-FR": {"le chien": True}})
        self.assertEqual(backend.calls, [])
        self.assertIn("le chien", index["clips"]["fr-FR"])
        self.assertTrue((gs.AUDIO_DIR / index["clips"]["fr-FR"]["le chien"]).exists())
        self.assertFalse(review.exists())

    def test_digits_are_judged_not_compared(self):
        state = {}
        _, runner, index, _ = self.run_pipeline(self.catalog(["25"]), state)
        self.assertEqual(runner.failed, [])
        self.assertIn("25", index["clips"]["fr-FR"])

    def test_override_false_skips(self):
        state = {}
        _, _, index, backend = self.run_pipeline(
            self.catalog(["le chien"], ["(macht einen Satz zur Frage)"]), state,
            overrides={"fr-FR": {"le chien": False}},
        )
        self.assertEqual(backend.calls, [])
        self.assertEqual(index["skipped"]["fr-FR"], ["le chien"])
        self.assertEqual(index["skipped"]["de-DE"], ["(macht einen Satz zur Frage)"])

    def test_batch_mode_generates_and_retries_once(self):
        state = {}
        catalog = self.catalog(["le chien", "la maison est grande", "bonjour tout le monde"])
        plan = gs.build_plan(catalog, state, self.config, {}, "gemini")
        gs.apply_plan_to_state(plan, state)
        backend = FakeBatchBackend(wrong={"la maison est grande"})
        runner = gs.Runner(backend, self.config, state, verify=True, max_usd=5)
        runner.run_batches(plan.by_action("generate"), workers=2)
        index = gs.build_index(state)

        self.assertEqual(len(backend.jobs), 2, "zweite Runde nur für den durchgefallenen Clip")
        self.assertEqual(len(backend.jobs["batches/test1"]), 1)
        self.assertEqual(set(index["clips"]["fr-FR"]), {"le chien", "bonjour tout le monde"})
        self.assertEqual(index["skipped"]["fr-FR"], ["la maison est grande"])
        self.assertEqual(gs.load_json(gs.BATCHES_PATH, {}), {}, "abgeholte Aufträge werden gelöscht")
        self.assertGreater(runner.spent(), 0)

    def test_estimate_scales_with_text(self):
        short = [gs.Item("fr-FR", "x", "", spoken="le chien")]
        long = [gs.Item("fr-FR", "x", "", spoken="le chien " * 20)]
        self.assertLess(gs.estimate(short, self.config, True)[1], gs.estimate(long, self.config, True)[1])


if __name__ == "__main__":
    unittest.main(verbosity=1)
