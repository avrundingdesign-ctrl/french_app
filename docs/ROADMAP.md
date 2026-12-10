# Roadmap

Fortschreibung der Phasen aus `SPEC.md` (dort: Phase 1–3, alle umgesetzt).
Stand 2026-07-09: Lernpfad A1→B2 komplett (96 Lektionen, 1482 Vokabeln,
35 Pakete, Prüfungen A1–C1, Hörtraining, Vertiefungen), Tandem-Community
auf Branch `v2_Online` inkl. Moderation store-reif.

## Phase 4 — Betrieb & Feinschliff (teilweise offen)

- [ ] Apple-Developer-Setup: iCloud- + Push-Capability, CloudKit-Container
      und Indizes (`docs/V2_ONLINE.md`), Gerätetest des CloudKit-Pfads
- [x] App-Store-Vorbereitung (Teil 1, 2026-07-12): Datenschutzerklärung
      auf trin.studio/datenschutz.html um FrenchApp-Abschnitt erweitert,
      Privacy-Label-Mapping in `docs/APP_PRIVACY.md`, Support-/Rechtliches-
      Links in SettingsView (Datenschutz, Impressum, Support-Mail).
- [x] App-Store-Vorbereitung (Teil 2, 2026-07-28): Privacy-Manifest
      (`PrivacyInfo.xcprivacy`), App-Attest-Entitlement auf `production`,
      Version nur noch aus den Build-Settings, Einwilligung vor der
      Übertragung an Anthropic, Verhaltensregeln + Altersbestätigung vor
      dem ersten Community-Profil, StoreKit-Text an das echte Gating
      angeglichen, Nutzungsbedingungen-Link in der Paywall,
      Datenschutzerklärung um KI/Mikrofon/IAP ergänzt, UI-Test-Target
      `Screenshots`. **Der Rest sind Portal-Schritte — Anleitung in
      `docs/RELEASE.md`.**
- [ ] `v2_Online` → `main` mergen (nach Gerätetest)
- [ ] Optional: FSRS-Opt-in, XCUITests, weitere Wortschatz-Runden
      (Ziel ~2500 Wörter für belastbares B2), Unblock-UI

## Phase 5 — Deutsch-Integration (umgekehrte Lernrichtung FR → DE)

**Warum zuerst:** Das Tandem lebt davon, dass echte Franzosen in der App
sind — und die sind nur da, wenn sie hier **Deutsch lernen** können.
Die umgekehrte Lernrichtung ist damit Voraussetzung für ein
funktionierendes Tandem-Netzwerk, nicht bloß ein Zusatzfeature.

**Stand 2026-07-09: Stufe 5a ist umgesetzt** — Richtungswahl im Onboarding
und in den Einstellungen (verlustfreier Wechsel), deutscher A1-Kurs
(24 Lektionen, 203 Vokabeln wiederverwendet), GermanConjugator
(100 Verben, Präsens/Perfekt/Präteritum/Imperativ), 23 Grammatikregeln
auf Französisch, Goethe-Stil-A1-Prüfung, Hörtraining mit de-DE-Stimme
und 24 Minimalpaaren, SRS-Trennung per `de:`-Präfix, String-Katalog mit
~140 französischen UI-Übersetzungen (Rest fällt auf Deutsch zurück —
Übersetzung iterativ erweiterbar).

### Stufe 5a — Minimal nutzbar für Franzosen (Tandem-Enabler)

1. **Richtungswahl im Onboarding:** „Ich spreche Deutsch → lerne
   Französisch" / « Je parle français → j'apprends l'allemand ».
   Neues Feld in `UserSettings` (courseDirection); Tandem-Profil
   übernimmt die Muttersprache daraus.
2. **Französische UI:** komplette Lokalisierung über String-Katalog
   (aktuell sind alle Texte deutsch hartkodiert — mechanisch, aber
   flächig; betrifft auch Fehlermeldungen, Prüfungs- und Zertifikatstexte).
