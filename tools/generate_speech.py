#!/usr/bin/env python3
"""Vertont alle vorlesbaren Texte der App mit einer KI-Stimme (Gemini TTS).

Normalerweise über ``tools/vertonen.sh`` aufgerufen: Das Skript exportiert erst
den Katalog aus der App (welche Texte kann die App vorlesen?) und ruft dann
dieses Programm auf. Ablauf pro Text:

  Sprechform bilden → TTS → Stille kappen → Dauer prüfen → zurück in Text
  schreiben lassen und vergleichen → als AAC (.m4a) ablegen

Ergebnis:
  FrenchApp/Resources/Audio/index.json   Text → Datei (liest die App)
  FrenchApp/Resources/Audio/fr|de/*.m4a  die Aufnahmen
  tools/speech/state.json                Stand je Text (Sprechform, Stimme, Prüfung)

Inkrementell: Erzeugt wird nur, was fehlt oder dessen Sprechform/Stimme sich
geändert hat. Aufnahmen zu Texten, die es nicht mehr gibt, werden gelöscht.

Der API-Key kommt aus GEMINI_API_KEY oder ~/.config/frenchapp/gemini.key und
wird nie ausgegeben oder gespeichert. Nur Standardbibliothek + macOS afconvert.
"""

from __future__ import annotations

import argparse
import array
import base64
import concurrent.futures
import datetime as dt
import hashlib
import json
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import unicodedata
import urllib.error
import urllib.request
import wave
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPEECH_DIR = ROOT / "tools" / "speech"
CONFIG_PATH = SPEECH_DIR / "voices.json"
OVERRIDES_PATH = SPEECH_DIR / "overrides.json"
STATE_PATH = SPEECH_DIR / "state.json"
CATALOG_PATH = SPEECH_DIR / ".catalog.json"
REVIEW_DIR = SPEECH_DIR / "review"
BATCHES_PATH = SPEECH_DIR / "batches.json"  # laufende Batch-Aufträge (Fortsetzen nach Abbruch)
AUDIO_DIR = ROOT / "FrenchApp" / "Resources" / "Audio"
INDEX_PATH = AUDIO_DIR / "index.json"
KEY_FILE = Path.home() / ".config" / "frenchapp" / "gemini.key"
SAMPLES_DIR = ROOT.parent / "stimmproben"
API_BASE = "https://generativelanguage.googleapis.com/v1beta"

# Batch-Aufträge kosten laut Google die Hälfte.
BATCH_PRICE_FACTOR = 0.5

# Gemini zählt Audio mit 25 Token pro Sekunde (Ausgabe) — für die Schätzung.
AUDIO_TOKENS_PER_SECOND = 25
VERIFY_AUDIO_TOKENS_PER_SECOND = 32


# ---------------------------------------------------------------------------
# Sprechform: Notation in Vokabeln so umschreiben, dass sie sich vorlesen lässt
# ---------------------------------------------------------------------------

ABBREVIATIONS = {
    "fr": [(r"\bqn\b", "quelqu'un"), (r"\bqch\b", "quelque chose"), (r"\bqc\b", "quelque chose")],
    "de": [
        (r"\bjdm\.", "jemandem"),
        (r"\bjdn\.", "jemanden"),
        (r"\bjds\.", "jemandes"),
        (r"\betw\.", "etwas"),
    ],
}


GRAMMAR_TERMS = [
    "Infinitiv", "Partizip", "Satz", "Zeit", "Nomen", "Verb", "Adjektiv", "Akkusativ", "Dativ",
    "Genitiv", "Subjonctif", "Indicatif", "infinitif", "subjonctif", "indicatif",
]
MATH_WORDS = {
    "fr": {"+": "plus", "-": "moins", "=?": "égale combien ?"},
    "de": {"+": "plus", "-": "minus", "=?": "ist gleich?"},
}


def spoken_form(text: str, language: str) -> str:
    """Bereinigte Fassung zum Vorlesen. Der Schlüssel bleibt der Originaltext.

    beau / belle → „beau, belle“ · allemand(e) → „allemand, allemande“ ·
    (zu)hören → „hören, zuhören“ · bitte (höflich) → „bitte“ ·
    ne … pas → „ne pas“ · die Tochter; das Mädchen → „die Tochter, das Mädchen“
    """
    s = unicodedata.normalize("NFC", text)
    for pattern, replacement in ABBREVIATIONS.get(language[:2], []):
        s = re.sub(pattern, replacement, s)
    if language.startswith("de"):
        # „2:30 Uhr“ las die KI im Test als „halb zwei“ (falsch) — Uhrzeit
        # deshalb eindeutig vorgeben: „2 Uhr 30“.
        s = re.sub(r"\b(\d{1,2}):(\d{2})\s*Uhr\b",
                   lambda m: f"{int(m.group(1))} Uhr" + (f" {int(m.group(2))}" if m.group(2) != "00" else ""), s)

    # Wortteil in Klammern vorn: (zu)hören, (Schlaf-)Zimmer
    def prefix(match: re.Match) -> str:
        part, hyphen, word = match.group(1), match.group(2), match.group(3)
        joined = part + (word[0].lower() + word[1:] if hyphen else word)
        return f"{word}, {joined}"

    s = re.sub(r"\((\w+)(-?)\)(\w+)", prefix, s)
    # Endung in Klammern direkt am Wort: allemand(e), welche(r), Gips(verband)
    s = re.sub(r"(\w+)\((\w+)\)", lambda m: f"{m.group(1)}, {m.group(1)}{m.group(2)}", s)
    # Klammern: Notation „(+ Satz)“, „(= il a eu)“ fällt weg. In ganzen Sätzen
    # wird der Inhalt mitgelesen (Es geht (mir) besser.), bei Vokabeln sind es
    # Erläuterungen (bitte (höflich), mein (m), avoir peur (de)) und fallen weg.
    s = re.sub(r"\s*\(\s*[+=][^)]*\)", "", s)
    if re.search(r"[.!?…»]\s*$", s):
        s = re.sub(r"\(([^)]*)\)", r"\1", s)
    else:
        s = re.sub(r"\s*\([^)]*\)", "", s)
    # Grammatik-Notation: après avoir + Partizip, il y a + Zeit
    s = re.sub(r"\s*\+\s*(?:%s)\b" % "|".join(GRAMMAR_TERMS), "", s, flags=re.IGNORECASE)
    # Rechenzeichen ausgesprochen: drei + vier = ?
    words = MATH_WORDS.get(language[:2], {})
    s = re.sub(r"\s*\+\s*(?=\w)", f" {words.get('+', 'plus')} ", s)
    s = re.sub(r"\s*[−]\s*(?=\w)", f" {words.get('-', 'minus')} ", s)
    s = re.sub(r"\s*=\s*\?", f" {words.get('=?', '?')}", s)
    # Pfeile, Gleichsetzungen, Verknüpfungen in Erklärungen: kurze Pause
    s = re.sub(r"\s*[→=+]\s*", ", ", s)
    # Alternativen: beau / belle, sein/ihr
    s = re.sub(r"\s*/\s*", ", ", s)
    s = re.sub(r"([!?.]»?)\s*,\s*", r"\1 ", s)
    # Mehrere Bedeutungen: die Tochter; das Mädchen
    s = re.sub(r"\s*;\s*", ", ", s)
    # Auslassung als Notation (ne … pas) — nur bei kurzen Einträgen, in
    # Sätzen ist „…“ eine gesprochene Pause und bleibt.
    if len(s.split()) <= 6:
        s = re.sub(r"\s*(…|\.\.\.)\s*", " ", s)
    s = re.sub(r"\s+,", ",", s)
    s = re.sub(r",(\s*,)+", ",", s)
    s = re.sub(r"\s{2,}", " ", s)
    return s.strip(" ,;")


