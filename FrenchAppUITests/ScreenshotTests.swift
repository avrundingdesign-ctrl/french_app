import XCTest

/// Erzeugt den Screenshot-Satz für App Store Connect — reproduzierbar statt
/// von Hand abfotografiert, damit ein Redesign nicht stillschweigend veraltete
/// Bilder im Store stehen lässt.
///
/// Aufruf (Gerät bestimmt die Auflösung, 6,9″ = iPhone 17 Pro Max):
/// ```
/// xcodebuild test -scheme Screenshots \
///   -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
///   -resultBundlePath /tmp/shots.xcresult
/// xcrun xcresulttool export attachments \
///   --path /tmp/shots.xcresult --output-path docs/screenshots
/// ```
/// Die Dev-Flags schalten Onboarding, Sperren und Premium ab, damit die
/// Bilder die App zeigen und nicht ihre Schlösser.
final class ScreenshotTests: XCTestCase {

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testCaptureStoreScreenshots() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--skip-onboarding",
            "--unlock-all",
            "--premium",
            "--community-demo",
        ]
        app.launch()

        // Der Lernpfad ist der Einstieg — kein Tab-Wechsel nötig.
        XCTAssertTrue(
            app.tabBars.firstMatch.waitForExistence(timeout: 20),
            "App ist nicht bis zur Tab-Leiste gestartet"
        )
        capture(app, named: "01_Lernpfad")

        for (tab, name) in Self.tabs {
            let button = app.tabBars.buttons[tab]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "Tab \(tab) fehlt")
            button.tap()
            // Kurz warten, bis Inhalte geladen und Animationen durch sind —
            // sonst landet ein halb aufgebauter Screen im Store.
            _ = app.staticTexts.firstMatch.waitForExistence(timeout: 5)
            if tab == "Tandem" {
                acceptCommunityRules(app)
                createDemoProfile(app)
            }
            capture(app, named: name)
        }
    }

    /// Vor der Community stehen die Verhaltensregeln. Für den Store wollen wir
    /// dahinter — sonst zeigt der Tandem-Screenshot einen Rechtstext statt der
    /// Partnersuche.
    private func acceptCommunityRules(_ app: XCUIApplication) {
        let accept = app.buttons["Regeln akzeptieren"]
        guard accept.waitForExistence(timeout: 5) else { return }
        let ageToggle = app.switches.firstMatch
        if ageToggle.exists, (ageToggle.value as? String) != "1" {
            ageToggle.tap()
        }
        accept.tap()
        _ = app.staticTexts.firstMatch.waitForExistence(timeout: 5)
    }

    /// Hinter den Regeln steht das leere Profilformular. Für den Store legen
    /// wir im Demo-Modus schnell ein Profil an, damit der Screenshot die
    /// Partnersuche zeigt statt leerer Eingabefelder. Schlägt einer der
    /// Schritte fehl, bleibt es beim Formular — der Test scheitert daran
    /// nicht, weil die Screenshots sonst gar nicht erst entstünden.
    private func createDemoProfile(_ app: XCUIApplication) {
        let nameField = app.textFields["Dein Name"]
        guard nameField.waitForExistence(timeout: 5) else { return }
        nameField.tap()

        // Beim ersten Tastatur-Einblenden zeigt iOS ein Tutorial-Overlay
        // („Type … on the same keyboard"). Das landet sonst im Screenshot.
        let keyboardTutorial = app.buttons["Continue"]
        if keyboardTutorial.waitForExistence(timeout: 3) {
            keyboardTutorial.tap()
        }

        nameField.typeText("Camille")

        let save = app.buttons["Profil speichern"]
        guard save.waitForExistence(timeout: 3) else { return }
        save.tap()
        // Nach dem Speichern kommt die Partnersuche — das ist der Screen,
        // der ins Store-Listing gehört.
        _ = app.staticTexts.firstMatch.waitForExistence(timeout: 10)
        sleep(2)
    }

    private static let tabs: [(String, String)] = [
        ("Training", "02_Training"),
        ("Grammatik", "03_Grammatik"),
        ("Tandem", "04_Tandem"),
        ("Profil", "05_Profil"),
    ]

    private func capture(_ app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