3. **Deutsch-Kurs A1** (24 Lektionen, gespiegelte Struktur in eigener
   `course_de.json`): Vokabelpaare sind wiederverwendbar (fr/de +
   Beispielsätze existieren schon beidseitig), aber Übungs-Specs,
   Erklärungen und Notizen müssen auf Französisch neu verfasst werden.
4. **Deutscher Konjugator (regelbasiert, selbst verfasst):** Präsens,
   Präteritum, Perfekt (haben/sein!), Futur I, Imperativ; starke Verben
   mit Ablaut, trennbare Präfixe. Gleiche Lizenz-Regel wie beim
   französischen: keine GPL-Quellen.
5. **Deutsche Grammatikregeln A1 auf Französisch** (~20 Regeln:
   der/die/das, Akkusativ, Satzklammer, Modalverben, Perfekt …).
6. **SRS-Trennung:** `ReviewState` ist per vocabID unique — gleiche
   Vokabel in beiden Richtungen würde den Lernstand mischen. Lösung:
   Richtungs-Feld bzw. richtungs-präfixierte IDs + Migration.
7. Hörtraining/TTS mit `de-DE`-Stimme.

### Stufe 5b — Vollausbau

**Stand 2026-07-10: A2-Tranche umgesetzt** — 24 weitere Lektionen
(Dativ, Wechselpräpositionen, Pronomen Akk./Dat., Komparativ/Superlativ,
Ordinalzahlen, Futur, Reflexivverben, weil/dass/wenn-Nebensätze,
Modalverben-Präteritum), 18 A2-Grammatikregeln auf Französisch,
30 neue Verben (inkl. Reflexive „sich waschen" und Futur im
GermanConjugator), Goethe-Stil-A2-Prüfung, 4 gespiegelte A2-Pakete.

**Stand 2026-07-13: Konjugator-Ausbau + B1-Tranche umgesetzt** —
GermanConjugator bildet jetzt Präteritum für alle Verbklassen
(schwach regelbasiert, stark/gemischt über `praeteritumStem`),
Plusquamperfekt (Präteritum von haben/sein + Partizip II) und
Konjunktiv II (Tabellen für sein/haben/werden/wissen/Modalverben +
häufige starke Verben, sonst würde-Form). 18 neue B1-Grammatikregeln
auf Französisch (Adjektivdeklination, Genitiv, Passiv, Konjunktiv II,
Plusquamperfekt, Relativsätze, indirekte Fragen, weitere Nebensätze,
Finalsätze, Doppelkonnektoren) und 24 B1-Lektionen (6 Einheiten) —
komplett auf den schon zweisprachigen 112 B1-Vokabeln der
Französisch-Richtung aufgebaut, kein neues Vokabular nötig.

Noch offen in 5b:
- Deutsch-Kurs B2 (24 weitere Lektionen), Grammatik B2 (z. B. Konjunktiv I
  für indirekte Rede, erweiterte Partizipialkonstruktionen, Nominalstil)
- Prüfungen B1/B2 im Goethe-Stil
- Vertiefungskapitel für die DE-Richtung
- Restliche UI-Übersetzungen ins Französische

**Größter Aufwand:** Content (Kurs, Grammatik, Prüfungen auf Französisch);
Code-Anteil überschaubar (Richtungslogik, Lokalisierung, Konjugator).

## Phase 6 — Monetarisierung: Paywall (StoreKit 2)

**Prinzip:** Einstieg und Netzwerk bleiben frei, Tiefe kostet.

- **Frei:** kompletter A1+A2-Lernpfad, Basis-Wortschatzpakete,
  Tandem-Community (Netzwerkeffekt nicht ausbremsen!), SRS-Trainer.
- **Premium:** B1/B2-Wortschatzpakete, Grammatik-Übungsmodus über die
  ersten Themen hinaus, Vertiefungskapitel, Prüfungssimulationen B2/C1.
