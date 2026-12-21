import SwiftUI
import SwiftData

/// Lektions-/Übungsseite (Spec Screen 3) und Fehler-Übungsmodus (Screen 8).
struct LessonSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var session: LessonSession
    @State private var showQuitConfirm = false
    private let content: ContentStore

    init(
        mode: SessionMode,
        content: ContentStore = .shared,
        presentVocab: Bool = true,
        warmUp: [RuntimeExercise] = []
    ) {
        self.content = content
        _session = State(initialValue: LessonSession(
            mode: mode, content: content, presentVocab: presentVocab, warmUp: warmUp
        ))
    }

    var body: some View {
        Group {
            if session.exercises.isEmpty {
                emptyState
            } else {
                switch session.phase {
                case .active:
                    activeView
                        .transition(.opacity)
                case .finished:
                    LessonResultView(session: session, content: content) { dismiss() }
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SessionBackdrop())
        .interactiveDismissDisabled()
        #if DEBUG
        .task { await runDemoFlags() }
        #endif
    }

    #if DEBUG
    /// Dev-Flags für Screenshots: `--demo-answer` / `--demo-wrong` beantwortet die
    /// erste Übung, `--demo-result` spielt die Lektion bis zum Ergebnis durch.
    private func runDemoFlags() async {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--demo-result") {
            try? await Task.sleep(for: .seconds(1))
            while session.phase == .active {
                session.record(AnswerOutcome(correct: session.index % 5 != 3))
                session.advance(context: context)
                // Jeder Schritt ein Bild: Sonst stapeln sich die Übergänge, und die Ansicht hängt.
                try? await Task.sleep(for: .milliseconds(20))
            }
        } else if let index = arguments.firstIndex(of: "--demo-skip"), arguments.indices.contains(index + 1),
                  let count = Int(arguments[index + 1]) {
            // Überspringt die ersten Übungen, um einen bestimmten Übungstyp zu zeigen.
            try? await Task.sleep(for: .seconds(0.8))
            for _ in 0..<count where session.phase == .active {
                session.record(AnswerOutcome(correct: true))
                session.advance(context: context)
            }
            if arguments.contains("--demo-answer") || arguments.contains("--demo-wrong") {
                try? await Task.sleep(for: .seconds(0.8))
                session.record(AnswerOutcome(correct: arguments.contains("--demo-answer")))
            }
        } else if arguments.contains("--demo-answer") || arguments.contains("--demo-wrong") {
            try? await Task.sleep(for: .seconds(1.5))
            session.record(AnswerOutcome(correct: arguments.contains("--demo-answer")))
        }
    }
    #endif

    // MARK: - Aktive Übung

    private var activeView: some View {
        VStack(spacing: 0) {
            SessionHeader(
                progress: session.progress,
                counter: session.counter
            ) {
                showQuitConfirm = true
            }
            .padding(.horizontal)
            .padding(.top, 12)

            ScrollViewReader { proxy in
                sessionScroll
                    .environment(\.scrollToEnd) { scrollToEnd(proxy) }
                    .onChange(of: session.currentStep?.id) { followConversation(proxy) }
                    .onChange(of: session.feedback != nil) { followConversation(proxy) }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let feedback = session.feedback {
                FeedbackBanner(feedback: feedback) {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                        session.advance(context: context)
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.78), value: session.feedback != nil)
        .confirmationDialog(
            "Lektion beenden?",
            isPresented: $showQuitConfirm,
            titleVisibility: .visible
        ) {
            Button("Beenden", role: .destructive) { dismiss() }
            Button("Weiterlernen", role: .cancel) {}
        } message: {
            Text("Dein Fortschritt in dieser Lektion geht verloren.")
        }
    }

    private static let endAnchor = "ende"

    /// Im Gespräch wächst der Verlauf nach unten: Die neue Zeile bzw. die Reaktion
    /// soll zu sehen sein. Sonst beginnt jeder Schritt oben.
    private func followConversation(_ proxy: ScrollViewProxy) {
        guard session.currentStep?.exercise.context?.conversation.isEmpty == false else { return }
        scrollToEnd(proxy)
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeOut(duration: 0.35)) { proxy.scrollTo(Self.endAnchor, anchor: .bottom) }
        }
    }

    private var sessionScroll: some View {
            ScrollView {
                if let step = session.currentStep {
                    let exercise = step.exercise
                    VStack(alignment: .leading, spacing: 16) {
                        StepBadge(role: step.role)
                        // Lese-/Hörtext bleibt beim Wechsel zwischen seinen Fragen
                        // stehen; nur die Frage darunter gleitet weiter.
                        if let context = exercise.context {
                            contextView(context)
                                .id(context.key)
                                .transition(.opacity)
                        }
                        exerciseView(exercise)
                            .id(step.id)
                            .transition(.exerciseSlide)
                        Color.clear
                            .frame(height: 1)
                            .id(Self.endAnchor)
                    }
                    .padding()
                }
            }
            .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private func exerciseView(_ exercise: RuntimeExercise) -> some View {
        switch exercise.kind {
        case .multipleChoice(let mc):
            MCExerciseView(exercise: mc) { session.record($0) }
        case .matching(let matching):
            MatchingExerciseView(exercise: matching) { session.record($0) }
        case .textInput(let input):
            TextInputExerciseView(exercise: input, autoFocus: exercise.context?.passage == nil) { session.record($0) }
        case .wordOrder(let order):
            WordOrderExerciseView(exercise: order) { session.record($0) }
        case .vocabCard(let card):
            VocabCardView(card: card, onContinue: advance)
        case .scene(let scene):
            SceneView(scene: scene, level: level, onContinue: advance)
        case .tip(let card):
            TipCardView(card: card, onContinue: advance)
        case .speak(let speak):
            SpeakExerciseView(exercise: speak, level: level, language: content.direction.targetLocaleID) { passed in
                if passed {
                    session.record(AnswerOutcome(correct: true))
                } else {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { session.skip(context: context) }
                }
            }
        case .roleplay(let turn):
            let said = exercise.context?.conversation.last
            RoleplayTurnView(exercise: turn, prompt: said?.isLearner == false ? said : nil, level: level) {
                session.record($0)
            }
        }
    }

    private func advance() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            session.advance(context: context)
        }
    }

    /// Niveau der Lektion (Sprechtempo).
    private var level: CEFRLevel {
        guard case .lesson(let lesson) = session.mode else { return .a1 }
        return content.unitByLessonID[lesson.id]?.level ?? .a1
    }

    @ViewBuilder
    private func contextView(_ context: ExerciseContext) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let intro = context.intro, !intro.isEmpty {
                Text(intro)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let listen = context.listen {
                ListenCard(speech: listen, level: context.level)
            }
            if !context.conversation.isEmpty {
                ConversationView(title: context.passageTitle, lines: context.conversation, level: context.level)
            }
            if let passage = context.passage {
                PassageCard(
                    title: context.passageTitle,
                    passage: passage,
                    speech: context.passageSpeech,
                    level: context.level
                )
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            FoxView(mood: .happy, size: 120)
            Text("Nichts zu üben")
                .font(.title3.weight(.heavy))
            Text("Diese Übungen sind nicht mehr verfügbar.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Schließen") { dismiss() }
                .buttonStyle(.chunky())
        }
        .padding()
    }
}

