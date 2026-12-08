# App Privacy (App Store Connect „Privacy Nutrition Label")

Reference-Doku für den Privacy-Fragebogen in App Store Connect
(„App Privacy" → „Get Started"). Wird dort manuell im Web-UI ausgefüllt,
diese Datei ist nur die Entscheidungsgrundlage. Basis: Code-Stand
2026-07-28, Branch `v2_Online`.

**Zweite Baustelle, gleiche Quelle:** `FrenchApp/Resources/PrivacyInfo.xcprivacy`
(Privacy-Manifest, Pflicht seit Mai 2024) muss zu den Angaben hier passen —
wer eine Datenart im Fragebogen ändert, ändert sie auch dort. Das Manifest
deckt zusätzlich die „Required Reason APIs" ab; verwendet wird davon nur
`UserDefaults` (Grund `CA92.1`).

Datenschutzerklärung (öffentliche Pflicht-URL): https://trin.studio/datenschutz.html
Support-URL: https://trin.studio/#kontakt

## Grundmodus (ohne Tandem-Community)

Keine Datenerhebung. Lernfortschritt, SRS-Status, Einstellungen und
Zertifikatsname liegen ausschließlich lokal in SwiftData
(`ModelConfiguration(cloudKitDatabase: .none)` — bewusst kein iCloud-Sync).
→ Für diesen Teil der App: **„Data Not Collected"** wäre korrekt, wenn es
die Community-Funktion nicht gäbe. Da sie Teil derselben App ist, muss
der Fragebogen aber die Community-Daten mit abdecken (siehe unten) —
es gibt keinen separaten Fragebogen pro Feature.

## Tandem-Community (CloudKit, opt-in)

Nur relevant, wenn der Nutzer die Community aktiviert (eigener
Onboarding-Schritt, nicht Voraussetzung für die App-Nutzung).