- **Produkt:** zunächst ein einziger **Einmalkauf** („Premium
  freischalten", non-consumable, Familienfreigabe an) — einfachster
  Review und keine Abo-Verwaltung; Abo später evaluierbar.
- **Umsetzung:** `premium: true`-Flag in den Content-JSONs;
  `PremiumStore` (StoreKit 2, `Transaction.currentEntitlements`);
  Paywall-Screen mit Feature-Liste; **Restore-Button (Apple-Pflicht)**;
  Schloss-Badges an gesperrten Inhalten; Produkt in App Store Connect.
- **Achtung Lizenz:** Vor kommerziellem Verkauf die CC-BY-SA-Frage aus
  `SPEC.md` prüfen — aktuell unkritisch, da der gesamte Content selbst
  verfasst ist; das muss auch für Phase-5-Content so bleiben.

**Stand 2026-07-13: umgesetzt.** `PremiumStore` (StoreKit 2:
`Transaction.currentEntitlements` + `updates`-Listener, purchase,
`AppStore.sync()`-Restore), Gating als pure Logik in `PremiumGate`
(statt `premium`-Flags in den JSONs — Niveau-basiert, damit auch der
wachsende Phase-5-Content automatisch richtig einsortiert wird):
Lektionen und Pakete ab B1 Premium, Prüfungen ab B2, Vertiefungen
komplett; A1+A2, SRS, Hörtraining und Tandem frei — in beiden
Kursrichtungen. Paywall-Sheet mit Feature-Liste, Preis aus dem Product,
Restore, Familienfreigabe-Hinweis; Krone-Badges an allen Sperren
(Lernpfad, Pakete, Prüfungen, Vertiefungen), Premium-Sektion in den
Einstellungen. Lokales Testing über `Configuration.storekit`
(im Scheme hinterlegt, 9,99 €); Dev-Flags `--premium`/`--unlock-all`/
`--show-paywall` für Reviews und Screenshots. 7 neue Tests sichern
die Gating-Entscheidungen und die Substanz der freien Zone ab.

**Noch offen für den Launch:** Produkt
`design.avrunding.frenchapp.premium` in App Store Connect anlegen
(non-consumable, Familienfreigabe an, Preis festlegen) und einen
Kauf-Durchlauf im Sandbox-Account auf echtem Gerät testen.

## Phase 7 — KI-Gesprächspartner & Übersetzen auf Tippen

**Warum:** Der Tandem-Bereich lebt vom Netzwerkeffekt — und genau der
fehlt am Anfang. Findet die Partnersuche niemanden, konnte der Nutzer
bisher nur warten. Ein KI-Partner überbrückt das nicht nur, er ist als
Dauer-Option auch dann sinnvoll, wenn Partner da sind: sofort verfügbar,
endlos geduldig, jederzeit auf dem passenden Niveau.

**Sprachlogik.** Im Tandem schreibt jeder in *seiner* Lernsprache; die KI
dreht das um und schreibt durchgehend in der **Lernsprache des Nutzers** —
sie übt nichts, sie ist Muttersprachlerin. Das Verständnis sichert das
Antippen ab.

**Übersetzen auf Tippen** gilt jetzt in beiden Chats nach einer Regel:
*Tippen zeigt die Nachricht in der jeweils anderen Sprache.* Für
Partner-Nachrichten bleibt die Übersetzung die Standardanzeige
(Immersion, unverändert); eigene Nachrichten und KI-Antworten lassen sich
neu in die Muttersprache umschalten — nützlich für „habe ich das gerade
richtig gesagt?". Primär übersetzt Apple Translation on-device (offline,
kostenlos, ab iOS 18); fällt das aus (iOS 17, Sprachmodell nicht geladen),
springt die KI ein — deshalb heißt „immer" jetzt wirklich immer.