/// Sagt, warum eine Übung gerade dran ist: Aufwärmen am Anfang, Nochmal am Ende.
/// Normale Lektionsübungen brauchen kein Schild.
private struct StepBadge: View {
    let role: SessionStep.Role

    var body: some View {
        switch role {
        case .warmUp:
            badge("Aufwärmen: Weißt du das noch?", systemImage: "flame.fill", color: Theme.fox)
        case .retry:
            badge("Nochmal, jetzt klappt's", systemImage: "arrow.counterclockwise", color: Theme.warning)
        case .lesson:
            EmptyView()
        }
    }

    private func badge(_ title: LocalizedStringKey, systemImage: String, color: Color) -> some View {
        Label(title, systemImage: systemImage)
            .font(.footnote.weight(.heavy))
            .foregroundStyle(color.edge)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(color.opacity(0.18), in: Capsule())
    }
}

extension AnyTransition {
    /// Übungswechsel: neue Aufgabe gleitet von rechts herein, alte nach links hinaus.
    static var exerciseSlide: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        )
    }
}

// MARK: - Feedback

struct FeedbackBanner: View {
    let feedback: LessonSession.Feedback
    let onContinue: () -> Void

    private var color: Color {
        if feedback.correct {
            return feedback.accentHint ? Theme.warning : Theme.success
        }
        return Theme.danger
    }

    private var title: String {
        if feedback.correct {
            return feedback.accentHint
                ? String(localized: "Richtig — achte auf die Schreibweise!")
                : String(localized: "Richtig!")
        }
        return String(localized: "Leider falsch")
    }