| Apple-Kategorie | Datentyp | Verlinkt mit Identität? | Zweck | Tracking? |
|---|---|---|---|---|
| Identifiers | User ID (CloudKit-Record-Name / iCloud-Account) | Ja | App-Funktionalität | Nein |
| Contact Info | Name (Anzeigename/Nickname, frei wählbar) | Ja | App-Funktionalität | Nein |
| User Content | Photos or Videos (bis zu 6 optionale Profilfotos) | Ja | App-Funktionalität | Nein |
| User Content | Other User Content (Chat-Nachrichten, „Über mich", Prompts, Interessen, Beruf, Schule, Tandem-Angaben) | Ja | App-Funktionalität | Nein |
| Location | Coarse Location (Wohnort/Herkunft — freiwillig als Text eingetippt, kein GPS) | Ja | App-Funktionalität | Nein |
| Usage Data | Product Interaction („Zuletzt aktiv"-Zeitstempel, für andere als „Gerade/Kürzlich aktiv" sichtbar) | Ja | App-Funktionalität | Nein |
| Other Data | Other Data Types (Geburtsdatum — sichtbar nur als Alter; optional Geschlecht, Pronomen, Sternzeichen u. ä.) | Ja | App-Funktionalität | Nein |

Wohnort als „Coarse Location" ist die vorsichtige Lesart: Es ist Freitext,
den der Nutzer selbst eingibt, und keine Gerätestandort-Abfrage — die App
fragt nie nach Standortberechtigung.

**Nicht zutreffend / nicht erhoben:** Precise Location, Contacts, Browsing
History, Search History, Financial Info, Health & Fitness, Diagnostics,
Sensitive Info.

Lokal auf dem Gerät (nicht übertragen): Chat-Archiv (`tandem-archive-*.json`),
übersprungene Profile, Entdecken-Filter, Lesestand, still abgelehnte
Freundschaftsanfragen.

**Tracking:** Nein — kein Zweck außerhalb der App, kein Data-Broker,
kein Advertising-SDK. Beantwortung der Frage „Do you or your third-party
partners collect data from this app for tracking purposes?" → **Nein**.

**Warum „Linked to Identity"** und nicht „Not Linked": Profil, Matches
und Nachrichten hängen am CloudKit-Nutzerkonto (iCloud), das ist die
Definition von „linked" laut Apple-Doku, auch wenn wir die Apple-ID
selbst nie sehen.

**Dritte:** Für den Tandem-Teil keine — CloudKit ist Apples eigene
Infrastruktur, kein Analytics-/Advertising-/Crash-SDK verbaut (siehe `grep`
über `FrenchApp/` auf Analytics/Firebase/AdMob/Crashlytics/Sentry — leer).
**Ausnahme früher: der KI-Gesprächspartner** — seit dem Umbau auf reines
On-Device keine Ausnahme mehr, siehe nächster Abschnitt.

## KI-Gesprächspartner

Der KI-Partner läuft über **genau einen** Weg (`AIPartnerResolver`), und der
überträgt nichts:

| Weg | Wann | Daten verlassen das Gerät? |
|---|---|---|
| **Apple Intelligence** (`AppleAIPartnerService`) | iOS 26 + Apple-Intelligence-Gerät | **Nein** — das Modell läuft on-device |

Die früheren Wege „eigener Anthropic-Key" und „Proxy über CloudFlare" sind
**entfernt**. Auf Geräten ohne Apple Intelligence gibt es den KI-Partner
nicht: Die Zeile erscheint gar nicht erst in der Chat-Liste
(`Availability.isPossibleOnThisDevice`). Die Tandem-Community mit echten
Menschen ist davon unberührt und funktioniert auf jedem unterstützten Gerät.

**Folge für den Fragebogen:** Der KI-Partner erzeugt **keine** zusätzliche
Datenkategorie. Es gibt keinen Drittanbieter-Empfänger, keinen API-Key, keine
Einwilligung nach Guideline 5.1.2(i) — schlicht keinen Empfänger. Die Aussage
„Dritte: Für die App keine" gilt wieder ohne Einschränkung.

**Übersetzen auf Tippen** im Tandem-Chat nutzt zuerst Apple Translation und
fällt, wenn das nicht kann, auf Apples On-Device-Modell zurück
(`ChatView.aiService`). Steht auch das nicht bereit, wird nicht übersetzt und
die Nachricht zeigt einen Hinweis — es geht kein Text an einen fremden Dienst.

**Kennzeichnung** als KI ist unverändert umgesetzt — Einzelheiten unten unter
„KI-generierte Inhalte".

**Datenschutzerklärung auf trin.studio:** Der Abschnitt zu Anthropic und
CloudFlare beschreibt einen Weg, den es nicht mehr gibt — **vor dem Release
streichen** (siehe `docs/RELEASE.md`). Mikrofon/Spracherkennung und
In-App-Kauf bleiben, wie sie sind.

## Mikrofon & Spracherkennung (Sprechtraining)

`PronunciationService` nimmt auf und lässt `SFSpeechRecognizer` erkennen;
`requiresOnDeviceRecognition` wird bevorzugt gesetzt, ist aber nicht auf
jedem Gerät und für jede Sprache verfügbar — dann verarbeitet Apple die
Aufnahme serverseitig. Wir selbst erhalten weder Audio noch Text, die
Bewertung läuft lokal im `PronunciationScorer`.

→ Fragebogen: **keine** zusätzliche Datenart für uns (Apple ist hier nicht
unser Auftragsverarbeiter, sondern Plattformbetreiber). In der
Datenschutzerklärung ist es trotzdem beschrieben, weil die Aufnahme das
Gerät verlassen kann.

## Bei Einführung der Paywall (Phase 6, StoreKit 2)

Sobald der Einmalkauf kommt: In-App-Käufe werden über Apples eigene
Transaction-API abgewickelt — Kaufhistorie/Zahlungsdaten laufen über
Apple, nicht über eigene Server, daher i. d. R. **keine** zusätzliche
Kategorie nötig (kein „Purchase History" durch den Entwickler erhoben).
Diesen Abschnitt beim Umsetzen von Phase 6 noch einmal gegenprüfen.

## Altersfreigabe (Age Rating, separater App-Store-Connect-Fragebogen)

Unbedenklich für „4+": keine Gewalt/Nacktheit/Glücksspiel-Inhalte. Zu
beachten: „Unrestricted Web Access" = Nein (kein In-App-Browser mit
freiem Web-Zugriff), aber **„User Generated Content"** = Ja (Tandem-Chat,
Profile) → zieht in Apples Fragebogen typischerweise ein Mindestalter
von 17+ nach sich, *außer* wirksame Moderation ist nachgewiesen. Dafür
ist bereits vorhanden (siehe App-Review-Nachweis unten): Melden/Blockieren,
Wortfilter (`CommunityModeration.swift`), keine unmoderierten Freitext-Profile
ohne Report-Möglichkeit. Trotzdem im Formular ehrlich „Enthält
nutzergenerierte Inhalte: Ja" ankreuzen — Apple entscheidet die Alterseinstufung
daraus selbst.

**KI-generierte Inhalte:** Der KI-Chat erzeugt Text, den wir nicht
vorab kontrollieren. Apple verlangt dafür eine klare Kennzeichnung; die
ist umgesetzt: Der Partner heißt überall sichtbar „… (KI)"
(`AIPersona.displayName`), trägt ein Funkel-Symbol statt eines Fotos,
und über dem Chat steht dauerhaft „Du chattest mit einer KI, nicht mit
einem Menschen." Ausgehende Nachrichten laufen zusätzlich durch den
bestehenden Wortfilter (`ContentFilter`); eingehende sind durch die
Sicherheitsfilter des Modells abgedeckt (`guardrailViolation` wird als
`.refused` behandelt). Statt „Melden" gibt es beim KI-Partner „Gespräch neu
starten" — melden ergibt bei einem Bot keinen Sinn.