**Umsetzung:** `AIPartner.swift` (Persona, System-Prompt, Anbindung an die
Anthropic Messages API über `URLSession` — für Swift gibt es kein
offizielles SDK), `AIKeyStore.swift` (Keychain), `AIChatStore.swift`
(Verlauf lokal als JSON, bewusst weder SwiftData noch CloudKit),
`AIChatView.swift` (Chat, Einrichtung, Gesprächseinstiege, Niveau-Picker).
`TranslationService.swift` wurde auf beliebige Sprachpaare verallgemeinert
(`TranslationBridge`), `ChatView` nutzt zwei Bridges — eine automatisch für
Partner-Nachrichten, eine auf Anfrage für die Gegenrichtung.

**Entscheidungen (jeweils an einer Stelle umstellbar):**
- **Key:** eigener Anthropic-Key pro Nutzer, im Schlüsselbund. Kein
  eingebauter Key — der wäre aus dem Binary auslesbar, und dann chatten
  Fremde auf fremde Rechnung. Für einen breiten Release mit KI für alle
  führt langfristig kein Weg an einem eigenen Proxy vorbei.
- **Modell:** `claude-opus-4-8` (`ClaudeAIPartnerService.model`).
- **Zugang:** frei, kein Limit — passend zum Eigener-Key-Modell.
  Tageslimit oder Premium-Gating (`PremiumStore.isPremium`) sind
  nachrüstbar.

**Stand 2026-07-28:** Datenschutzerklärung ist ergänzt (Anthropic,
CloudFlare, Mikrofon/Spracherkennung, In-App-Kauf), und vor der ersten
Übertragung fragt die App ausdrücklich um Einwilligung
(`AIRemoteConsentView`, Widerruf in den Einstellungen) — Guideline
5.1.2(i). **Überholt:** Die Einwilligung ist mitsamt dem Fernzugang entfernt — es
gibt keinen Empfänger mehr, dem zugestimmt werden müsste (siehe Nachtrag
unten).

### Nachtrag — Apple Intelligence zuerst, Proxy für den Rest

Die erste Fassung hatte eine Schwäche: „Bring deinen eigenen Anthropic-Key
mit" ist für eine Consumer-App eine Zumutung. Praktisch niemand außer dem
Entwickler hat einen — damit wäre der KI-Partner eine Tür, die nie aufgeht,
und der leere Tandem-Bereich bliebe leer. Deshalb jetzt gestaffelt
(`AIPartnerResolver`):

1. **Apple Intelligence** (`AppleAIPartnerService`, Foundation Models, ab
   iOS 26) — kostenlos, offline, ohne Einrichtung. Standard, wo verfügbar.
2. **Eigener Key** — wenn der Nutzer selbst einen hinterlegt.
3. **Proxy** (`server/`) — Premium, Key liegt serverseitig.

**Ausnahme von Regel 1:** Ab B1 hat Claude Vorrang, wenn erreichbar. Apples
Modell hat rund 3 Mrd. Parameter; für Small Talk auf A1/A2 reicht das gut,
beim beiläufigen Korrigieren auf B1/B2 wird es dünn — und ein falsch
„korrigierter" Satz bringt der lernenden Person aktiv etwas Falsches bei.
Aus demselben Grund staffelt auch die Claude-Seite: `claude-haiku-4-5` bis
A2, `claude-opus-4-8` ab B1.

**Warum ein Proxy und kein eingebauter Key:** Ein Key in der App ist nicht zu
schützen. App-Store-Binaries lassen sich entschlüsseln und durchsuchen, und
selbst ein perfekt versteckter Key steht beim Absenden im Klartext im
`x-api-key`-Header — ein Debug-Proxy auf dem eigenen Gerät liest ihn mit.
Der Worker hält den Key stattdessen serverseitig, ist ohne App-Update
rotierbar und deckelt pro Gerät (Standard 40 Nachrichten/Tag).

Zugang nur mit **App Attest**: Jede Anfrage trägt eine Signatur aus der
Secure Enclave über den Request-Body, plus einen Zähler gegen
Wiedereinspielung. Wer die Proxy-Adresse aus dem Binary liest, kann sie
trotzdem nicht benutzen. Zusätzlich baut der Worker den System-Prompt selbst
— sonst wäre er ein kostenloser Allzweck-Claude für jeden, der die Adresse
kennt.