    private var mood: FoxMood {
        if feedback.correct {
            return feedback.accentHint ? .thinking : .happy
        }
        return .oops
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: feedback.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.title2.weight(.black))
                    .foregroundStyle(color)
                    .bounceIn()
                Text(title)
                    .font(.title3.weight(.black))
                    .foregroundStyle(color.edge)
                Spacer()
                if let audio = feedback.audio {
                    SpeakerButton(speech: audio)
                }
            }
            .padding(.trailing, 74)

            if !feedback.correct || feedback.accentHint {
                Text("Richtige Antwort: **\(feedback.correctAnswer)**")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let explanation = feedback.explanation, !explanation.isEmpty {
                Text(explanation)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if feedback.comesBack {
                Label("Kommt am Ende nochmal dran", systemImage: "arrow.counterclockwise")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.secondary)
            }

            Button(action: onContinue) {
                Text("Weiter")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.chunky(color))
            .padding(.top, 2)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous)
                .fill(Theme.surface)
                .overlay {
                    UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous)
                        .fill(color.opacity(0.16))
                }
                .overlay(alignment: .top) {
                    UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous)
                        .stroke(color, lineWidth: 3)
                        .mask(alignment: .top) { Rectangle().frame(height: 26) }
                }
                .ignoresSafeArea(edges: .bottom)
        }
        .background(alignment: .topTrailing) {
            // Filou schaut über den Rand des Banners.
            FoxView(mood: mood, size: 72)
                .offset(x: -14, y: -60)
                .bounceIn(delay: 0.08)
        }
        .onAppear {
            if feedback.correct {
                Haptics.correct()
                SoundFX.play(.correct)
            } else {
                Haptics.wrong()
                SoundFX.play(.wrong)
            }
        }
    }
}

// MARK: - Ergebnis (Spec Screen 9)

struct LessonResultView: View {
    let session: LessonSession
    var content: ContentStore = .shared
    let onDone: () -> Void

    @Query private var progress: [LessonProgress]
    @Query private var grammarProgress: [GrammarProgress]
    @State private var shownScore = 0.0
    @State private var confetti = 0
    @State private var showSpeedRound = false
    /// Einmal nach der ersten Lektion; gemerkt, damit die Bestätigung stehen bleibt.
    @State private var offersReminder = false

    private var summary: LessonSession.Summary { session.summary }

    private var scoreColor: Color {
        summary.score >= 0.8 ? Theme.success : Theme.warning
    }

    private var snapshot: ProgressSnapshot {
        ProgressSnapshot(progress: progress, grammar: grammarProgress, content: content)
    }

    /// Hören & Lesen endet mit der Blitzrunde.
    private var offersSpeedRound: Bool {
        guard case .lesson(let lesson) = session.mode, lesson.kind == .story else { return false }
        return SpeedRound.isAvailable(content: content, snapshot: snapshot)
    }

