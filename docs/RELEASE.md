# Release-Anleitung (App Store)

Was im Repo erledigt ist, steht unten unter „Erledigt". Diese Datei ist die
Liste der Schritte, die **nur außerhalb des Codes** gehen — Apple-Portale,
Dashboards, echte Geräte.

Stand: 2026-08-01, Branch `v2_Online`.

---

## 1. Apple Developer Portal

- [ ] **App-ID prüfen** (`design.avrunding.frenchapp`, Team `8698DN5A64`) —
      Capabilities: iCloud (CloudKit), Push Notifications, In-App Purchase.
      **App Attest wird nicht mehr gebraucht** (der Proxy ist raus) — eine
      bereits gesetzte Capability schadet nicht, das Entitlement ist weg.
- [ ] **CloudKit-Container** `iCloud.design.avrunding.frenchapp` existiert.

## 2. CloudKit-Schema nach Production deployen ⚠️

Ohne diesen Schritt funktioniert die Tandem-Community in der Store-Version
**gar nicht** — die Record-Typen existieren dort schlicht nicht.

- [ ] CloudKit Console → Container wählen → **Deploy Schema to Production**
- [ ] Indizes aus `docs/V2_ONLINE.md` in Production gegenprüfen
      (u. a. `Block.blockerID`, `Block.blockedID`)
- [ ] Danach: Profil anlegen, Match, Nachricht, Melden, Blockieren,
      Profil löschen — einmal komplett auf einem echten Gerät durchspielen.

## 3. In-App-Kauf anlegen

- [ ] App Store Connect → Monetarisierung → In-App-Käufe → **Nicht
      verbrauchbar**
- [ ] Produkt-ID exakt `design.avrunding.frenchapp.premium`
      (steht in `PremiumStore.productID` — Tippfehler = tote Paywall)
- [ ] Familienfreigabe **an**, Preis festlegen
- [ ] Anzeigename/Beschreibung: aus `Configuration.storekit` übernehmen —
      dort steht der Text, der zum echten Gating passt (nur B2-Pakete)
- [ ] Review-Screenshot für den Kauf hochladen (Apple verlangt einen)
- [ ] **Sandbox-Kauf auf echtem Gerät testen** — inklusive
      „Käufe wiederherstellen"

> Solange das Produkt nicht „Bereit zur Übermittlung" ist, liefert
> `Product.products(for:)` nichts und der Kaufen-Button bleibt deaktiviert.
> Genau das würde der Reviewer sehen.

## 4. Datenschutzerklärung auf trin.studio kürzen ⚠️

Der KI-Partner läuft seit dem Umbau **ausschließlich** on-device über Apple
Intelligence. Kein eigener API-Key, kein Proxy, kein Anthropic, kein
CloudFlare. Auf Geräten ohne Apple Intelligence erscheint die Funktion gar
nicht — Tandem mit echten Menschen funktioniert dort unverändert.

Die Erklärung auf `https://trin.studio/datenschutz.html` beschreibt aber noch
den alten Zustand. Falsche Angaben sind hier schlimmer als fehlende:

- [ ] Abschnitt zu **Anthropic** streichen
- [ ] Abschnitt zu **CloudFlare** streichen
- [ ] Stattdessen ein Satz: Der KI-Gesprächspartner rechnet auf dem Gerät
      (Apple Intelligence); es werden dafür keine Daten übertragen.
- [ ] Mikrofon/Spracherkennung und In-App-Kauf bleiben unverändert drin

## 5. App Store Connect: Metadaten

- [ ] **Privacy Nutrition Labels** — Vorlage in `docs/APP_PRIVACY.md`.
      Muss zum Privacy-Manifest (`FrenchApp/Resources/PrivacyInfo.xcprivacy`)
      passen.
- [ ] **Altersfreigabe-Fragebogen** — „Nutzergenerierte Inhalte: Ja",
      „Uneingeschränkter Web-Zugriff: Nein". Moderation (Filter, Melden,
      Blockieren, Regeln-Zustimmung) im Formular angeben.
- [ ] **Datenschutz-URL:** `https://trin.studio/datenschutz.html`
- [ ] **Support-URL:** `https://trin.studio/#kontakt`
- [ ] Beschreibung, Keywords, Kategorie (Bildung), Screenshots (siehe unten)
- [ ] Export-Compliance: keine nicht-ausgenommene Verschlüsselung
      (steht bereits als `ITSAppUsesNonExemptEncryption: false` in der Plist)

**Ehrlich beschreiben, was drin ist:** Französisch-Kurs A1–B2 mit Prüfungen
A1–C1; der Deutsch-Kurs für Frankophone geht bis B1 und hat Prüfungen für
A1/A2. Die französische Oberfläche ist erst teilweise übersetzt.

## 6. Screenshots

Erzeugen (6,9″-Pflichtset, iPhone 17 Pro Max = 1320 × 2868):

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodegen generate
rm -rf /tmp/shots.xcresult /tmp/shotexport
xcodebuild test -scheme Screenshots \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
  -resultBundlePath /tmp/shots.xcresult
xcrun xcresulttool export attachments \
  --path /tmp/shots.xcresult --output-path /tmp/shotexport
