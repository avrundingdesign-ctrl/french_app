import SwiftUI
import SwiftData

/// Einstieg ins tägliche Training: fällige SRS-Karten und Fehlerwiederholung.
struct ReviewHubView: View {
    @Query private var states: [ReviewState]
    @Query private var settingsList: [UserSettings]
    @Query private var mistakes: [MistakeRecord]
    @Query private var progress: [LessonProgress]
    @Query private var grammarProgress: [GrammarProgress]

    @State private var showSession = false
    @State private var showMistakePractice = false
    @State private var showSpeedRound = false
    @State private var listeningMode: ListeningTrainer.Mode?
    @State private var speakingMode: PronunciationTrainer.Mode?
    @AppStorage("listeningLevel") private var listeningLevelRaw = CEFRLevel.a1.rawValue
    @AppStorage("speakingLevel") private var speakingLevelRaw = CEFRLevel.a1.rawValue

    private var content: ContentStore { settingsList.first?.content ?? .shared }

    private var snapshot: ProgressSnapshot {
        ProgressSnapshot(progress: progress, grammar: grammarProgress, content: content)
    }

    /// Lernstand für Hör- und Sprechtraining; mit `--unlock-all` ohne Einschränkung.
    private var trainerSnapshot: ProgressSnapshot? {
        ProgressSnapshot.unlockAllOverride ? nil : snapshot
    }

    /// Nur Karten der aktiven Kursrichtung.
    private var myStates: [ReviewState] {
        states.filter { content.direction.owns(storageID: $0.vocabID) }
    }

    private var queue: SRSService.Queue {
        guard let settings = settingsList.first else {
            return SRSService.Queue(due: [], fresh: [])
        }
        return SRSService.buildQueue(states: myStates, settings: settings)
    }