    private var title: LocalizedStringKey {
        switch summary.checkpointPassed {
        case true?: return "Treffpunkt geschafft!"
        case false?: return "Fast! Noch ein Anlauf"
        case nil: return session.isLessonMode ? "Lektion abgeschlossen!" : "Fehler geübt!"
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                FoxCarView(mood: summary.checkpointPassed == false ? .thinking : .cheer, isDriving: true, size: 190)
                    .padding(.top, 28)
                    .bounceIn()

                Text(title)
                    .font(.title.weight(.black))
                    .multilineTextAlignment(.center)
                    .bounceIn(delay: 0.1)

                ZStack {
                    ProgressRing(progress: shownScore, color: scoreColor, lineWidth: 14)
                        .frame(width: 124, height: 124)
                    VStack(spacing: 0) {
                        CountUpText(value: shownScore * 100, suffix: "%")
                            .font(.system(.title, design: .rounded, weight: .black).monospacedDigit())
                        Text("richtig")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.secondary)
                    }
                }
                .bounceIn(delay: 0.2)

                VStack(alignment: .leading, spacing: 12) {
                    resultRow(
                        icon: "checkmark.circle.fill",
                        color: Theme.success,
                        text: "\(summary.correctCount) von \(summary.total) Übungen richtig"
                    )
                    if summary.mistakes > 0 {
                        resultRow(
                            icon: "arrow.counterclockwise.circle.fill",
                            color: Theme.warning,
                            text: "\(summary.mistakes) \(summary.mistakes == 1 ? "Fehler wandert" : "Fehler wandern") in deine Fehlerwiederholung"
                        )
                    }
                    if !summary.newWordsEnrolled.isEmpty {
                        resultRow(
                            icon: "plus.circle.fill",
                            color: Theme.accent,
                            text: "\(summary.newWordsEnrolled.count) neue Wörter im Vokabeltraining"
                        )
                        FlowLayout(spacing: 6) {
                            ForEach(Array(summary.newWordsEnrolled.enumerated()), id: \.element.id) { index, item in
                                Text(item.fr)
                                    .font(.footnote.weight(.bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Theme.accent.opacity(0.14), in: Capsule())
                                    .bounceIn(delay: 0.5 + Double(index) * 0.04)
                            }
                        }
                    }
                    if summary.checkpointPassed == false {
                        resultRow(
                            icon: "flag.fill",
                            color: Theme.warning,
                            text: "Ab \(Int((Checkpoint.threshold * 100).rounded())) % ist der Treffpunkt geschafft. Dann geht's in die nächste Einheit."
                        )
                    }
                    if !summary.missingStations.isEmpty {
                        resultRow(
                            icon: "person.2.fill",
                            color: Theme.grammar,
                            text: "Als Nächstes kommt der Treffpunkt. Praline fehlt dafür noch: \(summary.missingStations.map(\.title).joined(separator: ", "))"
                        )
                    }
                    if let next = summary.nextLessonTitle {
                        resultRow(
                            icon: "lock.open.fill",
                            color: Theme.fox,
                            text: "Freigeschaltet: \(next)"
                        )
                    }
                    if let level = summary.waitingLevel {
                        resultRow(
                            icon: "flag.checkered",
                            color: Theme.grammar,
                            text: "Filou ist im Ziel von \(level.rawValue)! Jetzt fehlen Praline noch \(summary.missingGrammar) Grammatik-Stationen, dann geht's gemeinsam weiter."
                        )
                    }
                }
                .card()
                .padding(.horizontal)
                .bounceIn(delay: 0.3)

                if let unit = summary.finishedUnit {
                    finishedUnitSection(unit)
                }
                if offersSpeedRound {
                    speedRoundCard
                }
                if offersReminder {
                    ReminderOffer(direction: content.direction)
                        .padding(.horizontal)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                onDone()
            } label: {
                Text(session.isLessonMode ? "Weiterfahren" : "Fertig")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.chunky(Theme.success))
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Theme.background)
        }
        .overlay { ConfettiView(trigger: confetti) }
        .onAppear {
            offersReminder = session.isLessonMode && ReminderOffer.shouldShow
            withAnimation(.easeOut(duration: 1.1).delay(0.35)) {
                shownScore = summary.score
            }
            if summary.score >= 0.5 {
                confetti += 1
            }
            SoundFX.play(.complete)
            Haptics.celebrate()
        }
    }

    /// Belohnung am Treffpunkt: Postkarte und, wo möglich, das KI-Gespräch zum Thema.
    @ViewBuilder
    private func finishedUnitSection(_ unit: CourseUnit) -> some View {
        VStack(spacing: 14) {
            if let postcard = unit.postcard {
                Text("Post für dich!")
                    .font(.title3.weight(.black))
                PostcardView(postcard: postcard, level: unit.level, direction: content.direction)
                    .rotationEffect(.degrees(-1.5))
                    .bounceIn(delay: 0.6)
                Text("Deine Postkarten findest du im Profil.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            AIInviteButton(unit: unit, content: content)
        }
        .padding(.horizontal)
    }

    private var speedRoundCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Blitzrunde", systemImage: "bolt.fill")
                .font(.headline)
            Text("\(SpeedRound.duration) Sekunden, nur Wörter, die du schon kennst. Zählt nicht zur Punktzahl.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button { showSpeedRound = true } label: {
                Text("Blitzrunde spielen")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.chunky(Theme.sun))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .padding(.horizontal)
        .bounceIn(delay: 0.45)
        .fullScreenCover(isPresented: $showSpeedRound) {
            SpeedRoundView(content: content, snapshot: snapshot)
        }
    }

    private func resultRow(icon: String, color: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.body.weight(.bold))
                .foregroundStyle(color)
            Text(text)
                .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Zahl, die beim Animieren sichtbar hochzählt.
struct CountUpText: View, Animatable {
    var value: Double
    var suffix = ""

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value.rounded()))\(suffix)")
    }
}
