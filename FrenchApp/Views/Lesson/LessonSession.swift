import Foundation
import Observation
import SwiftData

enum SessionMode {
    case lesson(CourseLesson)
    case mistakes([MistakeRecord])
}

struct AnswerOutcome {
    let correct: Bool
    /// Richtig bis auf Akzente — zählt als richtig, Feedback weist darauf hin.
    let accentHint: Bool
    let userAnswer: String?
    /// Übersprungen (Sprechaufgabe): zählt weder als richtig noch als falsch.
    var skipped = false

    init(correct: Bool, accentHint: Bool = false, userAnswer: String? = nil) {
        self.correct = correct
        self.accentHint = accentHint
        self.userAnswer = userAnswer
    }

    static let skipped: AnswerOutcome = {
        var outcome = AnswerOutcome(correct: false)
        outcome.skipped = true
        return outcome
    }()
}

/// Ein Schritt der Sitzung: eine Übung und warum sie gerade dran ist.
struct SessionStep: Identifiable {
    enum Role: Equatable {
        /// Altes Wort vor der Lektion, zählt nur im Vokabeltraining.
        case warmUp
        /// Übung der Lektion — ihr Ergebnis zählt.
        case lesson
        /// Eine falsch gelöste Übung kommt am Ende nochmal (1. oder 2. Wiederholung).
        case retry(Int)
    }

    let exercise: RuntimeExercise
    let role: Role

    /// Eindeutig auch, wenn dieselbe Übung direkt nacheinander wiederkommt —
    /// sonst behielte die Ansicht die alte Antwort.
    var id: String {
        if case .retry(let attempt) = role { return "\(exercise.id)#nochmal\(attempt)" }
        return exercise.id
    }
}

/// Ablaufsteuerung einer Lernsequenz (Spec Screen 3):
/// Aufwärmen, Übungen nacheinander mit sofortigem Feedback, falsche Übungen am Ende
/// nochmal, zum Schluss Fortschritt + SRS-Einspeisung.
@Observable
final class LessonSession {
    /// So oft kommt eine falsch gelöste Übung höchstens wieder.
    static let maxRetries = 2

    struct Feedback {
        let correct: Bool
        let accentHint: Bool
        let correctAnswer: String
        let explanation: String?
        /// Vorlesbare Lösung (Lernsprache) für den Lautsprecher im Banner.
        var audio: SpeechText?
        /// Falsch gelöst — die Übung kommt am Ende der Lektion nochmal.
        var comesBack = false

        init(
            correct: Bool,
            accentHint: Bool,
            correctAnswer: String,
            explanation: String?,
            audio: SpeechText? = nil,
            comesBack: Bool = false
        ) {
            self.correct = correct
            self.accentHint = accentHint
            self.correctAnswer = correctAnswer
            self.explanation = explanation
            self.audio = audio
            self.comesBack = comesBack
        }
    }

    struct Summary {
        var correctCount = 0
        var total = 0
        var newWordsEnrolled: [VocabItem] = []
        var mistakes = 0
        var nextLessonTitle: String?
        /// Filou ist am Ziel dieses Niveaus angekommen, die Grammatik fehlt noch:
        /// das nächste Niveau wartet auf das Schweinchen.
        var waitingLevel: CEFRLevel?
        var missingGrammar = 0
        /// Als Nächstes käme der Treffpunkt, aber diese Stationen fehlen noch.
        var missingStations: [GrammarRule] = []
        /// Treffpunkt gespielt: geschafft oder nicht (nil bei anderen Lektionen).
        var checkpointPassed: Bool?
        /// Einheit des gerade geschafften Treffpunkts (Postkarte, KI-Gespräch).
        var finishedUnit: CourseUnit?

        var score: Double { total > 0 ? Double(correctCount) / Double(total) : 0 }
    }

    enum Phase { case active, finished }

    let mode: SessionMode
    private let content: ContentStore
    private let factory: ExerciseFactory