Die Premium-Prüfung bleibt in der App. Das trägt, weil App Attest
*veränderte* Apps abweist: Eine gepatchte App, die den Check überspringt,
besteht die Attestation nicht. Quittungsprüfung über die App Store Server
API wäre die festere Variante — bewusst nicht drin.

**Kosten:** Der Worker läuft im CloudFlare-Gratis-Tier. Anthropic kostet ca.
0,25 Cent pro Chat-Zug (Haiku). Bei 20 Nachrichten/Tag sind das rund 1,50 €
pro aktivem Nutzer und Monat — deshalb deckt Apple Intelligence den
Großteil ab, und der Claude-Pfad hängt an Premium.

**Getestet:** 18 Tests im Worker (`cd server && npm test`) decken den
Assertion-Pfad ab, der bei jeder Anfrage läuft — DER-Umwandlung der
Signatur, Zählerprüfung, App-Bindung, fremde Schlüssel — sowie die
Eingabeprüfung. **Nicht** abgedeckt: die Attestation bei der Registrierung
(braucht ein echtes, von Apple signiertes Blob) und die Swift-Seite
(kein Compiler im Container).

### Entscheidung 2026-08-01 — nur noch Apple Intelligence

Der Proxy-Weg ist **nicht** ausgeliefert worden, und der eigene API-Key
ebenfalls nicht: Beides aus der App entfernt. Der KI-Partner läuft
ausschließlich on-device über Apple Intelligence; wo das Gerät das nicht
kann, erscheint die Funktion gar nicht erst
(`Availability.isPossibleOnThisDevice`). Tandem mit echten Menschen ist
davon unberührt und auf jedem unterstützten Gerät vollständig nutzbar.

Was das erspart: Anthropic- und CloudFlare-Kosten, App Attest, den
Einwilligungs-Screen nach Guideline 5.1.2(i) und zwei Drittanbieter in der
Datenschutzerklärung. Der Worker unter `server/` bleibt im Repo liegen,
falls das später doch kommen soll — deployt ist er nicht.

## Phase 8 — Grammatik-Rennen (Branch `grammatik-rennen`, 2026-12-08)

Grammatik ist jetzt Voraussetzung für die Niveau-Prüfung. Auf der Lernen-Seite gibt es zwei
Straßen: oben fährt Filou von Lektion zu Lektion, unten Praline (Schweinchen) von
Grammatik-Station zu Station. Am Ende jedes Niveaus liegt eine Ziellinie quer über beide Straßen.

- **Station:** eine Grammatikregel. Sie öffnet sich, sobald die Lektion fertig ist, die das Thema
  einführt, und gilt als gemeistert ab 90 % in einer Runde mit bis zu 10 Aufgaben
  (`GrammarMastery`, gespeichert als `GrammarProgress`, bester Lauf zählt).
- **Ziel:** Prüfung, Vertiefung **und** die erste Lektion des nächsten Niveaus öffnen sich erst,
  wenn alle Lektionen und alle Stationen des Niveaus geschafft sind („Filou wartet am Ziel“).
  Bestandsschutz: Ein erworbenes Zertifikat zählt als fertig, und wer ein Niveau schon begonnen
  hat, macht dort weiter.
- **Kulisse:** Wahrzeichen kommen nur noch einmal vor, mit Namensschild in der Lernsprache.
  Häuser haben Varianten, ab und zu steht ein Laden mit Schild in der Lernsprache.
- **Inhalte erweitern, ohne Code:** Zusätzliche Übungen pro Regel gehören in
  `grammar_practice.json` bzw. `grammar_practice_de.json` (`"exercises": { "<Regel-ID>": [...] }`).
  `python3 tools/validate_content.py --grammar-report` zeigt die Übungen pro Station.
  **Offen:** 23 FR- und 41 DE-Stationen haben weniger als 10 Übungen; dort heißt 90 % praktisch
  „fehlerfrei“. Ob die Übungen A1 inhaltlich abdecken, wird später geprüft.
