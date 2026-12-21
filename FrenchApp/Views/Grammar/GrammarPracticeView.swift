import SwiftUI
import SwiftData

/// Grammatik-Training mit sofortigem Feedback. Zwei Modi:
/// - **Training** (`rules:`): gemischt über Themen, ohne Auswirkung auf den Fortschritt.
/// - **Station** (`station:`): eine Regel auf der Grammatik-Straße. Der beste Lauf wird
///   als `GrammarProgress` gespeichert; ab `GrammarMastery.threshold` ist die Station
///   gemeistert und Praline fährt weiter. Mit `refresh` ist es die kurze Runde einer
///   schon geschafften Station: Sie verschiebt nur den nächsten Auffrisch-Termin.
struct GrammarPracticeView: View {
    let rules: [GrammarRule]
    var content: ContentStore = .shared
    var title = String(localized: "Grammatik-Training")
    /// Gesetzt im Stationsmodus: die Regel, deren Ergebnis gespeichert wird.
    var station: GrammarRule?
    var isRefresh = false

    init(rules: [GrammarRule], content: ContentStore = .shared, title: String = String(localized: "Grammatik-Training")) {
        self.rules = rules
        self.content = content
        self.title = title
        self.station = nil
    }

    init(station rule: GrammarRule, content: ContentStore = .shared, refresh: Bool = false) {
        self.rules = [rule]
        self.content = content
        self.title = rule.title
        self.station = rule
        self.isRefresh = refresh
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var exercises: [RuntimeExercise] = []
    @State private var built = false
    @State private var index = 0
    @State private var feedback: LessonSession.Feedback?
    @State private var correctCount = 0
    @State private var mistakes: [Mistake] = []
    @State private var finished = false
    @State private var showRule = false
    /// Stationsmodus, erster Besuch: erst die Erklärung lesen, dann üben.
    @State private var showIntro = false
    /// Erklärung während der Runde (Knopf in der Kopfzeile).
    @State private var showRuleSheet = false
    /// Stand nach der Auffrischrunde (nächster Termin fürs Ergebnis).
    @State private var refreshed: GrammarProgress?

    private struct Mistake: Identifiable {
        let id: String
        let prompt: String
        let answer: String
    }

    private var current: RuntimeExercise? {
        exercises.indices.contains(index) ? exercises[index] : nil
    }

    private var score: Double {
        exercises.isEmpty ? 0 : Double(correctCount) / Double(exercises.count)
    }

    var body: some View {
        Group {
            if showIntro, let station {
                introView(station)
            } else if let exercise = current, !finished {
                activeView(exercise)
            } else if built {
                finishedView
            }
        }
        .background(SessionBackdrop())
        .interactiveDismissDisabled()
        .onAppear {
            guard !built else { return }
            built = true
            buildSession()
            showIntro = station.map { !hasVisited($0) } ?? false
            #if DEBUG
            runDemoFlags()
            #endif
        }
        .sheet(isPresented: $showRuleSheet) {
            if let rule = station ?? rules.first {
                ruleSheet(rule)
            }
        }
    }

    /// Schon einmal an dieser Station gewesen? Dann startet die Runde direkt.
    private func hasVisited(_ rule: GrammarRule) -> Bool {
        let ruleID = rule.id
        let descriptor = FetchDescriptor<GrammarProgress>(predicate: #Predicate { $0.ruleID == ruleID })
        return ((try? modelContext.fetchCount(descriptor)) ?? 0) > 0
    }

    // MARK: - Erst lesen, dann üben

    private func introView(_ rule: GrammarRule) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.heavy))
                        .foregroundStyle(Color.secondary)
                }
                Text("Erst lesen, dann üben")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(Theme.grammar)
                Spacer()
            }
            .padding(.horizontal)
            .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(rule.title)
                        .font(.title2.weight(.heavy))
                    GrammarExplanationContent(rule: rule, content: content)
                }
                .padding()
                .padding(.bottom, 80)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                withAnimation { showIntro = false }
            } label: {
                Text("Los geht's: \(exercises.count) Aufgaben")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.chunky(Theme.grammar))
            .padding(.horizontal)
            .padding(.top, 12)
            .padding(.bottom, 8)
            // Deckend: Der Text darf unter dem Knopf nicht durchscheinen.
            .background(Theme.background.ignoresSafeArea(edges: .bottom))
        }
    }

    private func ruleSheet(_ rule: GrammarRule) -> some View {
        NavigationStack {
            ScrollView {
                GrammarExplanationContent(rule: rule, content: content)
                    .padding()
            }
            .background(Theme.background)
            .navigationTitle(rule.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { showRuleSheet = false }
                }
            }
        }
    }

    private func buildSession() {
        let practice = GrammarPractice(content: content)
        let count = isRefresh ? GrammarRefresh.sessionSize : GrammarMastery.sessionSize
        exercises = practice.session(rules: rules, count: count, completedLessons: completedLessons())
        if exercises.isEmpty {
            // Sicherheitsnetz (z. B. Dev-Flag --unlock-all ohne Fortschritt).
            exercises = practice.session(rules: rules, count: count)
        }
        index = 0
        correctCount = 0
        mistakes = []
        feedback = nil
        finished = exercises.isEmpty
        showRule = false
    }

    /// Abgeschlossene Lektionen — die Station nimmt nur Übungen mit bekanntem Wortschatz.
    private func completedLessons() -> Set<String>? {
        if ProgressSnapshot.unlockAllOverride { return nil }
        let progress = (try? modelContext.fetch(FetchDescriptor<LessonProgress>())) ?? []
        return Set(progress.map(\.lessonID))
    }

    #if DEBUG
    /// `--demo-station-result [score]`: springt direkt zum Ergebnis (für Screenshots).
    private func runDemoFlags() {
        let arguments = ProcessInfo.processInfo.arguments
        // `--skip-station-intro`: direkt in die Runde (Screenshots der Aufgaben).
        if arguments.contains("--skip-station-intro") || arguments.contains("--demo-station-result") {
            showIntro = false
        }
        guard let flag = arguments.firstIndex(of: "--demo-station-result"), !exercises.isEmpty else { return }
        let ratio = arguments.indices.contains(flag + 1) ? Double(arguments[flag + 1]) ?? 1 : 1
        correctCount = Int((Double(exercises.count) * ratio).rounded())
        mistakes = exercises.dropFirst(correctCount).map {
            Mistake(id: $0.id, prompt: $0.promptSummary, answer: $0.answerSummary)
        }
        finish()
    }
    #endif

    private func activeView(_ exercise: RuntimeExercise) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.heavy))
                        .foregroundStyle(Color.secondary)
                }
                ChunkyProgressBar(
                    value: exercises.isEmpty ? 0 : Double(index) / Double(exercises.count),
                    color: station != nil ? Theme.grammar : Theme.accent
                )
                Text("\(index + 1)/\(exercises.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if rules.count == 1 {
                    Button {
                        showRuleSheet = true
                    } label: {
                        Image(systemName: "book.fill")
                            .font(.body.weight(.heavy))
                            .foregroundStyle(Theme.grammar)
                    }
                    .accessibilityLabel("Regel nachlesen")
                }
            }
            .padding(.horizontal)
            .padding(.top, 12)

            ScrollView {
                exerciseView(exercise)
                    .id(exercise.id)
                    .padding()
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            if let feedback {
                FeedbackBanner(feedback: feedback) {
                    self.feedback = nil
                    if index + 1 >= exercises.count {
                        finish()
                    } else {
                        withAnimation { index += 1 }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func exerciseView(_ exercise: RuntimeExercise) -> some View {
        switch exercise.kind {
        case .multipleChoice(let mc):
            MCExerciseView(exercise: mc) { record($0, for: exercise) }
        case .textInput(let input):
            TextInputExerciseView(exercise: input) { record($0, for: exercise) }
        case .wordOrder(let order):
            WordOrderExerciseView(exercise: order) { record($0, for: exercise) }
        case .matching(let matching):
            MatchingExerciseView(exercise: matching) { record($0, for: exercise) }
        case .vocabCard, .scene, .tip, .speak, .roleplay:
            EmptyView()  // nur in Lektionen
        }
    }

    private func record(_ outcome: AnswerOutcome, for exercise: RuntimeExercise) {
        guard feedback == nil else { return }

        let correctAnswer: String
        let explanation: String?
        switch exercise.kind {
        case .multipleChoice(let mc):
            correctAnswer = mc.correctAnswer
            explanation = mc.explanation
        case .textInput(let input):
            correctAnswer = input.fullSolution
            explanation = input.translation ?? input.hint
        case .wordOrder(let order):
            correctAnswer = order.tokens.joined(separator: " ")
            explanation = order.de
        case .matching, .vocabCard, .scene, .tip, .speak, .roleplay:
            correctAnswer = exercise.answerSummary
            explanation = nil
        }
        if outcome.correct {
            correctCount += 1
        } else {
            mistakes.append(Mistake(id: exercise.id, prompt: exercise.promptSummary, answer: correctAnswer))
        }
        feedback = LessonSession.Feedback(
            correct: outcome.correct,
            accentHint: outcome.accentHint,
            correctAnswer: correctAnswer,
            explanation: explanation,
            audio: exercise.kind.feedbackAudio
        )
    }

    /// Runde beenden; im Stationsmodus den Lauf speichern (bester Score bleibt).
    private func finish(now: Date = .now) {
        if let station, !exercises.isEmpty {
            if isRefresh {
                refreshed = GrammarProgress.recordRefresh(ruleID: station.id, score: score, in: modelContext, now: now)
            } else {
                GrammarProgress.record(ruleID: station.id, score: score, in: modelContext, now: now)
            }
        }
        withAnimation { finished = true }
    }

    // MARK: - Abschluss

    @ViewBuilder
    private var finishedView: some View {
        if exercises.isEmpty {
            emptyView
        } else if let station {
            if isRefresh { refreshResult(station) } else { stationResult(station) }
        } else {
            trainingResult
        }
    }

    private var emptyView: some View {
        VStack(spacing: 16) {
            Spacer()
            FoxHero(celebrate: false)
            Text("Noch nichts freigeschaltet")
                .font(.title2.bold())
            Text("Schließe zuerst eine Lektion ab, um Grammatikthemen freizuschalten.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            doneButton(String(localized: "Fertig"))
            Spacer()
        }
    }

    private var trainingResult: some View {
        VStack(spacing: 16) {
            Spacer()
            FoxHero(celebrate: true)
            Text("\(title) beendet!")
                .font(.title2.bold())
            Text("\(correctCount) von \(exercises.count) richtig.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            doneButton(String(localized: "Fertig"))
            Spacer()
        }
    }

    private func refreshResult(_ rule: GrammarRule) -> some View {
        let passed = GrammarRefresh.isPassed(score)
        return ScrollView {
            VStack(spacing: 18) {
                PigHero(celebrate: passed)
                    .padding(.top, 24)
                Text(passed ? "Sitzt noch!" : "Gut, dass wir nachgeschaut haben")
                    .font(.title.weight(.black))
                    .multilineTextAlignment(.center)
                    .bounceIn(delay: 0.1)
                Text(rule.title)
                    .font(.headline)
                    .foregroundStyle(Theme.grammar)

                VStack(alignment: .leading, spacing: 10) {
                    row(
                        icon: passed ? "checkmark.circle.fill" : "xmark.circle.fill",
                        color: passed ? Theme.success : Theme.warning,
                        text: String(localized: "\(correctCount) von \(exercises.count) richtig")
                    )
                    row(icon: "clock.fill", color: Theme.grammar, text: nextRefreshText)
                }
                .card()
                .padding(.horizontal)

                if !mistakes.isEmpty { mistakesCard }
                if !passed { ruleRecap(rule).padding(.horizontal) }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)
        }
        .safeAreaInset(edge: .bottom) {
            doneButton(String(localized: "Weiterfahren"))
                .padding(.bottom, 8)
        }
    }

    private var nextRefreshText: String {
        guard let date = refreshed?.refreshDate else {
            return String(localized: "Das Thema sitzt. Die Station meldet sich nicht mehr.")
        }
        let today = Calendar.current.startOfDay(for: .now)
        let days = Calendar.current.dateComponents([.day], from: today, to: date).day ?? 0
        return String(localized: "Die Station bleibt geschafft und meldet sich in \(days) Tagen wieder.")
    }

    private var mistakesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Deine Fehler")
                .font(.headline)
            ForEach(mistakes) { mistake in
                VStack(alignment: .leading, spacing: 2) {
                    Text(mistake.prompt)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(mistake.answer)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.success)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .card()
        .padding(.horizontal)
    }

    private func stationResult(_ rule: GrammarRule) -> some View {
        let passed = GrammarMastery.isMastered(score)
        let required = GrammarMastery.requiredCorrect(of: exercises.count)
        let stars = passed ? RoadMap.stars(for: score) : 0

        return ScrollView {
            VStack(spacing: 18) {
                PigHero(celebrate: passed)
                    .padding(.top, 24)

                Text(passed ? "Station geschafft!" : "Fast! Noch eine Runde?")
                    .font(.title.weight(.black))
                    .multilineTextAlignment(.center)
                    .bounceIn(delay: 0.1)

                Text(rule.title)
                    .font(.headline)
                    .foregroundStyle(Theme.grammar)

                if passed {
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { index in
                            Image(systemName: index < stars ? "star.fill" : "star")
                                .font(.title2.weight(.black))
                                .foregroundStyle(index < stars ? Theme.sun : Theme.locked)
                                .bounceIn(delay: 0.25 + Double(index) * 0.12)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    row(
                        icon: passed ? "checkmark.circle.fill" : "xmark.circle.fill",
                        color: passed ? Theme.success : Theme.warning,
                        text: String(localized: "\(correctCount) von \(exercises.count) richtig · nötig: \(required)")
                    )
                    if passed {
                        row(
                            icon: "car.fill",
                            color: Theme.grammar,
                            text: String(localized: "Praline fährt zur nächsten Station.")
                        )
                    } else {
                        row(
                            icon: "arrow.counterclockwise.circle.fill",
                            color: Theme.grammar,
                            text: String(localized: "Ab \(Int((GrammarMastery.threshold * 100).rounded())) % ist die Station geschafft. Jede Runde wird neu gemischt.")
                        )
                    }
                }
                .card()
                .padding(.horizontal)

                if !mistakes.isEmpty { mistakesCard }

                if !passed {
                    ruleRecap(rule)
                        .padding(.horizontal)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if !passed {
                    Button {
                        withAnimation { buildSession() }
                    } label: {
                        Text("Nochmal üben")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.chunky(Theme.grammar))
                }
                Button {
                    dismiss()
                } label: {
                    Text(passed ? "Weiterfahren" : "Später")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(passed ? .chunky(Theme.grammar) : .chunkyOutlined(Theme.grammar))
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
            .background(Theme.background.opacity(0.001))
        }
    }

    /// Die Regel zum Nachlesen, aufklappbar unter dem Ergebnis.
    private func ruleRecap(_ rule: GrammarRule) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { showRule.toggle() }
            } label: {
                HStack {
                    Label("Regel nachlesen", systemImage: "book.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.grammar)
                    Spacer()
                    Image(systemName: showRule ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.black))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if showRule {
                Text(.init(rule.explanation))
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                if let mistake = rule.typicalMistake {
                    Text(.init(mistake))
                        .font(.subheadline)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .card()
    }

    private func row(icon: String, color: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.body.weight(.bold))
                .foregroundStyle(color)
            Text(text)
                .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func doneButton(_ label: String) -> some View {
        Button {
            dismiss()
        } label: {
            Text(label)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.chunky())
        .padding(.horizontal, 24)
    }
}
