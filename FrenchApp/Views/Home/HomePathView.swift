import SwiftUI
import SwiftData

/// Zentraler Hub (Spec Screen 2): der Lernpfad als Rennen auf zwei Straßen. Oben
/// fährt Filou von Lektion zu Lektion, unten Praline von Grammatik-Station zu
/// Station; am Ende jedes Niveaus müssen beide gemeinsam ins Ziel. Freischaltung,
/// Fortschritt und Prüfungen folgen `ProgressSnapshot`.
struct HomePathView: View {
    @Query private var progress: [LessonProgress]
    @Query private var reviewStates: [ReviewState]
    @Query private var settingsList: [UserSettings]
    @Query private var certificates: [EarnedCertificate]
    @Query private var challengeProgress: [ChallengeProgress]
    @Query private var grammarProgress: [GrammarProgress]

    @Environment(\.modelContext) private var modelContext

    @State private var activeLesson: CourseLesson?
    /// Vorstellkarten in der nächsten Lektion zeigen? Beim Wiederholen einer
    /// geschafften Lektion fragt `lessonToRepeat` vorher nach.
    @State private var presentVocab = true
    /// Alte Wörter vor der nächsten Lektion.
    @State private var warmUp: [RuntimeExercise] = []
    @State private var lessonToRepeat: CourseLesson?
    @State private var activeExam: ExamDefinition?
    @State private var activeChallenge: ChallengeChapter?
    @State private var activeStation: GrammarRule?
    /// Die nächste Station startet als kurze Auffrischrunde.
    @State private var refreshStation = false
    @State private var showReview = false
    @State private var selectedStopID: String?
    @State private var jumpToCar = 0
    @State private var jumpToPig = 0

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
            || activeStation != nil || showReview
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

