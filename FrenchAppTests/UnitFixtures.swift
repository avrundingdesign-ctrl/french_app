import XCTest
import SwiftData
@testable import FrenchApp

/// Kleine Kurse aus echten Vokabeln, Regeln und Verben mit eigenen Einheiten — plus die
/// Helfer, die mehrere Testklassen brauchen.
enum UnitFixtures {
    static let treffID = "a1_u1_treff"
    static let postcard = PostcardSpec(motif: "sacreCoeur", from: "Léa", fr: "Salut !", de: "Hallo!")
    /// Die Stationen der Einheit a1_u1.
    static let stationIDs = ["g_pronouns", "g_etre", "g_avoir"]

    static var bundle: Bundle { Bundle(for: ContentStore.self) }

    static func real(_ direction: CourseDirection = .french) throws -> ContentStore {
        try ContentStore(bundle: bundle, direction: direction)
    }

    /// Treffpunkt mit zehn Auswahlfragen: Die Punktzahl lässt sich in Zehnteln steuern.
    static var checkpoint: CourseLesson {
        lesson(treffID, title: "Treffpunkt", kind: .checkpoint, exercises: (0..<10).map { mcSentence("Frage \($0)") })
    }

    /// Echte Einheit a1_u1 (l1–l4) mit Treffpunkt und Postkarte, dahinter a1_u2 und a1_u3.
    static func course() throws -> ContentStore {
        let units = try real().units
        func unit(_ id: String) throws -> CourseUnit {
            try XCTUnwrap(units.first { $0.id == id })
        }
        func lessons(_ unit: CourseUnit) -> [CourseLesson] {
            unit.lessons.filter { !$0.isCheckpoint }
        }
        func copy(_ unit: CourseUnit, lessons: [CourseLesson], postcard: PostcardSpec? = nil) -> CourseUnit {
            CourseUnit(id: unit.id, title: unit.title, level: unit.level, icon: unit.icon, postcard: postcard, lessons: lessons)
        }
        let first = try unit("a1_u1")
        let second = try unit("a1_u2")
        let third = try unit("a1_u3")
        return try ContentStore(bundle: bundle, units: [
            copy(first, lessons: Array(lessons(first).prefix(4)) + [checkpoint], postcard: postcard),
            copy(second, lessons: lessons(second)),
            copy(third, lessons: lessons(third)),
        ])
    }

    /// Kurs aus einer einzigen eigenen Einheit.
    static func store(_ lessons: [CourseLesson]) throws -> ContentStore {
        try ContentStore(bundle: bundle, units: [
            CourseUnit(id: "t_u1", title: "Test", level: .a1, icon: nil, lessons: lessons),
        ])
    }

    static func lesson(
        _ id: String,
        title: String? = nil,
        kind: LessonKind? = nil,
        newVocab: [String] = [],
        exercises: [ExerciseSpec] = []
    ) -> CourseLesson {
        CourseLesson(id: id, title: title ?? id, kind: kind, grammar: nil, newVocab: newVocab, exercises: exercises)
    }

    static func mcSentence(_ question: String) -> ExerciseSpec {
        ExerciseSpec(type: .mcSentence, answer: "oui", question: question, distractors: ["non", "merci"])
    }

    /// „Du bist Paul“: auswählen, tippen, auswählen.
    static var roleplay: ExerciseSpec {
        typealias Line = DialogueLineSpec
        typealias Option = RoleplayTurnSpec.Option
        return ExerciseSpec(type: .roleplay, passageTitle: "Im Treppenhaus", role: "Paul", turns: [
            RoleplayTurnSpec(
                speaker: "Madame Martin",
                line: Line(fr: "Bonjour !", de: "Guten Tag!"),
                task: "Grüße zurück.",
                options: [
                    Option(fr: "Bonjour, Madame.", de: "Guten Tag.", correct: true,
                           reaction: Line(fr: "Ça va ?", de: "Geht's gut?")),
                    Option(fr: "Au revoir !", de: "Tschüss!", reaction: Line(fr: "Déjà ?", de: "Schon?")),
                ]
            ),
            RoleplayTurnSpec(
                speaker: "Madame Martin",
                task: "Sag, dass es dir gut geht.",
                typed: .init(
                    fr: "Ça va bien, merci.", de: "Mir geht's gut, danke.",
                    reaction: Line(fr: "Super !", de: "Super!"),
                    wrongReaction: Line(fr: "Pardon ?", de: "Wie bitte?")
                )
            ),
            RoleplayTurnSpec(
                speaker: "Madame Martin",
                line: Line(fr: "Tu t'appelles comment ?", de: "Wie heißt du?"),
                task: "Stell dich vor.",
                options: [
                    Option(fr: "Je m'appelle Paul.", de: "Ich heiße Paul.", correct: true,
                           reaction: Line(fr: "Enchantée !", de: "Freut mich!")),
                    Option(fr: "Merci beaucoup.", de: "Vielen Dank.", reaction: Line(fr: "De rien.", de: "Gern.")),
                ]
            ),
        ])
    }

    /// Frischer Speicher nur für den Test.
    static func container() throws -> ModelContainer {
        let schema = Schema([
            ReviewState.self, ReviewLogEntry.self, LessonProgress.self,
            MistakeRecord.self, UserSettings.self,
            ExamAttempt.self, EarnedCertificate.self, ChallengeProgress.self, GrammarProgress.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: config)
    }

    static func progress(_ ids: [String], score: Double = 1.0) -> [LessonProgress] {
        ids.map { LessonProgress(lessonID: $0, bestScore: score) }
    }

    static func stations(_ ids: [String] = stationIDs, score: Double = 1.0) -> [GrammarProgress] {
        ids.map { GrammarProgress(ruleID: $0, bestScore: score) }
    }
}