# ---------------------------------------------------------------------------
# Sprach-Verdacht: Texte, die nicht in der Lernsprache stehen
# ---------------------------------------------------------------------------

# Wörter, die es im Französischen nicht gibt — eines davon reicht als Verdacht
# (typisch: deutsche Aufgabenfragen wie „«On y va !» bedeutet …“).
GERMAN_MARKERS = {
    "der", "die", "das", "und", "ist", "nicht", "ich", "sagst", "sagt", "sagen", "wie",
    "was", "ein", "eine", "einen", "einem", "mit", "für", "auf", "man", "sich", "wird",
    "sind", "oder", "aber", "nach", "bei", "zum", "zur", "dem", "den", "wo", "wer", "bist",
    "hast", "hat", "habe", "kann", "möchte", "satz", "wort", "deutsch", "bedeutet",
    "setze", "ergänze", "vervollständige", "übersetze", "bilde", "wähle", "nomen", "lücke",
    "prozent", "uhr",
}
FRENCH_MARKERS = {
    "le", "la", "les", "est", "et", "je", "tu", "vous", "nous", "une", "que", "qui",
    "pas", "ne", "il", "elle", "ce", "dans", "pour", "avec", "sur", "mais", "au", "aux",
    "suis", "sont", "c", "j", "qu", "français",
}


def language_suspicion(text: str, language: str) -> str | None:
    """Grund, falls der Text wohl (auch) in der anderen Sprache steht."""
    words = re.findall(r"\w+", text.lower())
    if language.startswith("fr"):
        if re.search(r"[äöüß]", text.lower()):
            return "enthält ä/ö/ü/ß"
        hits = [w for w in words if w in GERMAN_MARKERS]
        if hits:
            return "deutsche Wörter: " + ", ".join(hits[:4])
    elif language.startswith("de"):
        if "«" in text or "»" in text:
            return "französische Anführungszeichen"
        hits = [w for w in words if w in FRENCH_MARKERS]
        if len(hits) >= 2:
            return "französische Wörter: " + ", ".join(hits[:4])
    return None


# ---------------------------------------------------------------------------
# Audio: PCM, Stille, WAV, AAC
# ---------------------------------------------------------------------------


def trim_silence(pcm: bytes, rate: int, pad_ms: int = 60) -> bytes:
    """Kappt Stille an Anfang und Ende (16 Bit mono), lässt pad_ms Rand."""
    samples = array.array("h")
    samples.frombytes(pcm[: len(pcm) - len(pcm) % 2])
    if not samples:
        return b""
    peak = max(abs(v) for v in samples)
    if peak == 0:
        return b""
    threshold = max(300, int(peak * 0.03))
    start = next(i for i, v in enumerate(samples) if abs(v) > threshold)
    end = next(i for i in range(len(samples) - 1, -1, -1) if abs(samples[i]) > threshold)
    pad = rate * pad_ms // 1000
    return samples[max(0, start - pad): min(len(samples), end + pad + 1)].tobytes()


def silence(rate: int, seconds: float) -> bytes:
    return b"\x00\x00" * int(rate * seconds)


def pcm_duration(pcm: bytes, rate: int) -> float:
    return len(pcm) / 2 / rate


def wav_bytes(pcm: bytes, rate: int) -> bytes:
    with tempfile.SpooledTemporaryFile() as buffer:
        with wave.open(buffer, "wb") as out:
            out.setnchannels(1)
            out.setsampwidth(2)
            out.setframerate(rate)
            out.writeframes(pcm)
        buffer.seek(0)
        return buffer.read()


def read_wav(path: Path) -> tuple[bytes, int]:
    with wave.open(str(path), "rb") as source:
        if source.getnchannels() != 1 or source.getsampwidth() != 2:
            raise ValueError(f"{path.name}: erwartet 16 Bit mono")
        return source.readframes(source.getnframes()), source.getframerate()


def encode_aac(pcm: bytes, rate: int, target: Path, bitrate: int) -> None:
    """PCM → .m4a (AAC) mit macOS afconvert."""
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        wav_path = Path(tmp) / "clip.wav"
        wav_path.write_bytes(wav_bytes(pcm, rate))
        out_path = Path(tmp) / "clip.m4a"
        subprocess.run(
            ["afconvert", "-f", "m4af", "-d", "aac", "-b", str(bitrate), str(wav_path), str(out_path)],
            check=True, capture_output=True,
        )
        shutil.move(str(out_path), target)


def duration_problem(duration: float, spoken: str) -> str | None:
    """Plausibel? Sehr kurz = abgeschnitten, sehr lang = zu viel gesprochen."""
    chars = len(spoken)
    if duration < max(0.25, chars / 30):
        return f"zu kurz ({duration:.1f} s für {chars} Zeichen)"
    if duration > chars / 4 + 2.5:
        return f"zu lang ({duration:.1f} s für {chars} Zeichen)"
    return None


# ---------------------------------------------------------------------------
# Vergleich Transkript ↔ Text
# ---------------------------------------------------------------------------


def normalize_for_compare(text: str) -> str:
    s = unicodedata.normalize("NFC", text).lower().replace("’", "'")
    s = re.sub(r"[^\w' ]+", " ", s)
    return re.sub(r"\s+", " ", s).strip()


def levenshtein(a: str, b: str) -> int:
    if len(a) < len(b):
        a, b = b, a
    previous = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        current = [i]
        for j, cb in enumerate(b, 1):
            current.append(min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (ca != cb)))
        previous = current
    return previous[-1]


def similarity(a: str, b: str) -> float:
    a, b = normalize_for_compare(a), normalize_for_compare(b)
    if not a and not b:
        return 1.0
    return 1 - levenshtein(a, b) / max(len(a), len(b))


# ---------------------------------------------------------------------------
# Konfiguration, Dateien
# ---------------------------------------------------------------------------


def load_json(path: Path, default):
    if not path.exists():
        return default
    with path.open(encoding="utf-8") as f:
        return json.load(f)