        VStack(spacing: 0) {
            header(map: map, snapshot: snapshot)

            RoadMapView(
                map: map,
                direction: content.direction,
                isCovered: isCovered,
                jumpToCar: jumpToCar,
                jumpToPig: jumpToPig,
                selectedStopID: selectedStopID
            ) { stop in
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    selectedStopID = selectedStopID == stop.id ? nil : stop.id
                }
            }
            // Andere Kursrichtung = andere Strecke: Karte samt Autoposition neu aufbauen.
            .id(content.direction)
            .overlay(alignment: .bottom) {
                if let id = selectedStopID, let stop = map.stop(id: id) {
                    stopCard(stop, snapshot: snapshot)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .background(Theme.background)
        .task(id: content.direction) { MistakeCleanup.run(context: modelContext, content: content) }
        .task { await runDemoFlags(map) }
        .fullScreenCover(item: $activeLesson) { lesson in
            LessonSessionView(mode: .lesson(lesson), content: content, presentVocab: presentVocab, warmUp: warmUp)
        }
        .confirmationDialog(
            "Neue Wörter nochmal vorstellen?",
            isPresented: Binding(
                get: { lessonToRepeat != nil },
                set: { if !$0 { lessonToRepeat = nil } }
            ),
            titleVisibility: .visible,
            presenting: lessonToRepeat
        ) { lesson in
            Button("Ja, Wörter zeigen") { startLesson(lesson, presentVocab: true) }
            Button("Nein, direkt üben") { startLesson(lesson, presentVocab: false) }
            Button("Abbrechen", role: .cancel) {}
        } message: { _ in
            Text("Du hast diese Lektion schon geschafft.")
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
        .fullScreenCover(item: $activeStation) { rule in
            GrammarPracticeView(station: rule, content: content, refresh: refreshStation)
        }
    }

    /// Dev-Flags für Screenshots: `--demo-drive` schließt nach kurzer Wartezeit die
    /// nächste Lektion ab (das Auto fährt los), `--demo-card` öffnet die Halt-Karte.
    private func runDemoFlags(_ map: RoadMap) async {
        let arguments = ProcessInfo.processInfo.arguments
        func number(after flag: String) -> Int? {
            arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? Int(arguments[$0 + 1]) : nil }
        }
        #if DEBUG
        // `--demo-lessons N` / `--demo-mastered N`: Fortschritt für Screenshots anlegen
        // (die ersten N Lektionen bzw. die ersten N freigeschalteten Stationen).
        if let count = number(after: "--demo-lessons") {
            let done = Set(progress.map(\.lessonID))
            // Gemischt: jede dritte Lektion nur 80 % (gelb), der Rest fehlerfrei (abgehakt).
            for (index, lesson) in content.orderedLessons.prefix(count).enumerated() where !done.contains(lesson.id) {
                modelContext.insert(LessonProgress(lessonID: lesson.id, bestScore: index % 3 == 1 ? 0.8 : 1.0))
                SRSService.enroll(vocabIDs: lesson.newVocab.map { content.srsID(for: $0) }, context: modelContext)
            }
            try? modelContext.save()
        }
        if let count = number(after: "--demo-mastered") {
            let lessons = (try? modelContext.fetch(FetchDescriptor<LessonProgress>())) ?? []
            let current = ProgressSnapshot(progress: lessons, content: content)
            let stations = makeMap(current).grammarStops.filter { $0.state != .locked }
            for stop in stations.prefix(count) {
                if case .grammar(let rule) = stop.kind {
                    // `--demo-refresh`: vor vier Tagen geschafft, also Zeit zum Auffrischen.
                    let date = arguments.contains("--demo-refresh") ? Date.now.addingTimeInterval(-4 * 86_400) : .now
                    GrammarProgress.record(ruleID: rule.id, score: 0.95, in: modelContext, now: date)
                }
            }
            try? modelContext.save()
        }
        if let index = number(after: "--demo-grammar") {
            try? await Task.sleep(for: .seconds(1))
            let stations = makeMap(snapshot).grammarStops
            if stations.indices.contains(index), case .grammar(let rule) = stations[index].kind {
                refreshStation = stations[index].needsRefresh
                activeStation = rule
            }
        }
        if arguments.contains("--demo-pig-card") {
            try? await Task.sleep(for: .seconds(1.2))
            let current = makeMap(snapshot)
            if let index = current.pigStopIndex {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    selectedStopID = current.grammarStops[index].id
                }
            }
        }
        if arguments.contains("--demo-pig-drive") {
            try? await Task.sleep(for: .seconds(2.5))
            let current = makeMap(snapshot)
            if let index = current.pigStopIndex, case .grammar(let rule) = current.grammarStops[index].kind {
                GrammarProgress.record(ruleID: rule.id, score: 1.0, in: modelContext)
            }
        }
        #endif
        if arguments.contains("--demo-card"), let index = map.currentStopIndex ?? map.waitingStopIndex {
            try? await Task.sleep(for: .seconds(1))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                selectedStopID = map.stops[index].id
            }
        }
        if arguments.contains("--demo-lesson") {
            try? await Task.sleep(for: .seconds(1))
            let index = arguments.firstIndex(of: "--demo-lesson").flatMap { arguments.indices.contains($0 + 1) ? Int(arguments[$0 + 1]) : nil } ?? 0
            let lessons = content.orderedLessons
            // Umbau der Lektionen: `--demo-lesson-id a1_u1_treff` statt der Nummer.
            let named = arguments.firstIndex(of: "--demo-lesson-id")
                .flatMap { arguments.indices.contains($0 + 1) ? content.lessonByID[arguments[$0 + 1]] : nil }
            if let lesson = named ?? (lessons.indices.contains(index) ? lessons[index] : snapshot.nextLesson) {
                startLesson(lesson, presentVocab: true)
            }
        }
        if let index = number(after: "--demo-repeat") {
            // Fragt wie „Wiederholen“ nach, ob die Vorstellkarten nochmal kommen.
            try? await Task.sleep(for: .seconds(1))
            let lessons = content.orderedLessons
            if lessons.indices.contains(index) { lessonToRepeat = lessons[index] }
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

    private func header(map: RoadMap, snapshot: ProgressSnapshot) -> some View {
        let level = map.level(atSlot: map.carSlot + RoadMap.parkingOffset)
        let (done, total) = snapshot.levelProgress(level)
        let (grammarDone, grammarTotal) = snapshot.grammarProgress(level)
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
                HUDButton(
                    systemName: "car.fill",
                    color: Theme.fox,
                    label: String(localized: "Zu Filou")
                ) {
                    selectedStopID = nil
                    jumpToCar += 1
                }
                if !map.grammarStops.isEmpty {
                    HUDButton(
                        systemName: "pencil.and.list.clipboard",
                        color: Theme.grammar,
                        label: String(localized: "Zu Praline (Grammatik)")
                    ) {
                        selectedStopID = nil
                        jumpToPig += 1
                    }
                }
            }

            HStack(spacing: 10) {
                LevelBadge(level: level)
                if total > 0 {
                    VStack(spacing: 5) {
                        raceRow(.filou, done: done, total: total, color: color)
                        if grammarTotal > 0 {
                            raceRow(.praline, done: grammarDone, total: grammarTotal, color: Theme.grammar)
                        }
                    }
                } else {
                    Text(level.subtitle)
                        .font(.subheadline.weight(.heavy))
                        .lineLimit(1)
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

    /// Ein Teilnehmer des Rennens: Kopf, Balken, Stand.
    private func raceRow(_ member: CastMember, done: Int, total: Int, color: Color) -> some View {
        HStack(spacing: 8) {
            CastHead(member: member, mood: done == total ? .happy : .idle, size: 22)
            ChunkyProgressBar(value: total > 0 ? Double(done) / Double(total) : 0, color: color, height: 11)
            Text("\(done)/\(total)")
                .font(.caption.weight(.heavy).monospacedDigit())
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .frame(minWidth: 36, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(member == .filou
            ? String(localized: "Lektionen \(done) von \(total)")
            : String(localized: "Grammatik-Stationen \(done) von \(total)")))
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
            } else if let station = missingStation(for: stop, snapshot: snapshot) {
                Button {
                    selectedStopID = nil
                    refreshStation = false
                    activeStation = station
                } label: {
                    Text("Zur Station „\(station.title)“")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.chunky(Theme.grammar))
            }
        }
        .card()
        .background(alignment: .topTrailing) {
            // Filou bzw. Praline schaut über den Kartenrand.
            CharacterView(member: stop.lane == .grammar ? .praline : .filou, mood: locked ? .thinking : .wave, size: 64)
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
        case .lesson(let lesson) where lesson.isCheckpoint:
            return checkpointInfo(stop, lesson: lesson, color: color, snapshot: snapshot)

        case .lesson(let lesson):
            let unit = content.unitByLessonID[lesson.id]
            let best = progress.filter { $0.lessonID == lesson.id }.map(\.bestScore).max()
            let subtitle: String
            if stop.state == .locked {
                subtitle = lockedLessonSubtitle(lesson, snapshot: snapshot)
            } else if done, let best, !stop.perfect {
                subtitle = String(localized: "Bester Lauf \(Int((best * 100).rounded())) % · erst bei 100 % gibt's den Haken")
            } else if done {
                subtitle = String(localized: "Fehlerfrei gelöst · \(lessonSubtitle(lesson))")
            } else {
                subtitle = lessonSubtitle(lesson)
            }
            return StopInfo(
                icon: unit?.icon ?? "book.fill",
                color: done && !stop.perfect ? Theme.warning : color,
                overline: unit?.title ?? stop.level.rawValue,
                title: lesson.title,
                subtitle: subtitle,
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

        case .grammar(let rule):
            let subtitle: String
            if stop.state == .locked {
                let lesson = content.openingLesson(for: rule)?.title ?? ""
                subtitle = String(localized: "Öffnet sich nach der Lektion „\(lesson)“")
            } else if stop.needsRefresh {
                subtitle = String(localized: "Geschafft, aber eine Weile her: \(GrammarRefresh.sessionSize) kurze Aufgaben zum Auffrischen")
            } else if let best = snapshot.grammarScore(rule.id) {
                let percent = Int((best * 100).rounded())
                subtitle = done
                    ? String(localized: "Gemeistert · bester Lauf \(percent) %")
                    : String(localized: "Bester Lauf \(percent) % · ab \(Int((GrammarMastery.threshold * 100).rounded())) % geschafft")
            } else {
                let practice = GrammarPractice(content: content)
                let known = practice.allExercises(for: rule, completedLessons: snapshot.completedLessonIDs).count
                let available = known > 0 ? known : practice.allExercises(for: rule).count
                let count = min(GrammarMastery.sessionSize, available)
                subtitle = String(localized: "\(count) Aufgaben · ab \(Int((GrammarMastery.threshold * 100).rounded())) % fährt Praline weiter")
            }
            return StopInfo(
                icon: "pencil.and.list.clipboard",
                color: Theme.grammar,
                overline: String(localized: "Grammatik-Station · \(rule.level.rawValue)"),
                title: rule.title,
                subtitle: subtitle,
                action: stop.needsRefresh
                    ? String(localized: "Auffrischen")
                    : done ? String(localized: "Wiederholen") : String(localized: "Station starten")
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

    private func checkpointInfo(
        _ stop: RoadStop, lesson: CourseLesson, color: Color, snapshot: ProgressSnapshot
    ) -> StopInfo {
        let unit = content.unitByLessonID[lesson.id]
        let percent = Int((Checkpoint.threshold * 100).rounded())
        let best = progress.filter { $0.lessonID == lesson.id }.map(\.bestScore).max()
            .map { Int(($0 * 100).rounded(.down)) }
        let subtitle: String
        switch stop.state {
        case .locked where snapshot.waitingAtCheckpoint?.id == lesson.id:
            let titles = snapshot.missingStations(for: lesson).map(\.title).joined(separator: ", ")
            subtitle = String(localized: "Filou ist da! Praline fehlt noch: \(titles)")
        case .locked:
            subtitle = String(localized: "Hier treffen sich beide: erst die Lektionen und Stationen dieser Einheit")
        case .completed:
            subtitle = String(localized: "Geschafft · bester Lauf \(best ?? percent) %")
        case .open where snapshot.skippedCheckpointIDs.contains(lesson.id):
            subtitle = String(localized: "Du bist schon weiter. Hol dir hier noch die Postkarte dieser Einheit.")
        case .current, .open:
            if let best {
                subtitle = String(localized: "Bester Lauf \(best) % · ab \(percent) % geschafft")
            } else {
                subtitle = String(localized: "Wörter und Grammatik der Einheit zusammen · ab \(percent) % geschafft")
            }
        }
        return StopInfo(
            icon: "person.2.fill",
            color: color,
            overline: unit?.title ?? stop.level.rawValue,
            title: unit?.goal ?? lesson.title,
            subtitle: subtitle,
            action: stop.state == .completed ? String(localized: "Wiederholen") : String(localized: "Starten")
        )
    }

    /// Wartet der Treffpunkt auf Praline: ihre nächste offene Station dieser Einheit.
    private func missingStation(for stop: RoadStop, snapshot: ProgressSnapshot) -> GrammarRule? {
        guard case .lesson(let lesson) = stop.kind, snapshot.waitingAtCheckpoint?.id == lesson.id else { return nil }
        return snapshot.missingStations(for: lesson).first { snapshot.isGrammarCovered($0.id) }
    }

    private func start(_ stop: RoadStop) {
        switch stop.kind {
        case .lesson(let lesson):
            // Wer die Lektion schon geschafft hat, entscheidet, ob die Wörter
            // nochmal vorgestellt werden oder ob es direkt mit den Übungen losgeht.
            if stop.state == .completed, ExerciseFactory(content: content).presentsVocab(lesson) {
                lessonToRepeat = lesson
            } else {
                startLesson(lesson, presentVocab: true)
            }
        case .challenge(let chapter): activeChallenge = chapter
        case .exam(let exam): activeExam = exam
        case .grammar(let rule):
            refreshStation = stop.needsRefresh
            activeStation = rule
        }
    }

    private func startLesson(_ lesson: CourseLesson, presentVocab: Bool) {
        self.presentVocab = presentVocab
        // Am Treffpunkt kommt nichts dazwischen: Er prüft genau diese Einheit.
        warmUp = lesson.isCheckpoint ? [] : settingsList.first.map {
            WarmUp.exercises(for: lesson, states: reviewStates, settings: $0, content: content)
        } ?? []
        activeLesson = lesson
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