    /// Die Übungen der Lektion (bzw. die zu übenden Fehler) — ohne Aufwärmen und ohne
    /// Wiederholungen. Sie bestimmen die Punktzahl.
    private(set) var exercises: [RuntimeExercise] = []
    /// Alles, was gespielt wird, in Reihenfolge: Aufwärmen, Übungen, Wiederholungen.
    private(set) var steps: [SessionStep] = []
    private(set) var index = 0
    private(set) var phase: Phase = .active
    private(set) var feedback: Feedback?
    private(set) var summary = Summary()

    /// Erster Versuch je Übung — nur der zählt für Punktzahl und Fehlerprotokoll.
    private var outcomes: [String: AnswerOutcome] = [:]
    /// Antwort auf den laufenden Schritt, bis `advance` sie verarbeitet.
    private var pendingOutcome: AnswerOutcome?
    /// Für den Fehler-Übungsmodus: Referenz → zugehörige Protokolleinträge.
    private var recordsByRef: [ExerciseRef: [MistakeRecord]] = [:]

    /// `presentVocab: false` überspringt die Vorstellkarten (Wiederholung einer
    /// geschafften Lektion, auf Wunsch). `warmUp`: alte Wörter vor der Lektion,
    /// siehe `WarmUp.exercises`.
    init(
        mode: SessionMode,
        content: ContentStore = .shared,
        presentVocab: Bool = true,
        warmUp: [RuntimeExercise] = []
    ) {
        self.mode = mode
        self.content = content
        self.factory = ExerciseFactory(content: content)

        switch mode {
        case .lesson(let lesson):
            self.exercises = factory.exercises(for: lesson, presentingVocab: presentVocab)
        case .mistakes(let records):
            var built: [RuntimeExercise] = []
            var seen = Set<ExerciseRef>()
            for record in records where record.resolvedAt == nil {
                let ref = ExerciseRef(
                    lessonID: record.lessonID,
                    exerciseIndex: record.exerciseIndex,
                    subIndex: record.subIndex
                )
                recordsByRef[ref, default: []].append(record)
                guard !seen.contains(ref) else { continue }
                seen.insert(ref)
                if let exercise = factory.exercise(for: ref) {
                    built.append(exercise)
                }
            }
            self.exercises = built.shuffled()
        }
        // Ohne Lektionsübungen auch kein Aufwärmen: Die Ansicht zeigt dann den Hinweis.
        self.steps = (exercises.isEmpty ? [] : warmUp).map { SessionStep(exercise: $0, role: .warmUp) }
            + exercises.map { SessionStep(exercise: $0, role: .lesson) }
    }

    var currentStep: SessionStep? {
        steps.indices.contains(index) ? steps[index] : nil
    }

    var current: RuntimeExercise? { currentStep?.exercise }

    var progress: Double {
        if phase == .finished { return 1 }
        return steps.isEmpty ? 0 : Double(index) / Double(steps.count)
    }

    /// „7/31“; in der Wiederholung am Ende „1/3“ nur über die Wiederholungen, damit
    /// die Gesamtzahl nicht bei jedem Fehler wächst.
    var counter: String {
        let planned = steps.filter { if case .retry = $0.role { return false } else { return true } }.count
        if index < planned { return "\(index + 1)/\(planned)" }
        return "\(index - planned + 1)/\(steps.count - planned)"
    }

    var isLessonMode: Bool {
        if case .lesson = mode { return true }
        return false
    }

    // MARK: - Ablauf

