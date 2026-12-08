import XCTest
@testable import FrenchApp

/// KI-Gesprächspartner: Persona/Prompt, Dienstauswahl und Verlauf.
///
/// Läuft komplett ohne Netz — und zwar nicht mehr, weil ein Stub davorsteht,
/// sondern weil es keinen Netzpfad mehr gibt: Der Partner antwortet
/// ausschließlich über Apples On-Device-Modell.
final class AIPartnerTests: XCTestCase {

    // MARK: - Persona & Prompt

    func testPersonaWritesInLearningLanguageNotNativeLanguage() {
        // Deutscher Lerner: Die KI schreibt Französisch, übersetzt wird nach Deutsch.
        let persona = AIPersona(language: .french, level: .a1)
        XCTAssertEqual(persona.language, .french)
        XCTAssertEqual(persona.viewerNativeLanguage, .german)
        XCTAssertTrue(persona.displayName.contains("(KI)"), "KI muss überall gekennzeichnet sein")
    }

    func testSystemPromptCarriesLanguageAndLevel() {
        let prompt = AIPersona(language: .french, level: .b1).systemPrompt
        XCTAssertTrue(prompt.contains("Französisch"))
        XCTAssertTrue(prompt.contains("B1"))
        XCTAssertTrue(prompt.contains("AUSSCHLIESSLICH"), "Sprachbindung muss im Prompt stehen")
        XCTAssertTrue(
            prompt.contains("Gib nur die Chat-Antwort aus"),
            "Ohne Thinking sonst Gefahr, dass Überlegungen in der Antwort landen"
        )
    }

    func testLevelChangesPromptGuidance() {
        let a1 = AIPersona(language: .french, level: .a1).systemPrompt
        let b2 = AIPersona(language: .french, level: .b2).systemPrompt
        XCTAssertNotEqual(a1, b2)
        XCTAssertTrue(a1.contains("Präsens"))
        XCTAssertTrue(b2.contains("idiomatische"))
    }

    func testStartersExistForEveryLevel() {
        for language in TandemLanguage.allCases {
            for level in CEFRLevel.allCases {
                let starters = AIPersona(language: language, level: level).starters
                XCTAssertFalse(starters.isEmpty, "\(language.label)/\(level.rawValue) ohne Einstiege")
            }
        }
    }

    // MARK: - Verlauf im Prompt

    func testConversationPromptCarriesRecentHistory() {
        let history = [
            message("Bonjour", from: "me"),
            message("Salut ! Ça va ?", from: AIPartnerIdentity.profileID),
        ]
        let prompt = AppleAIPartnerService.conversationPrompt(history: history, persona: persona)
        XCTAssertTrue(prompt.contains("Bonjour"))
        XCTAssertTrue(prompt.contains("Salut ! Ça va ?"))
        XCTAssertTrue(prompt.contains(persona.name), "Die KI-Züge müssen ihr zugeordnet sein")
    }

    func testConversationPromptIsCappedAtHistoryLimit() {
        let history = (0..<(AppleAIPartnerService.historyLimit + 10)).map {
            message("Nachricht \($0)", from: "me")
        }
        let prompt = AppleAIPartnerService.conversationPrompt(history: history, persona: persona)
        XCTAssertFalse(prompt.contains("Nachricht 0"), "Alte Züge fallen aus dem Kontextfenster")
        XCTAssertTrue(prompt.contains("Nachricht \(AppleAIPartnerService.historyLimit + 9)"))
    }

    func testEmptyHistoryAsksForAnOpening() {
        let prompt = AppleAIPartnerService.conversationPrompt(history: [], persona: persona)
        XCTAssertTrue(prompt.contains("Begrüße"), "Aus dem leeren Chat muss die KI selbst anfangen")
    }

    // MARK: - Fehler

    func testEveryErrorHasReadableText() {
        let cases: [AIPartnerError] = [.refused, .emptyResponse, .server("Test")]
        for error in cases {
            let text = error.errorDescription ?? ""
            XCTAssertFalse(text.isEmpty, "\(error) ohne Meldung")
            XCTAssertFalse(text.contains("HTTP"), "Rohe Codes gehören nicht in den Chat")
        }
    }

    // MARK: - Dienstauswahl

    func testAppleIsTheOnlyRealService() {
        let routing = AIPartnerResolver.resolve(isDemo: false, appleAvailability: .available)
        XCTAssertEqual(routing.source, .apple)
        XCTAssertNotNil(routing.service)
    }

    /// Kein Ausweichen mehr auf einen Fernzugang: Steht Apples Modell nicht
    /// bereit, gibt es keinen Dienst — und damit verlässt kein Chattext das
    /// Gerät.
    func testNoServiceWithoutAppleIntelligence() {
        for availability: AppleAIPartnerService.Availability in
            [.deviceNotEligible, .needsNewerOS, .notEnabled, .modelNotReady] {
            let routing = AIPartnerResolver.resolve(isDemo: false, appleAvailability: availability)
            XCTAssertFalse(routing.source.isUsable, "\(availability) darf keinen Dienst liefern")
            XCTAssertNil(routing.service)
        }
    }

