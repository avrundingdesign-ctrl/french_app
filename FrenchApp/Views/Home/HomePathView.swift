import SwiftUI
import SwiftData

/// Zentraler Hub (Spec Screen 2): der Lernpfad als Straße. Filou fährt im Auto
/// von Lektion zu Lektion; man wischt nach links, um weiter in die Strecke zu sehen.
/// Freischaltung, Fortschritt und Prüfungen folgen unverändert `ProgressSnapshot`.
struct HomePathView: View {
    @Query private var progress: [LessonProgress]
    @Query private var reviewStates: [ReviewState]
    @Query private var settingsList: [UserSettings]
    @Query private var certificates: [EarnedCertificate]
    @Query private var challengeProgress: [ChallengeProgress]
    @Query private var grammarProgress: [GrammarProgress]

    @Environment(\.modelContext) private var modelContext

    @State private var activeLesson: CourseLesson?
    @State private var activeExam: ExamDefinition?
    @State private var activeChallenge: ChallengeChapter?
    @State private var showReview = false
    @State private var showGrammarPractice = false
    @State private var selectedStopID: String?
    @State private var jumpToCar = 0

    private var content: ContentStore { settingsList.first?.content ?? .shared }

    private var snapshot: ProgressSnapshot {
        ProgressSnapshot(progress: progress, grammar: grammarProgress, earnedLevels: earnedLevels, content: content)
    }

    private var dueCount: Int {
        guard let settings = settingsList.first else { return 0 }
        let mine = reviewStates.filter { content.direction.owns(storageID: $0.vocabID) }
        return SRSService.dueCount(states: mine, settings: settings)
    }

    private var earnedLevels: Set<CEFRLevel> {
        // Zertifikate zählen nur innerhalb der eigenen Kursrichtung.
        Set(certificates.filter { $0.direction == content.direction }.compactMap(\.level))
    }

    /// Solange eine Session im Vordergrund liegt, wartet das Auto mit der Abfahrt.
    private var isCovered: Bool {
        activeLesson != nil || activeExam != nil || activeChallenge != nil
            || showReview || showGrammarPractice
    }

    private func makeMap(_ snapshot: ProgressSnapshot) -> RoadMap {
        RoadMap(
            content: content,
            snapshot: snapshot,
            earnedLevels: earnedLevels,
            lessonScores: Dictionary(progress.map { ($0.lessonID, $0.bestScore) }, uniquingKeysWith: max),
            challengeScores: Dictionary(
                challengeProgress.map { ($0.chapterID, $0.bestScore) },
                uniquingKeysWith: max
            )
        )
    }

    var body: some View {
        let snapshot = snapshot
        let map = makeMap(snapshot)
        let grammarRules = content.grammarRules.filter { snapshot.isGrammarCovered($0.id) }

        VStack(spacing: 0) {
            header(map: map, snapshot: snapshot, grammarRules: grammarRules)

            RoadMapView(
                map: map,
                direction: content.direction,
                isCovered: isCovered,
                jumpToCar: jumpToCar,
                selectedStopID: selectedStopID
            ) { stop in
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    selectedStopID = selectedStopID == stop.id ? nil : stop.id
                }
            }
            // Andere Kursrichtung = andere Strecke: Karte samt Autoposition neu aufbauen.
            .id(content.direction)
            .overlay(alignment: .bottom) {
                if let stop = map.stops.first(where: { $0.id == selectedStopID }) {
                    stopCard(stop, snapshot: snapshot)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .background(Theme.background)
        .task { await runDemoFlags(map) }
        .fullScreenCover(item: $activeLesson) { lesson in
            LessonSessionView(mode: .lesson(lesson), content: content)
        }
        .fullScreenCover(item: $activeExam) { exam in
            ExamSessionView(exam: exam, content: content)
        }
        .fullScreenCover(item: $activeChallenge) { chapter in
            ChallengeSessionView(chapter: chapter, content: content)
        }
        .fullScreenCover(isPresented: $showReview) {
            ReviewSessionView()
        }
        .fullScreenCover(isPresented: $showGrammarPractice) {
            GrammarPracticeView(rules: grammarRules, content: content)
        }
    }

    /// Dev-Flags für Screenshots: `--demo-drive` schließt nach kurzer Wartezeit die
    /// nächste Lektion ab (das Auto fährt los), `--demo-card` öffnet die Halt-Karte.
    private func runDemoFlags(_ map: RoadMap) async {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--demo-card"), let index = map.currentStopIndex {
            try? await Task.sleep(for: .seconds(1))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                selectedStopID = map.stops[index].id
            }
        }
        if arguments.contains("--demo-lesson") {
            try? await Task.sleep(for: .seconds(1))
            let index = arguments.firstIndex(of: "--demo-lesson").flatMap { arguments.indices.contains($0 + 1) ? Int(arguments[$0 + 1]) : nil } ?? 0
            let lessons = content.orderedLessons
            activeLesson = lessons.indices.contains(index) ? lessons[index] : snapshot.nextLesson
        }
        if arguments.contains("--demo-review") {
            try? await Task.sleep(for: .seconds(1))
            showReview = true
        }
        if arguments.contains("--demo-exam") {
            try? await Task.sleep(for: .seconds(1))
            activeExam = content.exams.min { $0.level < $1.level }
        }
        if arguments.contains("--demo-challenge") {
            try? await Task.sleep(for: .seconds(1))
            activeChallenge = content.challengeByLevel[.a1]
        }
        if arguments.contains("--demo-drive"), let lesson = snapshot.nextLesson {
            try? await Task.sleep(for: .seconds(2.5))
            modelContext.insert(LessonProgress(lessonID: lesson.id, bestScore: 0.9))
        }
    }

