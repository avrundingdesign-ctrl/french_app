# Natürliche Stimme (KI-Aufnahmen)

Die App liest Vokabeln, Sätze, Hörtexte und Prüfungs-Audio mit einer
natürlichen KI-Stimme vor. Die Aufnahmen werden **einmal** am Mac erzeugt
(Gemini TTS) und mit der App ausgeliefert. Zur Laufzeit gibt es **keine KI,
kein Netz, keine Kosten**, und es gehen keine Nutzerdaten an Dritte. Das passt
zur Entscheidung vom 2026-08-01 (KI nur on-device).

Fehlt zu einem Text eine Aufnahme, liest wie bisher die iOS-Stimme
(AVSpeechSynthesizer). Ohne Aufnahmen verhält sich die App also genau wie
früher. In den Einstellungen lässt sich jederzeit auf eine iOS-Stimme
umschalten.

## Einmalig einrichten

1. **Guthaben:** Das Google-AI-Pro-Abo enthält 10 $ Entwickler-Guthaben pro
   Monat. In [Google AI Studio](https://aistudio.google.com) die Abrechnung
   einrichten und das Guthaben einlösen. Ohne das gilt nur das Gratis-Kontingent,
   und das reicht für Sprachausgabe nicht (etwa 10 Anfragen am Tag). Meldet das
   Skript „Guthaben leer“ (HTTP 402), liegt auf dem Projekt noch kein Guthaben:
   unter https://ai.studio/projects aufladen bzw. zuordnen.
2. **API-Key** in AI Studio anlegen und kopieren, dann im Terminal:
   ```
   mkdir -p ~/.config/frenchapp && pbpaste > ~/.config/frenchapp/gemini.key && chmod 600 ~/.config/frenchapp/gemini.key
   ```
   Der Key bleibt auf dem Mac, nie im Repo und nie in der App. Alternativ
   geht auch die Umgebungsvariable `GEMINI_API_KEY`.
3. **Modelle prüfen:** `tools/vertonen.sh --list-models`. Die Namen von
   TTS- und Prüfmodell gehören in `tools/speech/voices.json` (`tts_model`,
   `verify_model`).
4. **Stimme aussuchen:**
   - Mit `tools/vertonen.sh --list-voices` siehst du die muttersprachliche Stimmenbibliothek, gefiltert mit `--language fr-FR`. Jede Stimme hat eine ID wie `fr-fr-advisor-1`, dazu Geschlecht, Tonlage und Beschreibung.
   - `tools/vertonen.sh --samples` erzeugt je Kandidat aus `sample_voices` eine Hörprobe in `~/Downloads/FrenchApp/stimmproben/` (Kosten: Cent-Bereich). Andere Stimmen gezielt: `--samples --voices fr-fr-advisor-6,Kore --language fr-FR`.
   - Die Favoriten kommen in `voices.json` unter `languages → fr-FR/de-DE → voice`.
   - **Wichtig:** Gemini 3.8 liest den Text wörtlich vor. Tempo und Ton steuert nur das Feld `style`, etwa „Calm, unhurried pace …“. Anweisungen im Text selbst würden mitgesprochen.

## Vertonen, wenn Texte fertig sind

```
tools/vertonen.sh --dry-run     # zählen, Kosten schätzen
tools/vertonen.sh               # erzeugen (fragt vor dem Start)
```

Das Skript erledigt alles:

1. Es exportiert aus der App, was sie vorlesen kann. Dafür baut es die App
   auf einem eigenen Simulator und führt `SpeechCatalogTests/testExportCatalog`
   aus. Simulator und Build-Ordner löscht es danach wieder. Läuft gerade ein
   anderer `xcodebuild`, wartet es (16 GB RAM).
2. Es vertont nur, was fehlt oder sich geändert hat. Ab 50 Clips geht das
   über Googles **Batch-API**. Einzelanfragen sind auf 100 pro Tag begrenzt
   (Stufe 1), Batches haben ein eigenes Kontingent und kosten die Hälfte.
   Ein Batch braucht Minuten bis Stunden. Das Skript wartet und holt die
   Ergebnisse ab. Bricht man mit Strg+C ab, holt der nächste Lauf die
   laufenden Aufträge ab (`tools/speech/batches.json`).
3. Jeder Clip wird geprüft:
   - Die Dauer muss zur Textlänge passen.
   - Gemini schreibt den Clip zurück in Text, der mit dem Original verglichen wird.
   - Bei einer Abweichung gibt es einen zweiten Versuch. Weicht auch der ab,
     kommt der Clip **nicht** in die App, sondern zum Anhören nach
     `tools/speech/review/`.
4. Es löscht Aufnahmen zu Texten, die es nicht mehr gibt.
5. Es schreibt `FrenchApp/Resources/Audio/index.json` und
   `tools/speech/state.json`.

Danach die Tests laufen lassen und committen: `Audio/` und `tools/speech/state.json`.

Kosten (Stand 2026-12, Gemini 3.8 Flash TTS): Alle ~4.100 Texte ergeben gut
2 Stunden Audio und kosten zusammen etwa 2 $ (per Batch die Hälfte, dazu
die Prüfung). Ab 2027 laut Google etwa das
Doppelte. Die Kostengrenze steht in `voices.json` (`default_max_usd`, 5 $),
für einen Lauf lässt sie sich mit `--max-usd 8` anheben. Ein Abbruch
(Strg+C, Kostengrenze, Kontingent) verliert nichts: Der nächste Lauf macht
dort weiter.

### Nützliche Optionen

| Option | Wirkung |
|---|---|
| `--report` | alle umgeschriebenen Sprechformen und Ausnahmen auflisten |
| `--language fr-FR` | nur eine Sprache |
| `--limit 20` | nur 20 Clips pro Sprache (zum Ausprobieren) |
| `--batch` / `--sync` | Batch-API erzwingen bzw. einzeln senden (max. 100/Tag) |
| `--retry-failed` | beiseitegelegte Clips neu versuchen |
| `--force` | alles neu erzeugen (nach einem Stimmwechsel geschieht das ohnehin automatisch) |
| `--no-verify` | ohne Rück-Transkription (billiger, weniger sicher) |
| `--skip-export` | letzten Katalog-Export wiederverwenden |
| `--backend say` | **nur Test:** macOS-Stimme, kostenlos. Ergebnis nie committen |

## Sprechform und Ausnahmen

Vokabeln enthalten Notation, die man so nicht vorliest. Der Schlüssel bleibt
der Originaltext, gesprochen wird eine bereinigte Fassung:

- `beau / belle` → „beau, belle“
- `allemand(e)` → „allemand, allemande“
- `bitte (höflich)` → „bitte“
- `(zu)hören` → „hören, zuhören“
- `die Tochter; das Mädchen` → „die Tochter, das Mädchen“

`--report` listet alle Umschreibungen zum Gegenlesen.

**Sprach-Verdacht:** Ein Text, der offenbar nicht in der Lernsprache steht,
wird nicht vertont. Beispiele: eine deutsche Aufgabenfrage im Französisch-Kurs,
`« … »` im Deutsch-Kurs. Er erscheint im Bericht.

Korrekturen in `tools/speech/overrides.json`, pro Sprache:

```json
{
  "fr-FR": {
    "ne … pas": "ne pas",
    "un texte": false,
    "un autre texte": true
  }
}
```

- `"so vorlesen"` gibt eine eigene Sprechform vor.
- `false` heißt: nicht vertonen, die iOS-Stimme übernimmt.
- `true` übernimmt den Text trotz Sprach-Verdacht. Einen beiseitegelegten
  Clip übernimmt es, nachdem man ihn angehört hat.

## Wie die App die Aufnahmen findet

- `SpeechCatalog` (Swift) sammelt alles Vorlesbare. Übungen durchsucht er
  generisch: Jeder `SpeechText`, der irgendwo in einer gebauten
  `RuntimeExercise` steckt, wird gefunden. **Neue Übungsarten mit Audio kommen
  deshalb automatisch mit.** Nur Stellen, die eine Ansicht direkt vorliest
  (Vokabelkarten, Prüfungs-Hörtexte, Hörtraining …), sind in
  `SpeechCatalog.entries` einzeln aufgeführt. Wer eine neue solche Stelle
  baut, trägt sie dort ein.
- `SpeechClipLibrary` lädt `Audio/index.json` (Text → Datei, pro Sprache).
- `SpeechService.speak` spielt die Aufnahme. Ohne Aufnahme oder bei gewählter
  iOS-Stimme liest AVSpeechSynthesizer.
- `SpeechCatalogTests.testEveryTextHasRecordingOnceVoiced` stellt sicher:
  Sobald für eine Sprache Aufnahmen beiliegen, hat **jeder** vorlesbare Text
  eine, oder er ist bewusst ausgenommen. Nach neuen Inhalten schlägt der Test
  fehl, bis `tools/vertonen.sh` gelaufen ist.

Tests des Generators: `python3 tools/test_generate_speech.py`.