# Export legt UUID-Dateinamen an — nach den Testnamen umbenennen:
python3 tools/collect_screenshots.py
```

Der aktuelle Satz liegt bereits in `docs/screenshots/` (1320 × 2868):
`01_Lernpfad`, `02_Training`, `03_Grammatik`, `04_Tandem`, `05_Profil`.
Die beiden kleingeschriebenen Dateien (`01_onboarding`, `02_home`) sind die
älteren README-Bilder in anderer Auflösung — nicht hochladen.

- [ ] Bilder sichten und die besten 3–8 hochladen (Apple verlangt mind. eins)
- [ ] Optional dasselbe für 6,5″, falls du das Sortiment bedienen willst

> ⚠️ **Flaggen-Emojis im Tandem-Screenshot:** Der Simulator hat keine
> Schrift für Länderflaggen und zeichnet stattdessen Kästchen (🇫🇷 → ▯▯).
> Auf einem echten Gerät sieht das richtig aus. Für `04_Tandem` also
> entweder von Hand auf dem Gerät abfotografieren (Seite + Lauter drücken)
> oder ein Motiv ohne Flaggen wählen. Die anderen vier sind unauffällig.

## 7. Review-Notes (in ASC ins Feld „Notizen")

Vorschlag zum Kopieren:

```
Testzugang: Es ist kein Login nötig. Der Lernteil startet direkt.

Tandem-Community (Tab „Tandem"):
- Die Anmeldung läuft über die iCloud-Konto des Geräts (CloudKit), es gibt
  kein eigenes Passwort. Bitte am Testgerät bei iCloud angemeldet sein.
- Ohne iCloud-Anmeldung bietet der Screen einen klar gekennzeichneten
  Demo-Modus mit simulierten Beispielprofilen an, damit der Ablauf ohne
  Konto prüfbar ist.
- Vor dem ersten Profil müssen die Verhaltensregeln bestätigt werden.
  Melden und Blockieren finden Sie im Chat oben rechts.

KI-Gesprächspartner:
- Läuft ausschließlich on-device über Apple Intelligence (iOS 26 +
  unterstütztes Gerät). Es werden dafür keine Daten übertragen, es gibt
  keinen Dritt-Dienst und keinen API-Key.
- Auf Geräten ohne Apple Intelligence ist die Funktion bewusst nicht
  vorhanden — sie erscheint dort gar nicht erst in der Liste, statt als
  gesperrter Eintrag herumzustehen. Die Tandem-Community mit echten
  Menschen ist davon unberührt und auf jedem Gerät vollständig nutzbar.
- Der Partner ist überall als KI gekennzeichnet (Name, Symbol, Dauerhinweis
  über dem Chat).

In-App-Kauf:
- Ein Einmalkauf („Premium freischalten") schaltet die B2-Wortschatz-Pakete
  im Tab „Training" frei. Alles andere — kompletter Lernpfad, Prüfungen,
  Vertiefungen, Tandem — ist kostenlos.
```

## 8. Vor dem Archivieren

- [ ] `git checkout main && git merge v2_Online` (Release-Stand liegt auf
      dem Branch)
- [ ] `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` in `project.yml`
      prüfen — die Info.plist zieht beides über Variablen, also **nur dort**
      hochzählen
- [ ] `xcodegen generate && xcodebuild test -scheme FrenchApp` grün
- [ ] Archivieren, hochladen, auf ITMS-Warnungen achten

---

## Erledigt (im Repo)

- Privacy-Manifest `FrenchApp/Resources/PrivacyInfo.xcprivacy`
  (Required-Reason-API `UserDefaults`/CA92.1, Datenarten, kein Tracking)
- Version kommt aus `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION`
  statt doppelt in der Info.plist zu stehen (jetzt 1.0 (1))
- **KI-Partner nur noch on-device** (2026-08-01): eigener API-Key, Proxy,
  App Attest und der Einwilligungs-Screen sind entfernt. Geräte ohne Apple
  Intelligence sehen die Funktion nicht; Tandem mit echten Menschen läuft
  dort unverändert. Damit entfallen Anthropic und CloudFlare als
  Empfänger — und mit ihnen Guideline 5.1.2(i) für diese App.
- Verhaltensregeln + Altersbestätigung vor dem ersten Community-Profil
  (`CommunityRulesView`, versioniert)
- StoreKit-Produkttext an das echte Gating angeglichen; Datenschutz- und
  Nutzungsbedingungen-Link in der Paywall
- UI-Test-Target `Screenshots` für den Store-Screenshot-Satz

## Bewusst offen

- **Unblock-UI:** Blockieren geht, das Aufheben noch nicht. Kein Blocker,
  aber ein spürbarer Mangel — für v1.1.
- **KI-Partner auf älteren Geräten:** bewusst nicht vorhanden. Wer das
  später doch anbieten will, findet den Proxy-Server unversehrt unter
  `server/` und den entfernten Swift-Code in der Git-Historie (Commit vor
  dem Umbau vom 2026-08-01).
- **Französische Oberfläche:** 145 von 385 Texten übersetzt.
- **Deutsch-Kurs:** endet bei B1, Prüfungen nur A1/A2, keine Vertiefungen.