    func record(_ outcome: AnswerOutcome) {
        // Vorstellkarten haben keine Antwort — „Weiter“ ruft direkt `advance`.
        guard let step = currentStep, feedback == nil, step.exercise.kind.isScored else { return }
        let exercise = step.exercise
        pendingOutcome = outcome
        if step.role == .lesson { outcomes[exercise.id] = outcome }

        let explanation: String?
        switch exercise.kind {
        case .multipleChoice(let mc): explanation = mc.explanation
        case .textInput(let input): explanation = input.feedbackNote ?? input.translation ?? input.hint
        case .wordOrder(let order): explanation = order.de
        case .roleplay(let turn): explanation = turn.correctLine.translation
        case .speak(let speak): explanation = speak.isRole ? nil : speak.lines.first?.translation
        case .matching, .vocabCard, .scene, .tip: explanation = nil
        }

        feedback = Feedback(
            correct: outcome.correct,
            accentHint: outcome.accentHint,
            correctAnswer: correctAnswerText(for: exercise),
            explanation: explanation,
            audio: exercise.kind.feedbackAudio,
            comesBack: !outcome.correct && nextRetry(after: step) != nil
        )
    }

    /// Überspringt die laufende Aufgabe ohne Wertung (Sprechen ohne Mikrofon).
    func skip(context: ModelContext, now: Date = .now) {
        guard let step = currentStep, feedback == nil else { return }
        if step.role == .lesson { outcomes[step.exercise.id] = .skipped }
        advance(context: context, now: now)
    }

    func advance(context: ModelContext, now: Date = .now) {
        if let step = currentStep, let outcome = pendingOutcome {
            if step.role == .warmUp {
                applyWarmUp(step.exercise, outcome: outcome, context: context, now: now)
            } else if !outcome.correct, let retry = nextRetry(after: step) {
                steps.append(retry)
            }
        }
        pendingOutcome = nil
        feedback = nil
        if index + 1 < steps.count {
            index += 1
        } else {
            finalize(context: context, now: now)
            phase = .finished
        }
    }

    /// Die Wiederholung einer falsch gelösten Lektionsübung, neu gemischt. `nil` beim
    /// Aufwärmen (das Wort kommt übers Training wieder), in „Fehler üben“ (der Eintrag
    /// bleibt einfach offen) und nach `maxRetries` Wiederholungen.
    private func nextRetry(after step: SessionStep) -> SessionStep? {
        guard isLessonMode else { return nil }
        let attempt: Int
        switch step.role {
        case .warmUp: return nil
        case .lesson: attempt = 1
        case .retry(let previous): attempt = previous + 1
        }
        guard attempt <= Self.maxRetries else { return nil }
        let exercise = factory.exercise(for: step.exercise.ref) ?? step.exercise
        return SessionStep(exercise: exercise, role: .retry(attempt))
    }

    /// Ein aufgewärmtes Wort zählt wie eine Karte im Vokabeltraining.
    private func applyWarmUp(_ exercise: RuntimeExercise, outcome: AnswerOutcome, context: ModelContext, now: Date) {
        guard let vocabID = exercise.vocabID else { return }
        let id = content.srsID(for: vocabID)
        guard let state = SRSService.fetchStates(context: context).first(where: { $0.vocabID == id }) else { return }
        SRSService.apply(grade: WarmUp.grade(for: outcome), to: state, context: context, now: now)
    }

    private func correctAnswerText(for exercise: RuntimeExercise) -> String {
        switch exercise.kind {
        case .multipleChoice(let mc): return mc.correctAnswer
        case .textInput(let input): return input.fullSolution
        case .wordOrder(let order): return order.tokens.joined(separator: " ")
        case .roleplay(let turn): return turn.correctLine.text
        case .matching, .vocabCard, .scene, .tip, .speak: return exercise.answerSummary
        }
    }

    // MARK: - Abschluss

    private func finalize(context: ModelContext, now: Date = .now) {
        // Karten und Übersprungenes zählen weder als richtig noch als Fehler.
        let scored = exercises.filter { $0.kind.isScored && outcomes[$0.id]?.skipped != true }
        summary.total = scored.count
        summary.correctCount = scored.filter { outcomes[$0.id]?.correct == true }.count
        let wrong = scored.filter { outcomes[$0.id]?.correct != true }
        summary.mistakes = wrong.count

        switch mode {
        case .lesson(let lesson):
            finalizeLesson(lesson, wrong: wrong, context: context, now: now)
        case .mistakes:
            finalizeMistakePractice(context: context, now: now)
        }
    }