    func testDemoNeedsNothing() {
        let routing = AIPartnerResolver.resolve(isDemo: true, appleAvailability: .needsNewerOS)
        XCTAssertEqual(routing.source, .demo)
        XCTAssertNotNil(routing.service)
    }

    /// Der Kern der Entscheidung „ältere Geräte sehen die Funktion gar nicht":
    /// Nur behebbare Zustände dürfen den KI-Partner sichtbar lassen.
    func testFeatureIsHiddenOnlyWhereItCanNeverWork() {
        XCTAssertFalse(AppleAIPartnerService.Availability.deviceNotEligible.isPossibleOnThisDevice)
        XCTAssertFalse(AppleAIPartnerService.Availability.needsNewerOS.isPossibleOnThisDevice)

        XCTAssertTrue(AppleAIPartnerService.Availability.available.isPossibleOnThisDevice)
        XCTAssertTrue(
            AppleAIPartnerService.Availability.notEnabled.isPossibleOnThisDevice,
            "Ausgeschaltet ist behebbar — der Hinweis muss erreichbar bleiben"
        )
        XCTAssertTrue(
            AppleAIPartnerService.Availability.modelNotReady.isPossibleOnThisDevice,
            "Lädt noch ist eine Frage von Minuten"
        )
    }

    /// Der Hinweis erklärt, was fehlt — und verweist auf nichts, was es nicht
    /// mehr gibt (eigener API-Key, Premium-Freischaltung).
    func testUnavailableHintExplainsWithoutOfferingARemotePath() {
        let routing = AIPartnerResolver.resolve(isDemo: false, appleAvailability: .notEnabled)
        guard case .unavailable(let hint) = routing.source else {
            return XCTFail("Ohne Dienst erwartet: .unavailable")
        }
        XCTAssertTrue(hint.contains("Apple Intelligence"))
        XCTAssertFalse(hint.contains("API-Key"))
        XCTAssertFalse(hint.contains("Premium"))
    }

    /// Kein Quellen-Label darf einen Fernzugang benennen.
    func testNoSourceAdvertisesARemoteService() {
        let sources: [AIPartnerSource] = [.apple, .demo, .unavailable(hint: "")]
        for source in sources {
            XCTAssertFalse(source.label.contains("Claude"))
            XCTAssertFalse(source.label.contains("API-Key"))
        }
    }

    // MARK: - Verlauf

    func testChatStoreRoundTripAndReset() async {
        let filename = "ai-chat-test-\(UUID().uuidString).json"
        let store = AIChatStore(filename: filename)
        defer { Self.removeStoreFile(filename) }

        var loaded = await store.load()
        XCTAssertTrue(loaded.isEmpty)

        await store.append(message("Bonjour", from: "me"))
        await store.append(message("Salut !", from: AIPartnerIdentity.profileID))

        // Frische Instanz: Der Verlauf muss von der Platte kommen.
        loaded = await AIChatStore(filename: filename).load()
        XCTAssertEqual(loaded.count, 2)
        XCTAssertEqual(loaded.first?.text, "Bonjour")
        XCTAssertEqual(loaded.last?.senderProfileID, AIPartnerIdentity.profileID)

        await store.reset()
        let afterReset = await AIChatStore(filename: filename).load()
        XCTAssertTrue(afterReset.isEmpty)
    }

    func testChatStoreCapsStoredMessages() async {
        let filename = "ai-chat-cap-\(UUID().uuidString).json"
        let store = AIChatStore(filename: filename)
        defer { Self.removeStoreFile(filename) }

        for index in 0..<(AIChatStore.storageLimit + 20) {
            await store.append(message("Nachricht \(index)", from: "me"))
        }

        let loaded = await store.load()
        XCTAssertEqual(loaded.count, AIChatStore.storageLimit, "Datei darf nicht endlos wachsen")
        XCTAssertEqual(loaded.last?.text, "Nachricht \(AIChatStore.storageLimit + 19)")
    }

    private static func removeStoreFile(_ filename: String) {
        let manager = FileManager.default
        guard let directory = try? manager.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: false
        ) else { return }
        try? manager.removeItem(at: directory.appendingPathComponent(filename))
    }

    // MARK: - Demo-Dienst

    func testDemoServiceAnswersWithoutNetwork() async throws {
        let service = MockAIPartnerService()
        let reply = try await service.reply(to: [message("Bonjour", from: "me")], as: persona)
        XCTAssertFalse(reply.isEmpty)

        let translation = try await service.translate("Bonjour", from: .french, to: .german)
        XCTAssertTrue(translation.contains("Bonjour"))
    }

    // MARK: - Hilfen

    private var persona: AIPersona { AIPersona(language: .french, level: .a1) }

    private func message(_ text: String, from senderID: String) -> ChatMessage {
        ChatMessage(
            id: UUID().uuidString,
            matchID: AIPartnerIdentity.matchID,
            senderProfileID: senderID,
            text: text,
            language: .french,
            sentAt: .now
        )
    }
}
