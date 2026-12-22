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
| `--redo "Text"` | nur Clips neu erzeugen, deren Text das enthält, z. B. wenn ein Clip falsch klingt. Die Prüfung erkennt ein einzelnes vertauschtes Wort („Einen“ statt „Ein“) nicht immer |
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

## Dialoge mit mehreren Stimmen

Die Hauptstimme jeder Sprache (`voice`) liest alles. Die einzige Ausnahme
sind Dialoge: Dort spricht jede Figur mit eigener Stimme. Die Namen werden
nicht mitgelesen, der Stimmwechsel zeigt, wer spricht. Im Lesetext stehen
sie weiter.

- **Was ist ein Dialog?** Ein Text, in dem mindestens zwei Zeilen mit einer
  Figur aus `cast` beginnen („Paul : …“, „Lena: …“). Formulare und
  Öffnungszeiten („Nom : Garcia“, „Lundi : fermé“) bleiben ein normaler
  Clip. Zeilen ohne bekannte Figur („Am Ende sagt Lena: …“) liest der
  Erzähler, mit der Hauptstimme, wenn die im Dialog frei ist.
- **Besetzung** in `voices.json` pro Sprache:
  ```json
  "voices": {"f": ["fr-fr-advisor-6", "…"], "m": ["…", "…"]},
  "cast": {"Paul": "m1", "Julie": "f1", "La boulangère": "f", "Der Mann": "Ein Mann"}
  ```
  - `m1`, `f2` usw. sind feste Stimmen. Wiederkehrende Figuren klingen so im ganzen Kurs gleich.
  - `f`/`m` heißt: die erste Stimme dieses Geschlechts, die im Dialog noch frei ist.
  - Ein Figurenname als Wert ist ein Alias: dieselbe Figur, dieselbe Stimme.
- **Neue Figur in einem Text:** in `cast` eintragen. Sonst wird die Zeile
  mitsamt Namen vom Erzähler gelesen. `--report` listet alle erkannten
  Dialoge mit der Zuordnung Figur → Stimme.
- Vertont wird **zeilenweise**, jede Zeile einzeln geprüft. Eine fehlerhafte
  Zeile wird allein wiederholt. Dann werden die Zeilen mit 0,45 s Pause zu
  einem Clip zusammengesetzt. Fertige Zeilen liegen bis dahin in
  `tools/speech/segments/` (gitignored), ein Abbruch verliert also nichts.
- Eine geänderte Besetzung oder Stimme erzeugt nur die betroffenen Dialoge
  neu. In `state.json` steht pro Dialog unter `cast`, wer womit spricht.

## Einzelne Zeilen von Figuren

Szenen („Hör zu und lies mit“), „Rolle sprechen“ und „Du bist Paul“ spielt die App
Zeile für Zeile ab. Jede Zeile spricht die Figur mit ihrer Stimme aus `cast`:

- Der Katalog nennt dazu die Figur (`speaker`), der Schlüssel in `index.json` und
  `state.json` ist „Paul|Bonjour !“ (`SpeechText.clipKey` in Swift, `clip_key` im
  Generator). Derselbe Satz als Vokabel oder Beispiel bleibt ein eigener Clip mit der
  Hauptstimme.
- Fehlt die Aufnahme der Figur, liest die Hauptstimme den Satz, sonst die iOS-Stimme.
- Wiederkehrende Figuren brauchen in `cast` eine **feste Nummer** (`f3`, `m4`). Wer
  welche Nummer hat, steht in `voices.json` unter `_hinweis_figuren`.
- Figuren ohne Eintrag meldet jeder Lauf („Ohne Eintrag in cast“), sie sprechen mit
  der Hauptstimme. `--report` listet alle Figuren je Stimme.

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
