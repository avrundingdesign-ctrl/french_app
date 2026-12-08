# v2 Online — Tandem-Community

Branch `v2_Online`: Sprach-Tandem-Netzwerk in der App. Deutsche Muttersprachler
werden mit französischen Muttersprachlern gematcht und chatten — jeder liest
und schreibt in seiner **Lernsprache**, die App übersetzt dazwischen.

## Architektur

| Baustein | Lösung | Warum |
|---|---|---|
| Konto/„Login" | **CloudKit** (Apple-ID des Geräts) | Kein Passwort-Server, keine Betriebskosten, DSGVO-freundlich. Pro iCloud-Account genau ein Profil. |
| Profile, Likes, Freundschaften, Chat | CloudKit **Public Database** (Record-Typen siehe unten) | Serverlos, in jedem Apple-Developer-Konto enthalten. |
| Beziehungsstand | `TandemResolver` (rein, getestet) leitet Anfragen, Tandems und Freundschaften aus den Records beider Seiten ab | In der Public DB darf nur der Ersteller einen Record ändern — also schreibt jede Seite nur eigene Records. |
| Chat-Verläufe auf dem Gerät | `ChatArchive` (JSON pro Profil in Application Support) | Chats öffnen sofort und offline, kein 200er-Abfragelimit, Abgleich nur ab der letzten bekannten Nachricht, Suche über alle Gespräche. |
| Übersetzung | **Apple Translation Framework** (ab iOS 18) | On-device, offline, kostenlos, privat — keine API-Schlüssel. Auf iOS 17 wird der Originaltext angezeigt. |
| Demo-Modus | `MockCommunityService` mit 13 ausgearbeiteten Demo-Profilen (gezeichnete Fotos) | Gleiche Rohdaten und gleicher Resolver wie CloudKit. **In der App gespeichert** (`tandem-demo.json`) — Profil, Tandems, Freundschaften und Verläufe überstehen Neustarts. Simulierte Partner liken zurück, antworten, fragen nach einem echten Gespräch selbst nach Freundschaft. |

## Profile (wie bei Bumble)

- Bis zu **6 Fotos** (erstes = Hauptfoto; vor dem Hochladen auf 1280 px verkleinert).
  Listen laden nur das Hauptfoto (`photo`), die Galerie (`gallery`) erst die Profilansicht.
- **Steckbrief:** Vorname, Geburtstag (nur Alter sichtbar, ab 16), Geschlecht,
  Pronomen, Wohnort, Herkunft, Beruf, Arbeitgeber, Schule/Uni, Abschluss.