def write_json(path: Path, data, compact: bool = False) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    with tmp.open("w", encoding="utf-8") as f:
        if compact:
            json.dump(data, f, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
        else:
            json.dump(data, f, ensure_ascii=False, sort_keys=True, indent=1)
        f.write("\n")
    tmp.replace(path)


def clip_path(language: str, text: str) -> str:
    """Stabiler Dateiname je (Sprache, Text), relativ zum Audio-Ordner."""
    digest = hashlib.sha256(f"{language}\n{unicodedata.normalize('NFC', text)}".encode()).hexdigest()
    return f"{language[:2]}/{digest[:20]}.m4a"


def read_api_key() -> str | None:
    key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not key and KEY_FILE.exists():
        key = KEY_FILE.read_text(encoding="utf-8").strip()
    return key or None


def gemini_backend(config: dict) -> "GeminiBackend":
    key = read_api_key()
    if not key:
        raise SystemExit(
            "Kein API-Key. Key in Google AI Studio kopieren, dann im Terminal:\n"
            "  mkdir -p ~/.config/frenchapp && pbpaste > ~/.config/frenchapp/gemini.key "
            "&& chmod 600 ~/.config/frenchapp/gemini.key"
        )
    return GeminiBackend(config, key)


def price_for(config: dict, today: dt.date | None = None) -> dict:
    today = today or dt.date.today()
    for tier in config["pricing"]["tts"]:
        until = tier.get("until")
        if until is None or today <= dt.date.fromisoformat(until):
            return tier
    return config["pricing"]["tts"][-1]


def voice_settings(config: dict, language: str) -> dict:
    try:
        return config["languages"][language]
    except KeyError:
        raise SystemExit(f"voices.json: keine Einstellungen für {language}")


def fingerprint(config: dict, language: str, spoken: str, backend: str) -> str:
    settings = voice_settings(config, language)
    payload = {
        "backend": backend,
        "spoken": spoken,
        "bitrate": config.get("bitrate", 32000),
    }
    if backend == "gemini":
        payload.update({
            "model": config["tts_model"],
            "voice": settings["voice"],
            "style": settings.get("style", ""),
        })
    else:
        payload["voice"] = settings.get("say_voice", "")
    return hashlib.sha256(json.dumps(payload, sort_keys=True, ensure_ascii=False).encode()).hexdigest()[:16]


# ---------------------------------------------------------------------------
# Backends
# ---------------------------------------------------------------------------


class ApiError(Exception):
    pass


class QuotaExhausted(ApiError):
    pass


@dataclass
class Usage:
    tts_in: int = 0
    tts_out: int = 0
    verify_in: int = 0
    verify_out: int = 0

    def add(self, other: "Usage") -> None:
        self.tts_in += other.tts_in
        self.tts_out += other.tts_out
        self.verify_in += other.verify_in
        self.verify_out += other.verify_out

    def cost(self, config: dict) -> float:
        tts = price_for(config)
        verify = config["pricing"]["verify"]
        return (
            self.tts_in * tts["text_in"] + self.tts_out * tts["audio_out"]
            + self.verify_in * verify["audio_in"] + self.verify_out * verify["text_out"]
        ) / 1_000_000


def audio_from_response(response: dict) -> tuple[bytes, int, Usage]:
    """Audio (PCM) und Verbrauch aus einer generateContent-Antwort."""
    audio = None
    for candidate in response.get("candidates", []):
        for part in candidate.get("content", {}).get("parts", []):
            inline = part.get("inlineData") or part.get("inline_data")
            if inline and inline.get("data"):
                audio = inline
                break
        if audio:
            break
    if not audio:
        reason = (response.get("candidates") or [{}])[0].get("finishReason", "keine Audiodaten")
        raise ApiError(f"Antwort ohne Audio ({reason})")
    mime = audio.get("mimeType") or audio.get("mime_type") or ""
    rate_match = re.search(r"rate=(\d+)", mime)
    rate = int(rate_match.group(1)) if rate_match else 24000
    pcm = base64.b64decode(audio["data"])
    if pcm[:4] == b"RIFF":  # 3.8 liefert WAV mit Header
        with tempfile.NamedTemporaryFile(suffix=".wav") as tmp:
            tmp.write(pcm)
            tmp.flush()
            pcm, rate = read_wav(Path(tmp.name))
    meta = response.get("usageMetadata", {})
    usage = Usage(tts_in=meta.get("promptTokenCount", 0), tts_out=meta.get("candidatesTokenCount", 0))
    return pcm, rate, usage


def batch_key(item: "Item") -> str:
    return f"{item.language}|{item.file}"


BATCH_DONE_STATES = {
    "BATCH_STATE_SUCCEEDED", "BATCH_STATE_FAILED", "BATCH_STATE_CANCELLED", "BATCH_STATE_EXPIRED",
    "JOB_STATE_SUCCEEDED", "JOB_STATE_FAILED", "JOB_STATE_CANCELLED", "JOB_STATE_EXPIRED",
}


def batch_state(batch: dict) -> str:
    return (batch.get("metadata") or {}).get("state") or batch.get("state") or ""


def inlined_responses(batch: dict) -> list[dict]:
    """Ergebnisliste eines fertigen Batches, egal unter welchem Pfad die API sie ablegt."""
    def find(node):
        if isinstance(node, dict):
            value = node.get("inlinedResponses")
            if isinstance(value, list):
                return value
            if isinstance(value, dict):
                return find(value)
            for child in node.values():
                found = find(child)
                if found is not None:
                    return found
        return None
    return find(batch.get("response") or batch) or []


class GeminiBackend:
    name = "gemini"
    can_verify = True

    def __init__(self, config: dict, key: str):
        self.config = config
        self._key = key
        self._lock = threading.Lock()
        self._next_request = 0.0
        self._interval = 60.0 / max(1, int(config.get("requests_per_minute", 60)))

    # -- HTTP --------------------------------------------------------------

    def _pace(self) -> None:
        with self._lock:
            now = time.monotonic()
            wait = self._next_request - now
            self._next_request = max(now, self._next_request) + self._interval
        if wait > 0:
            time.sleep(wait)

    def _request(self, method: str, url: str, payload: dict | None = None, timeout: int = 120) -> dict:
        data = json.dumps(payload).encode() if payload is not None else None
        for attempt in range(7):
            self._pace()
            request = urllib.request.Request(url, data=data, method=method)
            request.add_header("x-goog-api-key", self._key)
            if data is not None:
                request.add_header("Content-Type", "application/json")
            try:
                with urllib.request.urlopen(request, timeout=timeout) as response:
                    return json.load(response)
            except urllib.error.HTTPError as error:
                body = error.read().decode("utf-8", errors="replace")[:600]
                lowered = body.lower()
                if error.code == 402 and attempt < 3:
                    # Kurz nach dem Aufladen meldet Google gelegentlich noch 402.
                    time.sleep(20 * (attempt + 1))
                    continue
                if error.code == 402:
                    raise QuotaExhausted(
                        "Guthaben leer — in Google AI Studio (https://ai.studio/projects) "
                        "Guthaben aufladen bzw. das AI-Pro-Guthaben einlösen"
                    )
                if error.code == 429 and ("perday" in lowered or "per day" in lowered or "free_tier" in lowered):
                    raise QuotaExhausted(f"Tageskontingent erschöpft: {body}")
                if error.code in (429, 500, 502, 503, 504) and attempt < 6:
                    time.sleep(min(60, 2 ** attempt + random.random()))
                    continue
                raise ApiError(f"HTTP {error.code}: {body}")
            except (urllib.error.URLError, TimeoutError, ConnectionError) as error:
                if attempt < 6:
                    time.sleep(min(60, 2 ** attempt + random.random()))
                    continue
                raise ApiError(f"Netzwerk: {error}")
        raise ApiError("zu viele Versuche")

    # -- TTS ---------------------------------------------------------------

    def tts_request(self, spoken: str, language: str, voice: str | None = None) -> dict:
        """Anfrage im Format von Gemini 3.8 TTS: `text` wird wörtlich gelesen, Ton/Tempo über den Stil."""
        settings = voice_settings(self.config, language)
        part = {"text": spoken}
        if settings.get("style"):
            part["speechMetadata"] = {"style": settings["style"]}
        return {
            "contents": [{"role": "user", "parts": [part]}],
            "generationConfig": {
                "responseModalities": ["AUDIO"],
                "speechConfig": {"voiceConfig": {"voice": voice or settings["voice"]}},
            },
        }

    def synthesize(self, spoken: str, language: str, voice: str | None = None) -> tuple[bytes, int, Usage]:
        url = f"{API_BASE}/models/{self.config['tts_model']}:generateContent"
        response = self._request("POST", url, self.tts_request(spoken, language, voice))
        return audio_from_response(response)

    # -- Batch (eigenes Kontingent, halber Preis) ---------------------------

    def create_batch(self, items: list["Item"], display_name: str) -> str:
        requests = [
            {"request": self.tts_request(item.spoken, item.language), "metadata": {"key": batch_key(item)}}
            for item in items
        ]
        body = {"batch": {"displayName": display_name, "inputConfig": {"requests": {"requests": requests}}}}
        url = f"{API_BASE}/models/{self.config['tts_model']}:batchGenerateContent"
        response = self._request("POST", url, body)
        return response["name"]

    def get_batch(self, name: str) -> dict:
        return self._request("GET", f"{API_BASE}/{name}", timeout=600)

    # -- Prüfung -----------------------------------------------------------

    def transcribe(self, pcm: bytes, rate: int, language: str) -> tuple[str, Usage]:
        language_name = {"fr": "French", "de": "German"}.get(language[:2], language)
        payload = {
            "contents": [{
                "role": "user",
                "parts": [
                    {"inlineData": {"mimeType": "audio/wav", "data": base64.b64encode(wav_bytes(pcm, rate)).decode()}},
                    {"text": f"Transcribe exactly what is spoken in this {language_name} audio. "
                             "Write numbers out in words, exactly as spoken. "
                             "Reply with the transcript only — no quotes, no translation, no comments."},
                ],
            }],
            "generationConfig": {"temperature": 0},
        }
        url = f"{API_BASE}/models/{self.config['verify_model']}:generateContent"
        response = self._request("POST", url, payload)
        texts = [
            part.get("text", "")
            for candidate in response.get("candidates", [])
            for part in candidate.get("content", {}).get("parts", [])
        ]
        meta = response.get("usageMetadata", {})
        usage = Usage(verify_in=meta.get("promptTokenCount", 0), verify_out=meta.get("candidatesTokenCount", 0))
        return " ".join(t for t in texts if t).strip(), usage

    def judge(self, pcm: bytes, rate: int, language: str, expected: str) -> tuple[bool, str, Usage]:
        """Ist der Clip eine korrekte Lesung von `expected`? Für Texte mit Ziffern,
        Uhrzeiten oder Prozenten, die ein Transkript nicht 1:1 wiedergibt."""
        language_name = {"fr": "French", "de": "German"}.get(language[:2], language)
        payload = {
            "contents": [{
                "role": "user",
                "parts": [
                    {"inlineData": {"mimeType": "audio/wav", "data": base64.b64encode(wav_bytes(pcm, rate)).decode()}},
                    {"text": f"Expected {language_name} text: «{expected}»\n"
                             f"Is the audio a correct and complete {language_name} reading of exactly this text? "
                             "Numbers, times and percentages may be spoken as words. "
                             "Answer with one line: YES — or NO: <what is actually said>."},
                ],
            }],
            "generationConfig": {"temperature": 0},
        }
        url = f"{API_BASE}/models/{self.config['verify_model']}:generateContent"
        response = self._request("POST", url, payload)
        answer = " ".join(
            part.get("text", "")
            for candidate in response.get("candidates", [])
            for part in candidate.get("content", {}).get("parts", [])
        ).strip()
        meta = response.get("usageMetadata", {})
        usage = Usage(verify_in=meta.get("promptTokenCount", 0), verify_out=meta.get("candidatesTokenCount", 0))
        return answer.upper().startswith("YES"), answer, usage

    # -- Übersicht ---------------------------------------------------------

    def list_models(self) -> list[dict]:
        models, token = [], None
        while True:
            url = f"{API_BASE}/models?pageSize=1000" + (f"&pageToken={token}" if token else "")
            response = self._request("GET", url)
            models += response.get("models", [])
            token = response.get("nextPageToken")
            if not token:
                return models

    def list_voices(self, language: str | None) -> list[dict] | None:
        """Stimmenbibliothek, falls die API sie anbietet (sonst None)."""
        voices, token = [], None
        while True:
            query = "page_size=1000" + (f"&language_code={language}" if language else "")
            if token:
                query += f"&page_token={token}"
            try:
                response = self._request("GET", f"{API_BASE}/voices?{query}")
            except ApiError:
                return None if not voices else voices
            voices += response.get("voices", [])
            token = response.get("nextPageToken") or response.get("next_page_token")
            if not token:
                return voices


class SayBackend:
    """Nur zum Testen: macOS-Stimme, kostenlos und offline. Nie committen!"""

    name = "say"
    can_verify = False

    def __init__(self, config: dict):
        self.config = config

    def synthesize(self, spoken: str, language: str, voice: str | None = None) -> tuple[bytes, int, Usage]:
        say_voice = voice or voice_settings(self.config, language).get("say_voice")
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "say.wav"
            command = ["say", "-o", str(out), "--file-format=WAVE", "--data-format=LEI16@24000"]
            if say_voice:
                command += ["-v", say_voice]
            subprocess.run(command + ["--", spoken], check=True, capture_output=True)
            pcm, rate = read_wav(out)
        return pcm, rate, Usage()

    def transcribe(self, pcm: bytes, rate: int, language: str) -> tuple[str, Usage]:
        raise NotImplementedError


# ---------------------------------------------------------------------------
# Planung
# ---------------------------------------------------------------------------


@dataclass
class Item:
    language: str
    text: str
    source: str
    spoken: str = ""
    file: str = ""
    fingerprint: str = ""
    action: str = ""   # keep | generate | skip
    reason: str = ""
    rewritten: bool = False


@dataclass
class Plan:
    items: list[Item] = field(default_factory=list)

    def by_action(self, action: str) -> list[Item]:
        return [item for item in self.items if item.action == action]


def build_plan(catalog: dict, state: dict, config: dict, overrides: dict, backend: str,
               languages: set[str] | None = None, retry_failed: bool = False,
               force: bool = False) -> Plan:
    plan = Plan()
    for language, entries in sorted(catalog["languages"].items()):
        if languages and language not in languages:
            continue
        language_overrides = overrides.get(language, {})
        language_state = state.get(language, {})
        for entry in entries:
            text, source = entry["text"], entry.get("source", "")
            item = Item(language=language, text=text, source=source, file=clip_path(language, text))
            override = language_overrides.get(text)
            item.spoken = override if isinstance(override, str) else spoken_form(text, language)
            item.rewritten = item.spoken != text
            if override is False:
                item.action, item.reason = "skip", "in overrides.json ausgeschlossen"
            elif not item.spoken:
                item.action, item.reason = "skip", "nichts Sprechbares"
            elif override is None and (suspicion := language_suspicion(text, language)):
                item.action, item.reason = "skip", f"Sprache? {suspicion}"
            else:
                item.fingerprint = fingerprint(config, language, item.spoken, backend)
                previous = language_state.get(text, {})
                same = previous.get("fingerprint") == item.fingerprint and not force
                file_ok = (AUDIO_DIR / item.file).exists()
                if same and previous.get("status") == "ok" and file_ok:
                    item.action = "keep"
                elif same and previous.get("status") == "failed" and override is True:
                    item.action, item.reason = "accept", "in overrides.json freigegeben"
                elif same and previous.get("status") == "failed" and not retry_failed:
                    item.action, item.reason = "skip", f"Prüfung fehlgeschlagen: {previous.get('reason', '')}"
                else:
                    item.action = "generate"
            plan.items.append(item)
    return plan


def estimate(items: list[Item], config: dict, verify: bool, batch: bool = False) -> tuple[float, float]:
    """Geschätzte Audiodauer (s) und Kosten ($) für die zu erzeugenden Texte."""
    tts = price_for(config)
    verify_price = config["pricing"]["verify"]
    seconds = cost = 0.0
    for item in items:
        prompt_chars = len(voice_settings(config, item.language).get("style", "")) + len(item.spoken)
        clip_seconds = 0.4 + len(item.spoken) / 12.0
        seconds += clip_seconds
        factor = BATCH_PRICE_FACTOR if batch else 1.0
        cost += factor * (prompt_chars / 3.5) * tts["text_in"] / 1e6
        cost += factor * clip_seconds * AUDIO_TOKENS_PER_SECOND * tts["audio_out"] / 1e6
        if verify:
            cost += (clip_seconds * VERIFY_AUDIO_TOKENS_PER_SECOND + 60) * verify_price["audio_in"] / 1e6
            cost += (len(item.spoken) / 3.5) * verify_price["text_out"] / 1e6
    return seconds, cost


# ---------------------------------------------------------------------------
# Erzeugen
# ---------------------------------------------------------------------------


class Runner:
    def __init__(self, backend, config: dict, state: dict, verify: bool, max_usd: float):
        self.backend = backend
        self.config = config
        self.state = state
        self.verify = verify and backend is not None and backend.can_verify
        self.max_usd = max_usd
        self.usage = Usage()
        self.lock = threading.Lock()
        self.stop = threading.Event()
        self.stop_reason = ""
        self.done = 0
        self.failed: list[tuple[Item, str]] = []
        self.errors: list[tuple[Item, str]] = []
        self._last_save = time.monotonic()

    def spent(self) -> float:
        return self.usage.cost(self.config)

    def _record(self, item: Item, entry: dict) -> None:
        with self.lock:
            previous = self.state.get(item.language, {}).get(item.text, {})
            if previous.get("status") == "failed" and entry["status"] == "ok" and previous.get("file"):
                (SPEECH_DIR / previous["file"]).unlink(missing_ok=True)
            self.state.setdefault(item.language, {})[item.text] = entry
            self.done += 1
            if time.monotonic() - self._last_save > 15:
                write_json(STATE_PATH, self.state)
                self._last_save = time.monotonic()

    def _add_usage(self, usage: Usage) -> None:
        with self.lock:
            self.usage.add(usage)
            if self.spent() >= self.max_usd and not self.stop.is_set():
                self.stop_reason = f"Kostengrenze {self.max_usd:.2f} $ erreicht"
                self.stop.set()

    def _check(self, item: Item, raw: bytes, rate: int) -> tuple[bytes, str, str, float | None]:
        """Stille kappen, Dauer prüfen, zurück in Text schreiben lassen und vergleichen."""
        threshold = float(self.config.get("verify_threshold", 0.8))
        pcm = trim_silence(raw, rate)
        problem = duration_problem(pcm_duration(pcm, rate), item.spoken) or ""
        transcript, score = "", None
        if not problem and self.verify:
            transcript, usage = self.backend.transcribe(pcm, rate, item.language)
            self._add_usage(usage)
            score = similarity(transcript, item.spoken)
            if score < threshold and re.search(r"\d", item.spoken):
                # Ziffern: „25“ wird korrekt „vingt-cinq“ gesprochen — Modell urteilt.
                ok, answer, usage = self.backend.judge(pcm, rate, item.language, item.spoken)
                self._add_usage(usage)
                if ok:
                    score = 1.0
                else:
                    transcript = answer
            if score < threshold:
                problem = f"Transkript weicht ab ({score:.2f}): „{transcript}“"
        return pcm, problem, transcript, score

    def _store(self, item: Item, pcm: bytes, rate: int, problem: str, transcript: str, score: float | None) -> None:
        entry = {
            "status": "ok",
            "file": item.file,
            "spoken": item.spoken,
            "fingerprint": item.fingerprint,
            "backend": self.backend.name,
            "voice": self._voice_name(item.language),
            "duration": round(pcm_duration(pcm, rate), 2),
            "source": item.source,
            "updated": dt.date.today().isoformat(),
        }
        if score is not None:
            entry["verify"] = round(score, 3)
            entry["transcript"] = transcript
        if problem:
            # Zum Anhören beiseitelegen, nicht in die App.
            review_target = REVIEW_DIR / item.file
            encode_aac(pcm, rate, review_target, int(self.config.get("bitrate", 32000)))
            entry.update(status="failed", reason=problem, file=str(review_target.relative_to(SPEECH_DIR)))
            (AUDIO_DIR / item.file).unlink(missing_ok=True)
            with self.lock:
                self.failed.append((item, problem))
        else:
            encode_aac(pcm, rate, AUDIO_DIR / item.file, int(self.config.get("bitrate", 32000)))
        self._record(item, entry)

    def _guard(self, item: Item, work) -> bool:
        """Führt work() aus; Fehler werden gesammelt, Kontingent-Ende stoppt den Lauf."""
        try:
            work()
            return True
        except QuotaExhausted as error:
            self.stop_reason = str(error)
            self.stop.set()
        except (ApiError, subprocess.CalledProcessError, ValueError) as error:
            with self.lock:
                self.errors.append((item, str(error)))
        return False

    def process(self, item: Item) -> None:
        """Einzeln (synchron): erzeugen, prüfen, bei Problemen einmal neu."""
        if self.stop.is_set():
            return

        def work():
            attempts = int(self.config.get("attempts", 2))
            pcm, rate, problem, transcript, score = b"", 24000, "", "", None
            for _ in range(attempts):
                raw, rate, usage = self.backend.synthesize(item.spoken, item.language)
                self._add_usage(usage)
                pcm, problem, transcript, score = self._check(item, raw, rate)
                if not problem or self.stop.is_set():
                    break
            self._store(item, pcm, rate, problem, transcript, score)

        self._guard(item, work)

    # -- Batch -------------------------------------------------------------

    def run_batches(self, items: list[Item], workers: int) -> None:
        """Erzeugen über die Batch-API (eigenes Kontingent statt 100 Anfragen/Tag,
        halber Preis). Laufende Aufträge stehen in batches.json — ein abgebrochener
        Lauf holt sie beim nächsten Mal ab. Prüfungsfehler gehen in eine zweite Runde."""
        size = int(self.config.get("batch_size", 200))
        parallel = int(self.config.get("batch_parallel", 4))
        attempts = int(self.config.get("attempts", 2))
        by_key = {batch_key(item): item for item in items}
        jobs: dict[str, dict] = load_json(BATCHES_PATH, {})
        # Texte, die schon in einem laufenden Auftrag stecken, nicht doppelt schicken.
        queued = {key for job in jobs.values() for key in job["keys"]}
        rounds = [[item for item in items if batch_key(item) not in queued]]
        attempt_of = {key: job.get("attempt", 1) for job in jobs.values() for key in job["keys"]}

        def save_jobs():
            write_json(BATCHES_PATH, jobs)

        started = time.monotonic()
        round_index = 0
        while not self.stop.is_set():
            pending = rounds[round_index] if round_index < len(rounds) else []
            chunks = [pending[i:i + size] for i in range(0, len(pending), size)]
            retry: list[Item] = []
            while (chunks or jobs) and not self.stop.is_set():
                # Neue Aufträge abschicken, solange Platz ist.
                while chunks and len(jobs) < parallel and not self.stop.is_set():
                    chunk = chunks[0]
                    try:
                        name = self.backend.create_batch(chunk, f"frenchapp-{dt.date.today().isoformat()}")
                    except ApiError as error:
                        if "429" in str(error) and jobs:
                            break  # Warteschlange voll — erst laufende abholen
                        self.stop_reason = f"Batch nicht angenommen: {error}"
                        self.stop.set()
                        break
                    attempt = round_index + 1
                    jobs[name] = {"keys": [batch_key(item) for item in chunk], "attempt": attempt}
                    for item in chunk:
                        attempt_of[batch_key(item)] = attempt
                    save_jobs()
                    chunks.pop(0)
                    print(f"  Batch {name.split('/')[-1][:10]}… mit {len(chunk)} Texten abgeschickt", flush=True)
                # Fertige Aufträge abholen.
                finished_any = False
                for name in list(jobs):
                    batch = self.backend.get_batch(name)
                    state = batch_state(batch)
                    if state not in BATCH_DONE_STATES and not batch.get("done"):
                        continue
                    finished_any = True
                    keys = jobs[name]["keys"]
                    if state.endswith("SUCCEEDED") or batch.get("done") and not batch.get("error"):
                        retry += self._collect_batch(batch, keys, by_key, attempt_of, attempts, workers)
                    else:
                        print(f"  Batch {name} endete mit {state or batch.get('error')}", flush=True)
                        retry += [by_key[key] for key in keys if key in by_key]
                    del jobs[name]
                    save_jobs()
                    elapsed = (time.monotonic() - started) / 60
                    print(f"  … {self.done} fertig · {self.spent():.2f} $ · {elapsed:.0f} min", flush=True)
                if (chunks or jobs) and not finished_any and not self.stop.is_set():
                    time.sleep(30)
            write_json(STATE_PATH, self.state)
            # Zweite Runde für Clips, die die Prüfung nicht bestanden haben.
            retry = [item for item in retry if attempt_of.get(batch_key(item), 1) < attempts]
            if not retry or self.stop.is_set():
                break
            print(f"  Zweiter Versuch für {len(retry)} Clips …", flush=True)
            rounds.append(retry)
            round_index += 1

    def _collect_batch(self, batch: dict, keys: list[str], by_key: dict, attempt_of: dict,
                       attempts: int, workers: int) -> list[Item]:
        """Wertet die Antworten eines fertigen Batches aus; gibt Texte für eine neue Runde zurück."""
        responses = inlined_responses(batch)
        retry: list[Item] = []
        lock = threading.Lock()

        def handle(index_and_key):
            index, key = index_and_key
            item = by_key.get(key)
            if item is None:
                return  # aus einem früheren Lauf, Text gibt es nicht mehr
            entry = responses[index] if index < len(responses) else {}
            meta_key = (entry.get("metadata") or {}).get("key")
            if meta_key and meta_key != key:  # Reihenfolge laut Doku gleich — sonst per Schlüssel suchen
                entry = next((r for r in responses if (r.get("metadata") or {}).get("key") == key), {})
            final = attempt_of.get(key, 1) >= attempts

            def work():
                if "response" not in entry:
                    raise ApiError(f"Batch-Antwort fehlt: {entry.get('error') or 'leer'}")
                raw, rate, usage = audio_from_response(entry["response"])
                usage.tts_in = int(usage.tts_in * BATCH_PRICE_FACTOR)
                usage.tts_out = int(usage.tts_out * BATCH_PRICE_FACTOR)
                self._add_usage(usage)
                pcm, problem, transcript, score = self._check(item, raw, rate)
                if problem and not final:
                    with lock:
                        retry.append(item)
                    return
                self._store(item, pcm, rate, problem, transcript, score)

            if not self._guard(item, work) and not final and not self.stop.is_set():
                with lock:
                    retry.append(item)

        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
            list(pool.map(handle, list(enumerate(keys))))
        return retry

    def _voice_name(self, language: str) -> str:
        settings = voice_settings(self.config, language)
        return settings["voice"] if self.backend.name == "gemini" else settings.get("say_voice", "say")

    def run(self, items: list[Item], workers: int) -> None:
        total = len(items)
        started = time.monotonic()
        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
            futures = [pool.submit(self.process, item) for item in items]
            try:
                for count, _ in enumerate(concurrent.futures.as_completed(futures), 1):
                    if count % 10 == 0 or count == total:
                        elapsed = time.monotonic() - started
                        print(f"  {count}/{total} · {self.spent():.2f} $ · {elapsed / 60:.1f} min", flush=True)
            except KeyboardInterrupt:
                self.stop_reason = "abgebrochen (Strg+C) — beim nächsten Lauf geht es hier weiter"
                self.stop.set()
                for future in futures:
                    future.cancel()
                raise
            finally:
                write_json(STATE_PATH, self.state)


# ---------------------------------------------------------------------------
# Index, Aufräumen, Bericht
# ---------------------------------------------------------------------------


def apply_plan_to_state(plan: Plan, state: dict) -> None:
    """Überspringen-Entscheidungen und Freigaben im Stand festhalten."""
    for item in plan.items:
        language_state = state.setdefault(item.language, {})
        if item.action == "skip":
            previous = language_state.get(item.text, {})
            if previous.get("status") == "failed":
                continue  # bleibt „failed“ mit Grund und Review-Datei
            language_state[item.text] = {"status": "skipped", "reason": item.reason, "source": item.source}
        elif item.action == "accept":
            entry = language_state[item.text]
            review_file = SPEECH_DIR / entry["file"]
            target = AUDIO_DIR / item.file
            if review_file.exists():
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.move(str(review_file), target)
            entry.update(status="ok", file=item.file, accepted=True)
            entry.pop("reason", None)


def prune(plan: Plan, state: dict, languages: set[str]) -> list[str]:
    """Löscht Aufnahmen und Stand zu Texten, die es nicht mehr gibt."""
    removed = []
    for language in languages:
        wanted = {item.text for item in plan.items if item.language == language}
        language_state = state.get(language, {})
        for text in list(language_state):
            if text not in wanted:
                entry = language_state.pop(text)
                removed.append(f"{language}: {text}")
                if entry.get("status") == "failed" and entry.get("file"):
                    (SPEECH_DIR / entry["file"]).unlink(missing_ok=True)
        referenced = {entry["file"] for entry in language_state.values() if entry.get("status") == "ok"}
        folder = AUDIO_DIR / language[:2]
        if folder.exists():
            for clip in folder.glob("*.m4a"):
                if f"{language[:2]}/{clip.name}" not in referenced:
                    clip.unlink()
    return removed


def build_index(state: dict) -> dict:
    index = {"version": 1, "clips": {}, "skipped": {}}
    for language, entries in sorted(state.items()):
        clips, skipped = {}, []
        for text, entry in entries.items():
            if entry.get("status") == "ok" and (AUDIO_DIR / entry["file"]).exists():
                clips[text] = entry["file"]
            elif entry.get("status") in ("skipped", "failed"):
                skipped.append(text)
        index["clips"][language] = dict(sorted(clips.items()))
        index["skipped"][language] = sorted(skipped)
    return index


def print_report(plan: Plan, state: dict, config: dict, verify: bool, details: bool) -> None:
    print("\nÜbersicht")
    languages = sorted({item.language for item in plan.items})
    for language in languages:
        items = [item for item in plan.items if item.language == language]
        counts = {action: sum(1 for item in items if item.action == action)
                  for action in ("keep", "generate", "accept", "skip")}
        print(f"  {language}: {len(items)} Texte · {counts['keep']} vertont · "
              f"{counts['generate']} zu erzeugen · {counts['skip']} ohne Aufnahme")
    todo = plan.by_action("generate")
    if todo:
        seconds, cost = estimate(todo, config, verify)
        print(f"  Zu erzeugen: {len(todo)} Clips, ~{seconds / 60:.0f} min Audio, geschätzt ~{cost:.2f} $")

    skipped = plan.by_action("skip")
    if skipped:
        print(f"\nOhne Aufnahme ({len(skipped)}) — liest die iOS-Stimme. Ändern in tools/speech/overrides.json:")
        for item in skipped[: None if details else 15]:
            print(f"  [{item.language}] {item.text!r} — {item.reason} ({item.source})")
        if not details and len(skipped) > 15:
            print(f"  … und {len(skipped) - 15} weitere (--report zeigt alle)")

    if details:
        rewritten = [item for item in plan.items if item.rewritten and item.action != "skip"]
        print(f"\nUmgeschriebene Sprechformen ({len(rewritten)}) — bitte gegenlesen:")
        for item in rewritten:
            print(f"  [{item.language}] {item.text!r} → {item.spoken!r}")
        say_clips = [text for entries in state.values() for text, entry in entries.items()
                     if entry.get("backend") == "say" and entry.get("status") == "ok"]
        if say_clips:
            print(f"\nACHTUNG: {len(say_clips)} Test-Clips mit macOS-Stimme (say) — nicht committen!")


# ---------------------------------------------------------------------------
# Hörproben
# ---------------------------------------------------------------------------


def make_samples(backend: GeminiBackend, config: dict, voices: list[str] | None, languages: list[str]) -> None:
    SAMPLES_DIR.mkdir(parents=True, exist_ok=True)
    usage = Usage()
    lines = []
    for language in languages:
        texts = config["sample_texts"][language]
        lines.append(f"{language}:")
        lines += [f"  {n}. {text}" for n, text in enumerate(texts, 1)]
        for voice in voices or config["sample_voices"][language]:
            target = SAMPLES_DIR / f"{language[:2]}_{voice}.m4a"
            if target.exists():
                print(f"  {target} (schon vorhanden)")
                continue
            parts, rate = [], 24000
            try:
                for text in texts:
                    pcm, rate, part_usage = backend.synthesize(spoken_form(text, language), language, voice=voice)
                    usage.add(part_usage)
                    parts += [trim_silence(pcm, rate), silence(rate, 0.8)]
            except QuotaExhausted:
                raise
            except ApiError as error:
                print(f"  {language} {voice}: Fehler — {error}")
                continue
            encode_aac(b"".join(parts), rate, target, int(config.get("bitrate", 32000)))
            print(f"  {target}")
    (SAMPLES_DIR / "LIESMICH.txt").write_text(
        "Hörproben — je Stimme eine Datei mit diesen Texten:\n\n" + "\n".join(lines) + "\n\n"
        "Gefällt eine Stimme: in tools/speech/voices.json unter languages → <Sprache> → voice eintragen.\n",
        encoding="utf-8",
    )
    print(f"\nKosten der Hörproben: ~{usage.cost(config):.2f} $ · Ordner: {SAMPLES_DIR}")


# ---------------------------------------------------------------------------
# Hauptprogramm
# ---------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--catalog", type=Path, default=CATALOG_PATH, help="Katalog-Export der App (JSON)")
    parser.add_argument("--backend", choices=["gemini", "say"], default="gemini",
                        help="say = macOS-Stimme, nur zum Testen (nie committen)")
    parser.add_argument("--dry-run", action="store_true", help="nur planen und Kosten schätzen")
    parser.add_argument("--report", action="store_true", help="ausführlicher Bericht, nichts erzeugen")
    parser.add_argument("--samples", action="store_true", help="Hörproben mehrerer Stimmen erzeugen")
    parser.add_argument("--voices", help="Stimmen für --samples, kommagetrennt (sonst sample_voices)")
    parser.add_argument("--list-models", action="store_true", help="verfügbare Modelle anzeigen")
    parser.add_argument("--list-voices", action="store_true", help="Stimmenbibliothek anzeigen")
    parser.add_argument("--language", action="append", help="nur diese Sprache (fr-FR/de-DE), mehrfach möglich")
    parser.add_argument("--limit", type=int, help="höchstens so viele Clips pro Sprache erzeugen (Test)")
    parser.add_argument("--max-usd", type=float, default=None, help="harte Kostengrenze in $")
    parser.add_argument("--workers", type=int, default=4)
    parser.add_argument("--batch", action="store_true",
                        help="über die Batch-API (Standard ab 50 Clips: eigenes Kontingent, halber Preis)")
    parser.add_argument("--sync", action="store_true", help="einzeln statt per Batch (max. 100 Anfragen/Tag)")
    parser.add_argument("--no-verify", action="store_true", help="Clips nicht zurück in Text schreiben lassen")
    parser.add_argument("--retry-failed", action="store_true", help="fehlgeschlagene Prüfungen neu versuchen")
    parser.add_argument("--force", action="store_true", help="alles neu erzeugen")
    parser.add_argument("--force-prune", action="store_true", help="Aufräumen auch bei stark geschrumpftem Katalog")
    parser.add_argument("--yes", action="store_true", help="ohne Rückfrage starten")
    args = parser.parse_args(argv)

    config = load_json(CONFIG_PATH, None)
    if config is None:
        raise SystemExit(f"{CONFIG_PATH} fehlt")

    if args.list_models:
        backend = gemini_backend(config)
        for model in backend.list_models():
            name = model.get("name", "").removeprefix("models/")
            methods = ",".join(model.get("supportedGenerationMethods", []))
            marker = "  ← TTS" if "tts" in name else ""
            print(f"{name:45} {methods}{marker}")
        return 0

    if args.list_voices:
        backend = gemini_backend(config)
        for language in args.language or sorted(config["languages"]):
            voices = backend.list_voices(language)
            if voices is None:
                print(f"{language}: keine Stimmenliste über die API — Standardstimmen siehe sample_voices")
                continue
            print(f"{language}: {len(voices)} Stimmen")
            for voice in voices:
                print("  " + json.dumps(voice, ensure_ascii=False))
        return 0

    if args.samples:
        voices = [v.strip() for v in args.voices.split(",")] if args.voices else None
        try:
            make_samples(gemini_backend(config), config, voices, args.language or sorted(config["languages"]))
        except QuotaExhausted as error:
            print(f"\nAbgebrochen: {error}\nFertige Hörproben bleiben; der nächste Lauf macht weiter.")
            return 1
        return 0

    if not args.catalog.exists():
        raise SystemExit(f"Katalog fehlt: {args.catalog} — tools/vertonen.sh exportiert ihn aus der App")
    catalog = load_json(args.catalog, None)
    state = load_json(STATE_PATH, {})
    overrides = load_json(OVERRIDES_PATH, {})
    languages = set(args.language) if args.language else None
    verify = not args.no_verify and args.backend == "gemini"

    plan = build_plan(catalog, state, config, overrides, args.backend, languages,
                      retry_failed=args.retry_failed, force=args.force)
    print_report(plan, state, config, verify, details=args.report)
    if args.dry_run or args.report:
        return 0

    todo = plan.by_action("generate")
    partial = bool(args.limit or languages)
    if args.limit:  # pro Sprache, damit ein Probelauf beide Sprachen abdeckt
        counts: dict[str, int] = {}
        limited = []
        for item in todo:
            counts[item.language] = counts.get(item.language, 0) + 1
            if counts[item.language] <= args.limit:
                limited.append(item)
        todo = limited
    max_usd = args.max_usd if args.max_usd is not None else float(config.get("default_max_usd", 5))
    pending_batches = load_json(BATCHES_PATH, {}) if args.backend == "gemini" else {}
    use_batch = args.backend == "gemini" and not args.sync and (args.batch or len(todo) > 50 or bool(pending_batches))
    # Key vor der Rückfrage prüfen — nicht erst nach dem „ja“.
    if args.backend == "gemini":
        backend = gemini_backend(config) if (todo or pending_batches) else None
    else:
        backend = SayBackend(config)
    if pending_batches:
        print(f"\n{len(pending_batches)} laufende Batch-Aufträge aus einem früheren Lauf werden abgeholt.")
    if args.backend == "gemini" and todo:
        _, cost = estimate(todo, config, verify, batch=use_batch)
        if cost > max_usd:
            raise SystemExit(f"Geschätzt {cost:.2f} $ > Grenze {max_usd:.2f} $ — mit --max-usd anheben")
        if not args.yes and sys.stdin.isatty():
            answer = input(f"{len(todo)} Clips erzeugen (geschätzt ~{cost:.2f} $, Grenze {max_usd:.2f} $)? [j/N] ")
            if answer.strip().lower() not in ("j", "ja", "y", "yes"):
                print("Abgebrochen.")
                return 1

    apply_plan_to_state(plan, state)
    runner = Runner(backend, config, state, verify, max_usd)
    if todo or pending_batches:
        mode = "per Batch (kann Minuten bis Stunden dauern; Strg+C ist sicher)" if use_batch else "einzeln"
        print(f"\nErzeuge {len(todo)} Clips mit {backend.name}, {mode} …", flush=True)
        try:
            if use_batch:
                runner.run_batches(todo, max(1, args.workers))
            else:
                runner.run(todo, max(1, args.workers))
        except KeyboardInterrupt:
            runner.stop_reason = "abgebrochen (Strg+C) — der nächste Lauf holt laufende Batches ab"
            runner.stop.set()
            write_json(STATE_PATH, state)

    removed: list[str] = []
    if not partial and not runner.stop.is_set():
        processed = {item.language for item in plan.items}
        shrunk = [
            language for language in processed
            if len(state.get(language, {})) > 50
            and sum(1 for item in plan.items if item.language == language) < 0.5 * len(state.get(language, {}))
        ]
        if shrunk and not args.force_prune:
            print(f"\nNicht aufgeräumt: Katalog für {', '.join(shrunk)} ist um mehr als die Hälfte "
                  "geschrumpft — Export prüfen oder --force-prune")
        else:
            removed = prune(plan, state, processed)

    write_json(STATE_PATH, state)
    write_json(INDEX_PATH, build_index(state))

    print("\nErgebnis")
    print(f"  neu erzeugt: {runner.done - len(runner.failed)} · Prüfung fehlgeschlagen: {len(runner.failed)} · "
          f"Fehler: {len(runner.errors)} · entfernt: {len(removed)} · Kosten: {runner.spent():.2f} $")
    for item, problem in runner.failed:
        print(f"  ANHÖREN [{item.language}] {item.text!r}: {problem} → tools/speech/review/{item.file}")
    for item, error in runner.errors[:20]:
        print(f"  FEHLER [{item.language}] {item.text!r}: {error}")
    if runner.stop_reason:
        print(f"  Gestoppt: {runner.stop_reason}")
    if runner.failed:
        print("  Klingt ein beiseitegelegter Clip doch richtig: in overrides.json den Text mit true freigeben.")
    if args.backend == "say":
        print("  ACHTUNG: Test-Clips mit macOS-Stimme — vor dem Commit mit git checkout/clean entfernen.")
    return 1 if runner.errors or runner.stop_reason else 0


if __name__ == "__main__":
    sys.exit(main())
