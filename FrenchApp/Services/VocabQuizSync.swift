import Foundation
import SwiftData
import WidgetKit

/// Versorgt das Vokabel-Quiz-Widget mit den Wörtern der aktiven Kursrichtung:
/// abgefragt wird, was schon gelernt ist; als falsche Antworten dienen alle
/// Wörter bis zum erreichten Niveau.
enum VocabQuizSync {
    static func makePool(content: ContentStore, learnedIDs: Set<String>) -> VocabQuizPool {
        let pair = LanguagePair(direction: content.direction)
        let maxLevel = learnedIDs.compactMap { content.vocabLevelByID[$0] }.max() ?? .a1
        let words = content.vocabulary.compactMap { item -> VocabQuizWord? in
            let learned = learnedIDs.contains(item.id)
            let inRange = content.vocabLevelByID[item.id].map { $0 <= maxLevel } ?? false
            guard learned || inRange else { return nil }
            return VocabQuizWord(
                id: item.id,
                prompt: pair.target(item),
                answer: pair.native(item),
                pos: item.pos.rawValue,
                learned: learned
            )
        }
        return VocabQuizPool(direction: content.direction.rawValue, words: words)
    }

    /// Beim Start und beim Wechsel in den Hintergrund: neu gelernte Wörter
    /// landen im Pool. Neu geladen wird das Widget nur, wenn es sonst in der
    /// falschen Sprache fragen würde — die nächste Frage zieht ohnehin aus dem neuen Pool.
    @MainActor
    static func sync(context: ModelContext, store: VocabQuizStore = .shared) {
        guard let settings = try? context.fetch(FetchDescriptor<UserSettings>()).first else { return }
        let content = settings.content
        let states = (try? context.fetch(FetchDescriptor<ReviewState>())) ?? []
        let learned = Set(states.compactMap { content.vocab(forReviewID: $0.vocabID)?.id })
        if store.savePool(makePool(content: content, learnedIDs: learned)) {
            WidgetCenter.shared.reloadTimelines(ofKind: VocabQuizStore.widgetKind)
        }
    }
}