    /// Offene Fehler des aktiven Kurses (Lektions-IDs sind kursspezifisch).
    private var unresolvedMistakes: [MistakeRecord] {
        mistakes.filter { !$0.isResolved && content.lessonByID[$0.lessonID] != nil }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    reviewCard
                    mistakeCard
                    speedRoundCard
                    if !content.packs.isEmpty {
                        packsCard
                    }
                    listeningCard
                    speakingCard
                    infoCard
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Training")
            .fullScreenCover(isPresented: $showSession) {
                ReviewSessionView()
            }
            .fullScreenCover(isPresented: $showMistakePractice) {
                LessonSessionView(mode: .mistakes(unresolvedMistakes), content: content)
            }
            .fullScreenCover(isPresented: $showSpeedRound) {
                SpeedRoundView(content: content, snapshot: snapshot)
            }
            .fullScreenCover(item: $listeningMode) { mode in
                ListeningSessionView(mode: mode, level: listeningLevel, content: content, snapshot: trainerSnapshot)
            }
            .fullScreenCover(item: $speakingMode) { mode in
                PronunciationSessionView(mode: mode, level: speakingLevel, content: content, snapshot: trainerSnapshot)
            }
            #if DEBUG
            // `--tab 1 --demo-speed` öffnet die Blitzrunde (Screenshots).
            .task { if DevFlags.has("--demo-speed") { showSpeedRound = true } }
            #endif
        }
    }

    private var reviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Vokabeltraining", systemImage: "rectangle.stack.fill")
                .font(.headline)

            if queue.isEmpty {
                Text(states.isEmpty
                     ? "Schließe deine erste Lektion ab, dann landen neue Wörter hier im Training."
                     : "Alles erledigt! Zurzeit ist keine Karte fällig.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let next = nextDueDate {
                    Text("Nächste Wiederholung: \(next.formatted(date: .abbreviated, time: .omitted))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 20) {
                    countBlock(value: queue.due.count, label: "fällig", color: Theme.warning)
                    countBlock(value: queue.fresh.count, label: "neu", color: Theme.accent)
                }
                Button {
                    showSession = true
                } label: {
                    Text("Training starten")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.chunky())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var mistakeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Fehler üben", systemImage: "arrow.counterclockwise")
                .font(.headline)

            if unresolvedMistakes.isEmpty {
                Text("Keine offenen Fehler — stark!")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text("\(unresolvedMistakes.count) \(unresolvedMistakes.count == 1 ? "Übung wartet" : "Übungen warten") auf eine zweite Chance.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button {
                    showMistakePractice = true
                } label: {
                    Text("Fehler üben")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.chunkyOutlined(Theme.warning))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - Blitzrunde

    /// Erst zu sehen, wenn genug Wörter aus Lektionen bekannt sind.
    @ViewBuilder
    private var speedRoundCard: some View {
        if SpeedRound.isAvailable(content: content, snapshot: snapshot) {
            let best = SpeedRound.best(content.direction)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Blitzrunde", systemImage: "bolt.fill")
                        .font(.headline)
                    Spacer()
                    if best > 0 {
                        Label("\(best)", systemImage: "trophy.fill")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.sun.edge)
                            .accessibilityLabel(Text("Rekord \(best)"))
                    }
                }
                Text("\(SpeedRound.duration) Sekunden, nur Wörter, die du schon kennst. Wie viele schaffst du?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button { showSpeedRound = true } label: {
                    Text("Los geht's")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.chunkyOutlined())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    // MARK: - Wortschatz-Pakete

    private var packsCard: some View {
        let enrolledIDs = Set(myStates.map(\.vocabID))
        let totalWords = content.packs.reduce(0) { $0 + $1.vocab.count }
        let enrolledWords = content.packs.reduce(0) { sum, pack in
            sum + pack.vocab.filter { enrolledIDs.contains(content.srsID(for: $0)) }.count
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Wortschatz-Pakete", systemImage: "shippingbox")
                    .font(.headline)
                Spacer()
                Text("\(enrolledWords)/\(totalWords)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text("Thematische Pakete von Körper bis Wissenschaft — hol dir neue Wörter direkt ins Training, unabhängig vom Lektionspfad.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            NavigationLink {
                VocabPacksView()
            } label: {
                Text("Pakete ansehen")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.chunkyOutlined())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - Niveau-Auswahl

    /// Niveaus mit mindestens einer geschafften Lektion.
    private var practiceLevels: [CEFRLevel] {
        if ProgressSnapshot.unlockAllOverride { return content.levels }
        let current = snapshot
        return content.levels.filter { current.levelProgress($0).done > 0 }
    }

    /// Das gespeicherte Niveau, falls wählbar — sonst das höchste wählbare
    /// (ohne geschaffte Lektion A1).
    private func practiceLevel(_ raw: String) -> CEFRLevel {
        let levels = practiceLevels
        if let level = CEFRLevel(rawValue: raw), levels.contains(level) { return level }
        return levels.last ?? .a1
    }

    /// Wird nur ab zwei wählbaren Niveaus angezeigt.
    @ViewBuilder
    private func levelPicker(_ raw: Binding<String>) -> some View {
        let levels = practiceLevels
        if levels.count > 1 {
            let selection = Binding(
                get: { practiceLevel(raw.wrappedValue).rawValue },
                set: { raw.wrappedValue = $0 }
            )
            Picker("Niveau", selection: selection) {
                ForEach(levels) { level in
                    Text(level.rawValue).tag(level.rawValue)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var noLessonHint: some View {
        Text("Schließe deine erste Lektion ab, dann kannst du hier mit Wörtern und Sätzen üben, die du schon kennst.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    // MARK: - Hörtraining

    private var listeningLevel: CEFRLevel {
        practiceLevel(listeningLevelRaw)
    }

    private var listeningCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Hörtraining", systemImage: "ear")
                .font(.headline)

            Text("Trainiere dein Ohr mit der Sprachausgabe auf \(content.direction.targetLanguageName) — die beste Vorbereitung auf das Hörverstehen der Niveau-Prüfungen.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            levelPicker($listeningLevelRaw)

            let hasLessons = !practiceLevels.isEmpty
            if !hasLessons {
                noLessonHint
            }

            // Wortpaare üben nur Laute und gehen auch ohne Lektion.
            ForEach(ListeningTrainer.Mode.allCases.filter { hasLessons || !$0.usesLevel }) { mode in
                Button {
                    listeningMode = mode
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: mode.symbol)
                            .frame(width: 28)
                            .foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(mode.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.primary)
                            Text(mode.description)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(10)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - Sprechtraining

    private var speakingLevel: CEFRLevel {
        practiceLevel(speakingLevelRaw)
    }

    private var speakingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Sprechtraining", systemImage: "mic.fill")
                .font(.headline)

            Text("Sprich Wörter und Sätze nach — die Spracherkennung bewertet, wie gut man dich auf \(content.direction.targetLanguageName) versteht.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            levelPicker($speakingLevelRaw)

            let modes = practiceLevels.isEmpty ? [] : PronunciationTrainer.Mode.allCases
            if modes.isEmpty {
                noLessonHint
            }

            ForEach(modes) { mode in
                Button {
                    speakingMode = mode
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: mode.symbol)
                            .frame(width: 28)
                            .foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(mode.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.primary)
                            Text(mode.description)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(10)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("So funktioniert's", systemImage: "info.circle")
                .font(.subheadline.bold())
            Text("Nach jeder Karte bewertest du selbst, wie gut du dich erinnert hast. Daraus berechnet die App den optimalen Zeitpunkt für die nächste Wiederholung (SM-2-Algorithmus) — je sicherer du bist, desto seltener siehst du die Karte.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func countBlock(value: Int, label: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.title.bold().monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var nextDueDate: Date? {
        myStates
            .filter { !$0.isNew }
            .map(\.nextReview)
            .filter { $0 > .now }
            .min()
    }
}