- **Über mich** (max. 300 Zeichen), **bis zu 3 Prompts** aus 23 Fragen
  (z. B. „Mein Lieblingswort in meiner Lernsprache ist …"), **bis zu 5 Interessen**
  aus 57 in 7 Kategorien.
- **Im Tandem:** Niveau (A1–C2), sucht (Tandem, Freundschaft, Brieffreundschaft …),
  Lernziele, Korrektur-Wunsch, wann ich schreibe, wie ich übe, weitere Sprachen.
- **Mehr über mich:** Sternzeichen, Haustiere, Persönlichkeit, Sport.
- **Profilstärke** in Prozent mit Tipps; Vorschau „So sehen dich andere".
- Alle optionalen Angaben liegen als ein JSON-Feld (`details`) am Profil —
  neue Felder brauchen keine Schemaänderung, ältere App-Versionen lesen
  tolerant (unbekannte Werte fallen nur für das eine Feld weg).
- Neues Profil: Assistent in 5 Schritten (Basics, Fotos, Tandem, Interessen, Über mich).

## Beziehungen: Like → Tandem → Freundschaft

| Schritt | Record (gehört dem Schreibenden) | Ergebnis |
|---|---|---|
| Nach rechts wischen / „Tandem anfragen" (optional mit Nachricht) | `Like` (likerID, likedID, createdAt, note) | Anfrage; die Gegenseite sieht sie unter **Likes** |
| Zurück-liken / „Annehmen" | `Like` der Gegenseite | **Tandem** — Match-Screen, Chat offen |
| „Freund werden" (App schlägt es vor, sobald beide ≥ 4 Nachrichten geschrieben haben) | `Friend` (ownerID, friendID) | Beide gesetzt = **Freunde**: Freundesliste, „Freunde seit", Gesprächsstatistik |
| Ablehnen / zurückziehen / Tandem beenden / blockieren | `TandemEnd` (Grabstein) + eigene Records löschen | Alles davor gilt für **beide** Seiten nicht mehr; die Gegenseite räumt ihre eigenen Records beim nächsten Laden selbst weg |

Die Chat-ID enthält den Match-Zeitpunkt: Finden zwei nach einem Ende wieder
zusammen, beginnt ein frischer Verlauf. Freundschaft beenden lässt Tandem und
Verlauf stehen. Übersprungene Profile (nach links) und still abgelehnte
Freundschaftsanfragen merkt sich nur das Gerät.

## Oberfläche

Tandem-Tab mit vier Reitern: **Entdecken** (Kartenstapel mit Swipe, Fotos
durchtippen, Gemeinsamkeiten, Filter nach Alter/Geschlecht/Niveau/„sucht",
Zurück-Knopf), **Likes** (eingehende Anfragen als Kacheln + eigene offene),
**Chats** (neue Tandems als runde Leiste, KI-Partner, Filter Alle/Freunde/
Ungelesen, Suche über Namen und Nachrichten), **Freunde** (Anfragen,
Freundesliste, gesendete). Profilbild oben rechts → eigenes Profil mit
Profilstärke, Statistik, Filtern und **blockierten Profilen (Entblocken)**.

Dev-Flags (mit `--skip-onboarding --tab 3`): `--community-demo` (Demo),
`--community-showcase` (Demo mit fertigem Profil, Freundschaft, Chats, Likes),
dazu `--community-section 0…3`, `--community-open-chat <id>`,
`--community-open-profile <id>`, `--community-my-profile`, `--community-editor`,
`--community-filters`, `--community-match`, `--community-setup [--setup-step 0…4]`.

## Übersetzungsprinzip

Jeder Nutzer schreibt in der Sprache, die er übt (seiner Lernsprache).
Die Nachricht wird gespeichert wie geschrieben; der Empfänger sieht sie
on-device übersetzt in *seine* Lernsprache — Original per Tipp einsehbar.

Beispiel: Anna (deutsch, lernt FR) schreibt «Je cherche un restaurant.»
→ Pierre (französisch, lernt DE) liest „Ich suche ein Restaurant."
Er antwortet „Ich kenne ein gutes!" → Anna liest «J'en connais un bon !»

## Moderation & App-Review-Pflichten (Guideline 1.2 / 5.1.1)

Für Apps mit nutzergenerierten Inhalten verlangt Apple Blockieren, Melden,
Inhaltsfilterung und In-App-Kontolöschung — alles eingebaut:

| Pflicht | Umsetzung |
|---|---|
| Nutzer blockieren | Chat-Menü (⋯) und Profilansicht. `Block`-Record; beide Richtungen verschwinden aus den Vorschlägen, ein gemeinsames Tandem wird samt Verlauf aufgelöst. Entblocken unter Mein Profil → Blockierte Profile. |
| Inhalte melden | Melde-Formular (Grund + Details) im Chat-Menü und auf Vorschlägen. Landet als `Report`-Record in der Public DB — **im CloudKit-Dashboard regelmäßig prüfen und zeitnah reagieren** (Apple erwartet das). |
| Filter für anstößige Inhalte | `ContentFilter` (DE/FR/EN-Wortliste, on-device, wortweise mit Akzent-/Groß-Faltung) blockiert das Senden mit Hinweis. Liste in `CommunityModeration.swift` erweiterbar. |
| Tandem beenden | Chat-Menü und Chat-Liste — beendet Tandem (und Freundschaft) samt Verlauf für beide Seiten. |
| Konto löschen (5.1.1(v)) | Profil-Editor → „Profil endgültig löschen": Profil, Likes, Freundschaften, alle eigenen Nachrichten, Grabsteine und Blocks werden entfernt, das lokale Archiv gelöscht. |

Außerhalb des Codes vor dem Release noch nötig: Datenschutzerklärung
(Apple/CloudKit als Verarbeiter), Privacy Nutrition Labels in App Store
Connect, Support-Kontakt, ggf. Altersfreigabe prüfen.

## Chat-Liste & Push

- Chat-Liste zeigt letzte Nachricht + Zeit, sortiert nach Aktivität,
  Ungelesen-Punkt (Lesestand rein lokal via `ChatReadTracker`, keine
  Lesebestätigung an den Partner), Freundes-Abzeichen.
- Push über CloudKit-Subscriptions (`CommunityPush`), ohne eigenen Server:
  pro Tandem eine auf fremde `Message`-Records, dazu eine auf neue `Like`s an
  mich und eine auf neue `Friend`-Records an mich. Braucht die
  Push-Notifications-Capability (`aps-environment` steht im Entitlements-File);
  ohne Einrichtung/Erlaubnis aktualisiert die App alle 30 s und der offene
  Chat alle 4 s.

## Einmalige Einrichtung (für den echten Betrieb)

1. Apple-Developer-Konto: App-ID `design.avrunding.frenchapp` um die
   **iCloud-Capability** und **Push Notifications** ergänzen, Container
   `iCloud.design.avrunding.frenchapp` anlegen.
2. In Xcode unter Signing & Capabilities das Team wählen (Entitlements liegen
   schon in `FrenchApp/FrenchApp.entitlements`, xcodegen bindet sie ein).
3. Im [CloudKit Dashboard](https://icloud.developer.apple.com) die Indizes anlegen
   (Queryable, `createdAt`/`sentAt` zusätzlich Sortable):
   `Profile.nativeLanguage`, `Profile.createdAt`,
   `Like.likerID`, `Like.likedID`, `Friend.ownerID`, `Friend.friendID`,
   `TandemEnd.ownerID`, `TandemEnd.otherID`,
   `Message.matchID`, `Message.sentAt`, `Message.senderProfileID`,
   `Block.blockerID`, `Block.blockedID` — CloudKit legt die Record-Typen
   (`Profile`, `Like`, `Friend`, `TandemEnd`, `Message`, `Block`, `Report`)
   beim ersten Schreiben im Development-Environment automatisch an. Die
   Standard-Rechte der Public DB (jeder liest, nur der Ersteller schreibt)
   reichen — es muss keine Security Role geändert werden.
4. Vor dem Release: Schema von Development nach Production deployen.

Ohne diese Einrichtung zeigt der Tandem-Tab den Hinweis-Screen mit Demo-Modus.

## Offene Punkte

- Ausgefeiltere Inhaltsfilterung (aktuell Wortliste; z. B. SensitiveContentAnalysis für Profilfotos)
- Foto-Verifizierung (Bumble-Häkchen) und Moderation der Profilfotos
- Übersetzungs-Modell-Download-UI (Erstnutzung fragt iOS selbst nach)
- Neue UI-Texte der Community sind noch nicht ins Französische übersetzt (String Catalog)
