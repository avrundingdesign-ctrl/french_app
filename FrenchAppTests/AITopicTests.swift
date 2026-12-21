import XCTest
@testable import FrenchApp

/// KI-Gespräch mit dem Thema einer Einheit.
final class AITopicTests: XCTestCase {
    private let topic = AITopic(
        id: "a1_u1", title: "Bonjour", goal: "Ich kann mich vorstellen", words: ["bonjour", "je m'appelle"]
    )

    func testPromptWithoutTopicStaysAsBefore() {
        let plain = AIPersona(language: .french, level: .a1).systemPrompt

        XCTAssertEqual(plain, AIPersona(language: .french, level: .a1, topic: nil).systemPrompt)
        XCTAssertFalse(plain.contains("Thema dieses Gesprächs"))
    }

    func testPromptWithTopicCarriesGoalAndWords() {
        let plain = AIPersona(language: .french, level: .a1).systemPrompt
        let prompt = AIPersona(language: .french, level: .a1, topic: topic).systemPrompt

        XCTAssertTrue(prompt.hasPrefix(plain))
        XCTAssertTrue(prompt.contains("Thema dieses Gesprächs"))
        XCTAssertTrue(prompt.contains(topic.goal))
        XCTAssertTrue(prompt.contains("bonjour, je m'appelle"))
    }

    func testChatFilenameWithAndWithoutSuffix() {
        XCTAssertEqual(AIChatStore.filename("ai-chat.json", suffix: nil), "ai-chat.json")
        XCTAssertEqual(AIChatStore.filename("ai-chat.json", suffix: "a1_u1"), "ai-chat-a1_u1.json")
        XCTAssertEqual(AIChatStore.filename("ai-chat.json", suffix: "de:a1/u1"), "ai-chat-de_a1_u1.json")
    }
}