    private func finalizeLesson(
        _ lesson: CourseLesson,
        wrong: [RuntimeExercise],
        context: ModelContext,
        now: Date
    ) {
        // Fortschritt speichern (bester Score bleibt erhalten).
        let descriptor = FetchDescriptor<LessonProgress>()
        let existing = ((try? context.fetch(descriptor)) ?? []).first { $0.lessonID == lesson.id }
        if let existing {
            existing.completedAt = now
            existing.bestScore = max(existing.bestScore, summary.score)
            existing.timesCompleted += 1
        } else {
            context.insert(LessonProgress(lessonID: lesson.id, completedAt: now, bestScore: summary.score))
        }

        // Neue Vokabeln in den SRS-Pool (Spec §3) — unter der richtungs-
        // präfixierten ID, damit beide Kurse getrennte Lernstände haben.
        SRSService.enroll(vocabIDs: lesson.newVocab.map { content.srsID(for: $0) }, context: context, now: now)
        summary.newWordsEnrolled = lesson.newVocab.compactMap { content.vocab($0) }

        // Fehler protokollieren + SRS-Zustand der betroffenen Vokabel zurücksetzen.
        for exercise in wrong {
            context.insert(MistakeRecord(
                lessonID: exercise.ref.lessonID,
                exerciseIndex: exercise.ref.exerciseIndex,
                subIndex: exercise.ref.subIndex,
                vocabID: exercise.vocabID,
                prompt: exercise.promptSummary,
                correctAnswer: exercise.answerSummary,
                timestamp: now
            ))
            if let vocabID = exercise.vocabID {
                SRSService.resetForMistake(vocabID: content.srsID(for: vocabID), context: context, now: now)
            }
        }

        if lesson.isCheckpoint {
            // Zählt auch, wenn ein früherer Lauf schon gut genug war.
            let best = max(existing?.bestScore ?? 0, summary.score)
            summary.checkpointPassed = Checkpoint.isPassed(best)
            if Checkpoint.isPassed(best) { summary.finishedUnit = content.unitByLessonID[lesson.id] }
        }

        if let next = content.lesson(after: lesson) {
            // Die gerade gespeicherte Lektion zählt mit, auch wenn der Fetch sie noch
            // nicht sieht (ungespeichertes Insert) — daher als lose Kopie dazunehmen.
            let lessons = ((try? context.fetch(FetchDescriptor<LessonProgress>())) ?? [])
                + [LessonProgress(lessonID: lesson.id, completedAt: now, bestScore: summary.score)]
            let grammar = (try? context.fetch(FetchDescriptor<GrammarProgress>())) ?? []
            let certificates = (try? context.fetch(FetchDescriptor<EarnedCertificate>())) ?? []
            let snapshot = ProgressSnapshot(
                progress: lessons,
                grammar: grammar,
                earnedLevels: Set(certificates.filter { $0.direction == content.direction }.compactMap(\.level)),
                content: content
            )
            if summary.checkpointPassed == false {
                // Noch nicht geschafft: Es geht erst danach weiter.
            } else if let level = snapshot.levelGate(before: next), !snapshot.isLevelFinished(level) {
                summary.waitingLevel = level
                summary.missingGrammar = snapshot.missingGrammar(level).count
            } else if !snapshot.isCompleted(next.id), !snapshot.missingStations(for: next).isEmpty {
                summary.missingStations = snapshot.missingStations(for: next)
            } else {
                summary.nextLessonTitle = next.title
            }
        }
    }

    private func finalizeMistakePractice(context: ModelContext, now: Date) {
        for exercise in exercises {
            guard outcomes[exercise.id]?.correct == true else { continue }
            for record in recordsByRef[exercise.ref] ?? [] {
                record.resolvedAt = now
            }
        }
    }
}