- **Dev-Flags:** `--demo-lessons N`, `--demo-mastered N`, `--demo-grammar N`, `--demo-pig-card`,
  `--demo-pig-drive`, `--demo-station-result <0…1>`, `--grammar-mastered`.

## Phase 9 — A1-Ausbau (Branch `a1-ausbau`, ab 2026-12-08)

Befund vorher: A1 hatte 203 Wörter (DELF/Goethe A1 ≈ 650), 18 Grammatik-Stationen mit 4–10
Übungen, 88 % der FR-Aufgaben waren Antippen, Lesen/Hören gab es in Lektionen nicht.

- **Code:** neue Spec-Typen `reading` (Text bleibt über 2–4 Fragen sichtbar, mit Vorlese-
  Knopf), `listening` (ListenCard, beliebig oft abspielbar) und `dictation` (hören → tippen,
  Übersetzung erst im Feedback). Sie werden zu normalen MC-/Freitext-Übungen mit
  `ExerciseContext` — Wertung, Fehlerwiederholung und Tests funktionieren unverändert.
  Satz-MCs lesen nur vor, was in der Lernsprache steht (NaturalLanguage). Stationen nehmen nur
  Übungen aus abgeschlossenen Lektionen; Bank-Übungen tragen `afterLesson`. Fehlende
  Bindestriche gelten als „richtig mit Hinweis auf die Schreibweise“.
- **Werkzeug:** `tools/merge_content.py` spielt JSON-Fragmente ein (Vokabeln, Regeln,
  Einheiten, Zusatzübungen, Übungsbank, Pakete, Prüfungen, Korrekturen am Bestand), führt jede
  Vokabel Niveau für Niveau nur einmal ein und kann mit `--check` in einer Kopie prüfen
  (inkl. Tipp-Statistik pro Lektion). Bauplan, Fragmente und Einspielskripte liegen außerhalb
  des Repos in `~/Downloads/FrenchApp/a1-ausbau/`.
- **FR-Kurs A1 (fertig):** 11 Einheiten / 44 Lektionen (neu: Länder & Berufe, Uhrzeit &
  Tagesablauf, Wohnen, Einkaufen, Wochenende), 29 Stationen mit je 20–50 Übungen, 604 Wörter
  (425 in Lektionen, 179 in 8 A1-Paketen), 1109 Lektionsübungen, davon 36 % getippt, jede
  Lektion mit Lese- und Höraufgabe, A1-Prüfung 45 Fragen / 45 Minuten. Alles von einem
  zweiten Durchgang lektoriert.
- **Folge:** Viele Grundwörter wanderten aus A2 nach A1 — A2 führt nur noch 61 neue
  Lektionswörter ein und braucht einen eigenen Ausbau.
- **DE-Kurs A1 (fertig, 2026-12-10):** 11 Einheiten / 44 Lektionen (neu: Wohnen, Einkaufen,
  Termine & Gesundheit, Leute & Länder, Freizeit & Wetter; die 24 alten Lektionen aufgewertet,
  Fragen und Kontexte auf Französisch), 28 Stationen mit je 26–69 Übungen (neu nach A1:
  Konnektoren, am/im/um, gern/lieber, Dativ-Wendungen, aus/in/nach), 593 Wörter (410 in
  Lektionen, 183 in 8 gespiegelten A1-Paketen), Lektionsübungen zu 52 % getippt, jede Lektion
  mit Lese- und Höraufgabe, Goethe-A1-Prüfung 46 Fragen / 45 Minuten. Alles lektoriert.
- **Offen:** Figuren (Paul, Léa, Julie, Thomas) über alle
  Texte hinweg vereinheitlichen, Satzbau-Aufgaben mit mehreren richtigen Reihenfolgen
  (z. B. „un chat et un chien“) — braucht Alternativen im Typ `wordOrder`.
