import SwiftUI

/// Einladung nach dem Treffpunkt: mit der KI über das Thema der Einheit
/// weiterreden. Braucht kein Tandem-Profil.
struct AIInviteButton: View {
    let unit: CourseUnit
    let content: ContentStore

    /// Mehr Wörter sprengen das knappe Kontextfenster des On-Device-Modells.
    static let wordLimit = 40

    @State private var showChat = false

    private var isDemo: Bool { DevFlags.has("--community-demo") }

    private var isVisible: Bool {
        isDemo || AppleAIPartnerService.availability.isPossibleOnThisDevice
    }

    /// Lokales Profil nur für den Chat — wird nirgends gespeichert oder hochgeladen.
    private var profile: CommunityProfile {
        CommunityProfile(
            id: "ai_local_user",
            displayName: "Du",
            nativeLanguage: content.direction == .german ? .french : .german
        )
    }

    private var topic: AITopic {
        let pair = LanguagePair(direction: content.direction)
        var seen = Set<String>()
        let words = unit.lessons
            .flatMap(\.newVocab)
            .compactMap { content.vocab($0) }
            .map { pair.target($0) }
            .filter { seen.insert($0).inserted }
        return AITopic(
            id: unit.id,
            title: unit.title,
            goal: unit.goal ?? unit.title,
            words: Array(words.prefix(Self.wordLimit))
        )
    }

    var body: some View {
        if isVisible {
            let persona = AIPersona(language: profile.learningLanguage, level: unit.level)
            Button {
                showChat = true
            } label: {
                Label("Mit \(persona.displayName) weiterreden", systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.chunkyOutlined())
            .sheet(isPresented: $showChat) {
                NavigationStack {
                    AIChatView(profile: profile, isDemo: isDemo, topic: topic, topicLevel: unit.level)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Schließen") { showChat = false }
                            }
                        }
                }
            }
        }
    }
}