    // MARK: - Kopfleiste

    private func header(map: RoadMap, snapshot: ProgressSnapshot, grammarRules: [GrammarRule]) -> some View {
        let level = map.level(atSlot: map.carSlot + RoadMap.parkingOffset)
        let (done, total) = snapshot.levelProgress(level)
        let color = Theme.levelColor(level)

        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                FlagBadge(direction: content.direction, height: 26)
                Text(content.direction == .german ? "Allemand" : "Français")
                    .font(.system(.title, design: .rounded, weight: .black))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)

                if dueCount > 0 {
                    HUDButton(
                        systemName: "clock.arrow.circlepath",
                        color: Theme.warning,
                        badge: dueCount,
                        label: String(localized: "Fällige Wiederholungen")
                    ) { showReview = true }
                }
                if !grammarRules.isEmpty {
                    HUDButton(
                        systemName: "dumbbell.fill",
                        color: Theme.success,
                        label: String(localized: "Grammatik-Training")
                    ) { showGrammarPractice = true }
                }
                HUDButton(
                    systemName: "car.fill",
                    color: Theme.fox,
                    label: String(localized: "Zum Auto")
                ) {
                    selectedStopID = nil
                    jumpToCar += 1
                }
            }

            HStack(spacing: 10) {
                LevelBadge(level: level)
                Text(level.subtitle)
                    .font(.subheadline.weight(.heavy))
                    .lineLimit(1)
                if total > 0 {
                    ChunkyProgressBar(value: Double(done) / Double(total), color: color, height: 14)
                    Text("\(done)/\(total)")
                        .font(.footnote.weight(.heavy).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                } else {
                    Spacer()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .background(Theme.background)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.surfaceEdge).frame(height: 2)
        }
    }

    // MARK: - Karte zum angetippten Halt

    private func stopCard(_ stop: RoadStop, snapshot: ProgressSnapshot) -> some View {
        let info = stopInfo(stop, snapshot: snapshot)
        let locked = stop.state == .locked

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                IconBadge(systemName: info.icon, color: locked ? Theme.locked : info.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.overline)
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(locked ? Color.secondary : info.color)
                        .lineLimit(1)
                    Text(info.title)
                        .font(.headline.weight(.heavy))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(info.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selectedStopID = nil }
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.black))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Theme.surfaceEdge.opacity(0.5), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Schließen")
            }

            if !locked {
                Button {
                    selectedStopID = nil
                    start(stop)
                } label: {
                    Text(info.action)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.chunky(info.color))
            }
        }
        .card()
        .background(alignment: .topTrailing) {
            // Filou schaut über den Kartenrand.
            FoxView(mood: locked ? .thinking : .wave, size: 64)
                .offset(x: -48, y: -56)
        }
    }

    private struct StopInfo {
        var icon: String
        var color: Color
        var overline: String
        var title: String
        var subtitle: String
        var action: String
    }

    private func stopInfo(_ stop: RoadStop, snapshot: ProgressSnapshot) -> StopInfo {
        let color = Theme.levelColor(stop.level)
        let done = stop.state == .completed
        switch stop.kind {
        case .lesson(let lesson):
            let unit = content.unitByLessonID[lesson.id]
            return StopInfo(
                icon: unit?.icon ?? "book.fill",
                color: color,
                overline: unit?.title ?? stop.level.rawValue,
                title: lesson.title,
                subtitle: stop.state == .locked
                    ? lockedLessonSubtitle(lesson, snapshot: snapshot)
                    : lessonSubtitle(lesson),
                action: done ? String(localized: "Wiederholen") : String(localized: "Starten")
            )

        case .challenge(let chapter):
            let best = challengeProgress.first { $0.chapterID == chapter.id }
            let subtitle: String
            if let best {
                subtitle = String(localized: "Bester Lauf: \(Int((best.bestScore * 100).rounded())) % · \(chapter.questionCount) Aufgaben")
            } else if stop.state == .locked {
                subtitle = levelGoalHint(chapter.level, snapshot: snapshot)
            } else {
                subtitle = String(localized: "Komplexe Übungen: Grammatik + Wortschatz kombiniert · \(chapter.questionCount) Aufgaben")
            }
            return StopInfo(
                icon: "puzzlepiece.extension.fill",
                color: color,
                overline: String(localized: "Vertiefung · optional"),
                title: chapter.title,
                subtitle: subtitle,
                action: done ? String(localized: "Wiederholen") : String(localized: "Starten")
            )

        case .exam(let exam):
            return StopInfo(
                icon: done ? "checkmark.seal.fill" : "seal.fill",
                color: done ? Theme.success : color,
                overline: content.direction.examBrand(for: exam.level),
                title: String(localized: "Niveau-Prüfung \(exam.level.rawValue)"),
                subtitle: examSubtitle(exam, passed: done, unlocked: stop.state != .locked, snapshot: snapshot),
                action: done ? String(localized: "Wiederholen") : String(localized: "Prüfung starten")
            )
        }
    }

    private func start(_ stop: RoadStop) {
        switch stop.kind {
        case .lesson(let lesson): activeLesson = lesson
        case .challenge(let chapter): activeChallenge = chapter
        case .exam(let exam): activeExam = exam
        }
    }

    private func examSubtitle(
        _ exam: ExamDefinition,
        passed: Bool,
        unlocked: Bool,
        snapshot: ProgressSnapshot
    ) -> String {
        if passed {
            return String(localized: "Bestanden — Zertifikat in deiner Galerie")
        }
        if unlocked {
            return String(localized: "\(content.direction.examBrand(for: exam.level))-Stil · 4 Teile · \(exam.durationMinutes) Minuten")
        }
        let (_, total) = snapshot.levelProgress(exam.level)
        if total == 0, let previous = CEFRLevel.allCases.filter({ $0 < exam.level }).max() {
            return String(localized: "Bestehe zuerst die Niveau-Prüfung \(previous.rawValue)")
        }
        return levelGoalHint(exam.level, snapshot: snapshot)
    }

    /// Was bis zum gemeinsamen Ziel eines Niveaus noch fehlt.
    private func levelGoalHint(_ level: CEFRLevel, snapshot: ProgressSnapshot) -> String {
        let (done, total) = snapshot.levelProgress(level)
        let missing = snapshot.missingGrammar(level)
        if done < total {
            if missing.isEmpty {
                return String(localized: "Filou muss noch \(total - done) Lektionen von \(level.rawValue) fahren")
            }
            return String(localized: "Beide müssen ins Ziel: noch \(total - done) Lektionen und \(missing.count) Grammatik-Stationen von \(level.rawValue)")
        }
        let titles = missing.prefix(3).map(\.title).joined(separator: ", ")
        let more = missing.count > 3 ? " …" : ""
        return String(localized: "Filou ist im Ziel — Praline fehlen noch \(missing.count) Grammatik-Stationen: \(titles)\(more)")
    }

    private func lockedLessonSubtitle(_ lesson: CourseLesson, snapshot: ProgressSnapshot) -> String {
        if let gate = snapshot.levelGate(before: lesson),
           let previous = content.lesson(before: lesson), snapshot.isCompleted(previous.id),
           !snapshot.isLevelFinished(gate) {
            return String(localized: "Filou wartet am Ziel von \(gate.rawValue) auf Praline: noch \(snapshot.missingGrammar(gate).count) Grammatik-Stationen")
        }
        return String(localized: "Schließe zuerst die Lektion davor ab")
    }

    private func lessonSubtitle(_ lesson: CourseLesson) -> String {
        var parts: [String] = []
        if !lesson.newVocab.isEmpty {
            parts.append(String(localized: "\(lesson.newVocab.count) neue Wörter"))
        }
        if let grammarIDs = lesson.grammar, !grammarIDs.isEmpty {
            let titles = grammarIDs.compactMap { content.grammarByID[$0]?.title }
            if !titles.isEmpty {
                parts.append(titles.joined(separator: ", "))
            }
        }
        return parts.joined(separator: " · ")
    }
}

/// Runder Knopf in der Kopfleiste, optional mit Zähler.
private struct HUDButton: View {
    let systemName: String
    let color: Color
    var badge: Int?
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .black))
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
        }
        .buttonStyle(HUDButtonStyle(color: color))
        .overlay(alignment: .topTrailing) {
            if let badge, badge > 0 {
                Text(badge > 99 ? "99+" : "\(badge)")
                    .font(.system(size: 11, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 19, minHeight: 19)
                    .background(Theme.danger, in: Capsule())
                    .overlay { Capsule().strokeBorder(Theme.background, lineWidth: 2) }
                    .offset(x: 6, y: -5)
                    .pop(trigger: badge)
            }
        }
        .accessibilityLabel(Text(label))
        .accessibilityValue(badge.map { Text("\($0)") } ?? Text(""))
    }
}

private struct HUDButtonStyle: ButtonStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(color, in: Circle())
            .offset(y: configuration.isPressed ? 4 : 0)
            .background(color.edge, in: Circle().offset(y: 4))
            .padding(.bottom, 4)
            .animation(.spring(response: 0.16, dampingFraction: 0.6), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.tap() }
            }
    }
}
