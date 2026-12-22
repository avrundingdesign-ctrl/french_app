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
        self.voices = {}  # gesprochener Text → Stimme (None = Standard)
        self.current = threading.local()  # Runner arbeitet parallel

    def synthesize(self, spoken, language, voice=None):
        self.calls.append(spoken)
        self.voices[spoken] = voice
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
            pcm, rate, _ = self.synthesize(item.spoken, item.language, getattr(item, "voice", None))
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


CAST = {"Paul": "m1", "Thomas": "m2", "Julie": "f1", "La boulangère": "f", "Le serveur": "m",
        "Ein Mann": "m", "Der Mann": "Ein Mann"}
POOLS = {"f": ["F1", "F2"], "m": ["M1", "M2"]}
DIALOG = "Paul : Bonjour, madame !\nLa boulangère : Bonjour ! Un croissant ?\nPaul : Merci !"


class DialogTests(unittest.TestCase):
    def test_dialog_is_recognised_forms_are_not(self):
        self.assertEqual(gs.dialog_lines(DIALOG, CAST), [
            ("Paul", "Bonjour, madame !"), ("La boulangère", "Bonjour ! Un croissant ?"), ("Paul", "Merci !"),
        ])
        self.assertEqual(gs.dialog_lines("Lena: Hallo!\nKellner: Guten Tag!", {"Lena": "f", "Kellner": "m"}),
                         [("Lena", "Hallo!"), ("Kellner", "Guten Tag!")])
        self.assertIsNone(gs.dialog_lines("Nom : Garcia\nPrénom : Ana", CAST))
        self.assertIsNone(gs.dialog_lines("Lundi : fermé\nDimanche : de 9 h à midi", CAST))
        self.assertIsNone(gs.dialog_lines("Paul : Bonjour !", CAST), "eine Zeile ist kein Dialog")

    def test_unknown_lines_go_to_the_narrator(self):
        lines = gs.dialog_lines(DIALOG + "\nAm Ende sagt Paul : « Au revoir ! »", CAST)
        self.assertEqual(lines[-1], (None, "Am Ende sagt Paul : « Au revoir ! »"))
        # Doppelpunkt im Satz zählt nicht als Sprecher.
        lines = gs.dialog_lines("Paul : Un thé et un café : huit euros.\nJulie : Merci !", CAST)
        self.assertEqual(lines[0], ("Paul", "Un thé et un café : huit euros."))

    def test_fixed_roles_first_then_first_free_voice(self):
        voices = gs.assign_voices(["Le serveur", "Julie", "Thomas"], CAST, POOLS, "F1")
        self.assertEqual(voices["Thomas"], "M2")
        self.assertEqual(voices["Le serveur"], "M1", "Paul fehlt → erste freie Männerstimme")
        self.assertEqual(voices["Julie"], "F1")
        voices = gs.assign_voices(["La boulangère", "Julie"], CAST, POOLS, "F1")
        self.assertEqual((voices["Julie"], voices["La boulangère"]), ("F1", "F2"), "keine Doppelbelegung")

    def test_pool_exhausted_reuses_a_voice(self):
        cast = {"A": "f", "B": "f", "C": "f"}
        voices = gs.assign_voices(["A", "B", "C"], cast, POOLS, "F1")
        self.assertEqual([voices[s] for s in "ABC"], ["F1", "F2", "F1"])

    def test_alias_speaks_like_its_figure(self):
        voices = gs.assign_voices(["Ein Mann", "Der Mann", "Julie"], CAST, POOLS, "F1")
        self.assertEqual(voices["Der Mann"], voices["Ein Mann"])
        self.assertEqual(voices["Ein Mann"], "M1")

    def test_narrator_reads_with_main_voice_if_free(self):
        self.assertEqual(gs.assign_voices(["Paul"], CAST, POOLS, "F1")[None], "F1")
        self.assertEqual(gs.assign_voices(["Julie", "Paul"], CAST, POOLS, "F1")[None], "F2")

    def test_segments_drop_names_and_use_spoken_form(self):
        config = {"languages": {"fr-FR": {"voice": "F1", "voices": POOLS, "cast": CAST}}}
        segments = gs.dialog_segments(DIALOG.replace("Merci !", "Merci (beaucoup) !"), "fr-FR", config, "gemini")
        self.assertEqual([(s.speaker, s.spoken, s.voice) for s in segments], [
            ("Paul", "Bonjour, madame !", "M1"),
            ("La boulangère", "Bonjour ! Un croissant ?", "F1"),
            ("Paul", "Merci beaucoup !", "M1"),
        ])
        self.assertIsNone(gs.dialog_segments("Nom : Garcia\nPrénom : Ana", "fr-FR", config, "gemini"))
        self.assertIsNone(gs.dialog_segments(DIALOG, "fr-FR", {"languages": {"fr-FR": {"voice": "F1"}}}, "gemini"),
                          "ohne Besetzung bleibt alles bei einer Stimme")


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
        self.config["languages"]["fr-FR"].update(voice="F1", voices=POOLS, cast=CAST)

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

    def test_redo_regenerates_only_matching_texts(self):
        state = {}
        catalog = self.catalog(["le chien", "la maison"])
        self.run_pipeline(catalog, state)
        plan = gs.build_plan(catalog, state, self.config, {}, "gemini", redo=["chien"])
        self.assertEqual({item.text: item.action for item in plan.items}, {"le chien": "generate", "la maison": "keep"})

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

    def clip_duration(self, state, text):
        return state["fr-FR"][text]["duration"]

    def test_dialog_is_voiced_line_by_line(self):
        state = {}
        catalog = self.catalog([DIALOG, "Nom : Garcia\nPrénom : Ana", "le chien"])
        plan, runner, index, backend = self.run_pipeline(catalog, state)

        self.assertEqual(backend.voices["Bonjour, madame !"], "M1")
        self.assertEqual(backend.voices["Bonjour ! Un croissant ?"], "F1")
        self.assertEqual(backend.voices["Merci !"], "M1")
        self.assertIsNone(backend.voices["le chien"], "Einzelclips mit Standardstimme")
        self.assertFalse(any("Paul" in call for call in backend.calls), "Namen werden nicht gesprochen")
        self.assertEqual(sum(1 for call in backend.calls if "Garcia" in call), 1, "Formular bleibt ein Clip")
        self.assertIn(DIALOG, index["clips"]["fr-FR"])
        self.assertTrue((gs.AUDIO_DIR / index["clips"]["fr-FR"][DIALOG]).exists())
        entry = state["fr-FR"][DIALOG]
        self.assertEqual(entry["cast"], {"Paul": "M1", "La boulangère": "F1"})
        self.assertGreater(entry["duration"], 2 * gs.DIALOG_PAUSE + 1.5)
        self.assertEqual(list(gs.segments_dir().glob("*")), [], "Zwischenablage wird geleert")

        # Zweiter Lauf: nichts zu tun.
        plan, _, _, backend = self.run_pipeline(catalog, state)
        self.assertEqual(backend.calls, [])

        # Andere Stimme für Paul → nur der Dialog wird neu erzeugt.
        self.config["languages"]["fr-FR"]["voices"] = {"f": ["F1", "F2"], "m": ["M9", "M2"]}
        _, _, _, backend = self.run_pipeline(catalog, state)
        self.assertEqual(sorted(backend.calls), ["Bonjour ! Un croissant ?", "Bonjour, madame !", "Merci !"])
        self.assertEqual(state["fr-FR"][DIALOG]["cast"]["Paul"], "M9")

    def test_single_lines_speak_with_the_voice_of_their_character(self):
        speaker = next(name for name, role in CAST.items() if role == "m1")
        catalog = {"languages": {"fr-FR": [
            {"text": "Oui !", "source": "Vokabel"},
            {"text": "Oui !", "source": "Szene", "speaker": speaker},
            {"text": "Oui !", "source": "Szene", "speaker": "Unbekannt"},
        ]}}
        state = {}
        plan, _, index, backend = self.run_pipeline(catalog, state)
        self.assertEqual(backend.calls, ["Oui !"] * 3)
        clips = index["clips"]["fr-FR"]
        self.assertEqual(set(clips), {"Oui !", f"{speaker}|Oui !", "Unbekannt|Oui !"})
        self.assertEqual(len(set(clips.values())), 3)
        entries = state["fr-FR"]
        self.assertEqual(entries[f"{speaker}|Oui !"]["voice"], POOLS["m"][0])
        self.assertEqual(entries["Oui !"]["voice"], "F1")
        self.assertEqual(plan.unknown_speakers, {("fr-FR", "Unbekannt")})

        # Zweiter Lauf: nichts zu tun. Andere Besetzung: nur diese Zeile neu.
        _, _, _, backend = self.run_pipeline(catalog, state)
        self.assertEqual(backend.calls, [])
        self.config["languages"]["fr-FR"]["cast"] = {**CAST, speaker: "m2"}
        plan, _, _, _ = self.run_pipeline(catalog, state)
        self.assertEqual([item.key for item in plan.by_action("generate")], [f"{speaker}|Oui !"])

    def test_dialog_retries_only_the_wrong_line_then_goes_to_review(self):
        state = {}
        _, runner, index, backend = self.run_pipeline(self.catalog([DIALOG]), state,
                                                      backend=FakeBackend(wrong={"Merci !"}))
        self.assertEqual(backend.calls.count("Merci !"), 2)
        self.assertEqual(backend.calls.count("Bonjour, madame !"), 1)
        self.assertEqual(index["skipped"]["fr-FR"], [DIALOG])
        self.assertIn("Zeile 3", state["fr-FR"][DIALOG]["reason"])
        self.assertTrue((gs.SPEECH_DIR / state["fr-FR"][DIALOG]["file"]).exists(), "ganzer Dialog zum Anhören")

    def test_dialog_resumes_after_abort(self):
        class Quota(FakeBackend):
            def synthesize(self, spoken, language, voice=None):
                if spoken == "Merci !":
                    raise gs.QuotaExhausted("leer")
                return super().synthesize(spoken, language, voice)

        state = {}
        _, runner, index, _ = self.run_pipeline(self.catalog([DIALOG]), state, backend=Quota(), prune=False)
        self.assertTrue(runner.stop.is_set())
        self.assertNotIn(DIALOG, index["clips"]["fr-FR"])
        self.assertEqual(len(list(gs.segments_dir().glob("*.wav"))), 2, "fertige Zeilen bleiben liegen")

        _, _, index, backend = self.run_pipeline(self.catalog([DIALOG]), state)
        self.assertEqual(backend.calls, ["Merci !"])
        self.assertIn(DIALOG, index["clips"]["fr-FR"])
        self.assertEqual(list(gs.segments_dir().glob("*")), [])

    def test_dialog_in_batch_mode(self):
        state = {}
        catalog = self.catalog([DIALOG, "le chien"])
        plan = gs.build_plan(catalog, state, self.config, {}, "gemini")
        gs.apply_plan_to_state(plan, state)
        backend = FakeBatchBackend(wrong={"Merci !"})
        runner = gs.Runner(backend, self.config, state, verify=True, max_usd=5)
        runner.run_batches(plan.by_action("generate"), workers=2)
        index = gs.build_index(state)

        self.assertEqual(len(backend.jobs["batches/test0"]), 4, "drei Dialogzeilen + ein Wort")
        self.assertEqual(len(backend.jobs["batches/test1"]), 1, "nur die falsche Zeile noch einmal")
        self.assertTrue(backend.jobs["batches/test1"][0]["metadata"]["key"].endswith("#2"))
        self.assertEqual(backend.voices["Bonjour, madame !"], "M1")
        self.assertEqual(set(index["clips"]["fr-FR"]), {"le chien"})
        self.assertEqual(index["skipped"]["fr-FR"], [DIALOG])

        # Ohne Fehler: Dialog wird aus den Batch-Zeilen zusammengesetzt.
        state = {}
        plan = gs.build_plan(catalog, state, self.config, {}, "gemini")
        runner = gs.Runner(FakeBatchBackend(), self.config, state, verify=True, max_usd=5)
        runner.run_batches(plan.by_action("generate"), workers=2)
        index = gs.build_index(state)
        self.assertEqual(set(index["clips"]["fr-FR"]), {"le chien", DIALOG})
        self.assertEqual(list(gs.segments_dir().glob("*")), [])

    def test_estimate_counts_dialog_lines(self):
        plan = gs.build_plan(self.catalog([DIALOG]), {}, self.config, {}, "gemini")
        item = plan.items[0]
        self.assertEqual(len(item.segments), 3)
        self.assertFalse(item.rewritten)
        single = gs.Item("fr-FR", DIALOG, "", spoken=item.spoken)
        self.assertGreater(gs.estimate([item], self.config, True)[1], gs.estimate([single], self.config, True)[1])

    def test_estimate_scales_with_text(self):
        short = [gs.Item("fr-FR", "x", "", spoken="le chien")]
        long = [gs.Item("fr-FR", "x", "", spoken="le chien " * 20)]
        self.assertLess(gs.estimate(short, self.config, True)[1], gs.estimate(long, self.config, True)[1])


if __name__ == "__main__":
    unittest.main(verbosity=1)
