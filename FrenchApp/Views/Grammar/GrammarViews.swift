import SwiftUI
import SwiftData

/// Grammatik-Übersicht (Spec Screen 5): Themen nach Niveau. Ein Thema
/// schaltet sich frei, sobald die verknüpfte Lektion abgeschlossen ist —
/// vorher zeigt die Liste nur den Titel mit Schloss. Gemeistert ist es, wenn
/// die Grammatik-Station auf der Straße bestanden ist.
struct GrammarListView: View {
    @Query private var progress: [LessonProgress]
    @Query private var grammarProgress: [GrammarProgress]
    @Query private var settingsList: [UserSettings]
    @State private var showMixedPractice = false

    private var content: ContentStore { settingsList.first?.content ?? .shared }

    private var snapshot: ProgressSnapshot {
        ProgressSnapshot(progress: progress, grammar: grammarProgress, content: content)
    }

    private var unlockedRules: [GrammarRule] {
        content.grammarRules.filter { snapshot.isGrammarCovered($0.id) }
    }

    var body: some View {
        NavigationStack {
            List {
                if !unlockedRules.isEmpty {
                    Section {
                        Button {
                            showMixedPractice = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "dumbbell.fill")
                                    .foregroundStyle(Theme.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Grammatik-Training")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(Color.primary)
                                    Text("Gemischte Übungen aus deinen \(unlockedRules.count) freigeschalteten Themen")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }

                ForEach(content.levels) { level in
                    Section {
                        ForEach(content.grammarRules(for: level)) { rule in
                            if snapshot.isGrammarCovered(rule.id) {
                                NavigationLink(value: rule) {
                                    HStack {
                                        Text(rule.title)
                                        Spacer()
                                        GrammarStatusBadge(rule: rule, snapshot: snapshot)
                                    }
                                }
                            } else {
                                HStack {
                                    Text(rule.title)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Image(systemName: "lock.fill")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                    } header: {
                        HStack {
                            LevelBadge(level: level)
                            Text(level.subtitle)
                            Spacer()
                            let (done, total) = snapshot.grammarProgress(level)
                            Text("\(done)/\(total) gemeistert")
                                .font(.caption.weight(.heavy).monospacedDigit())
                                .foregroundStyle(done == total && total > 0 ? Theme.success : .secondary)
                        }
                    } footer: {
                        if level == content.levels.first {
                            Text("Themen schalten sich frei, sobald du die passende Lektion abgeschlossen hast. Bestehe die Station auf der Grammatik-Straße (ab \(Int((GrammarMastery.threshold * 100).rounded())) %), um ein Thema zu meistern — erst dann öffnet sich die Niveau-Prüfung.")
                        }
                    }
                }
            }
            .themedList()
            .navigationTitle("Grammatik")
            .navigationDestination(for: GrammarRule.self) { rule in
                GrammarDetailView(rule: rule)
            }
            .fullScreenCover(isPresented: $showMixedPractice) {
                GrammarPracticeView(rules: unlockedRules, content: content)
            }
        }
    }
}

/// Grammatik-Detailseite: Erklärung auf Deutsch, Beispiele, typischer Fehler,
/// interaktive Konjugationstabellen, verknüpfte Lektionen.
struct GrammarDetailView: View {
    let rule: GrammarRule

    @Query private var progress: [LessonProgress]
    @Query private var grammarProgress: [GrammarProgress]
    @Query private var settingsList: [UserSettings]
    @State private var showPractice = false

    private var content: ContentStore { settingsList.first?.content ?? .shared }

    private var snapshot: ProgressSnapshot {
        ProgressSnapshot(progress: progress, grammar: grammarProgress, content: content)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    LevelBadge(level: rule.level)
                    Spacer()
                    if snapshot.isGrammarCovered(rule.id) {
                        GrammarStatusBadge(rule: rule, snapshot: snapshot, showsLabel: true)
                    }
                }

                Text(.init(rule.explanation))
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)

                if !rule.examples.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Beispiele")
                            .font(.headline)
                        ForEach(rule.examples, id: \.fr) { example in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(example.fr)
                                        .font(.body.weight(.semibold))
                                    Text(example.de)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let target = content.pair.targetText(fr: example.fr, de: example.de) {
                                    SpeakerButton(
                                        speech: SpeechText(text: target, language: content.direction.targetLocaleID),
                                        level: rule.level
                                    )
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .panelBackground(radius: 10)
                        }
                    }
                }

                if let mistake = rule.typicalMistake {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.warning)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Typischer Fehler")
                                .font(.subheadline.bold())
                            Text(.init(mistake))
                                .font(.subheadline)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Theme.warning.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                }

                if let infinitives = rule.verbTables, !infinitives.isEmpty {
                    conjugationSection(infinitives)
                }

                practiceButton

                relatedLessons
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(rule.title)
        .navigationBarTitleDisplayMode(.large)
        .fullScreenCover(isPresented: $showPractice) {
            GrammarPracticeView(station: rule, content: content)
        }
    }

    /// Startet die Station dieser Regel — dasselbe wie der Halt auf der Grammatik-Straße.
    @ViewBuilder
    private var practiceButton: some View {
        if snapshot.isGrammarCovered(rule.id) {
            Button {
                showPractice = true
            } label: {
                Label(
                    snapshot.isGrammarMastered(rule.id) ? "Station wiederholen" : "Station üben",
                    systemImage: "pencil.and.list.clipboard"
                )
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.chunky(Theme.grammar))
        }
    }

    // MARK: - Konjugationstabellen

    private func conjugationSection(_ infinitives: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Konjugation")
                .font(.headline)

            ForEach(infinitives, id: \.self) { infinitive in
                if content.direction == .german {
                    if let verb = content.germanConjugator.verb(infinitive) {
                        GermanConjugationTable(verb: verb, conjugator: content.germanConjugator)
                    }
                } else if let verb = content.conjugator.verb(infinitive) {
                    ConjugationTable(verb: verb, conjugator: content.conjugator)
                }
            }
        }
    }

    private var relatedLessons: some View {
        let lessons = content.lessons(covering: rule.id)
        return Group {
            if !lessons.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Behandelt in")
                        .font(.headline)
                    ForEach(lessons) { lesson in
                        HStack {
                            Image(systemName: snapshot.isCompleted(lesson.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(snapshot.isCompleted(lesson.id) ? Theme.success : Color.secondary)
                            Text(lesson.title)
                                .font(.subheadline)
                            Spacer()
                        }
                        .padding(10)
                        .panelBackground(radius: 10)
                    }
                }
            }
        }
    }
}

/// Status eines freigeschalteten Themas: gemeistert (Sterne) oder noch offen.
struct GrammarStatusBadge: View {
    let rule: GrammarRule
    let snapshot: ProgressSnapshot
    var showsLabel = false

    var body: some View {
        if snapshot.isGrammarMastered(rule.id) {
            let stars = RoadMap.stars(for: snapshot.grammarScore(rule.id) ?? 1)
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { index in
                    Image(systemName: index < stars ? "star.fill" : "star")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(index < stars ? Theme.sun : Theme.locked)
                }
                if showsLabel {
                    Text("Gemeistert")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Theme.success)
                        .padding(.leading, 4)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Gemeistert, \(stars) Sterne"))
        } else {
            HStack(spacing: 4) {
                Image(systemName: "pencil.circle.fill")
                    .foregroundStyle(Theme.grammar)
                Text(snapshot.grammarScore(rule.id).map { "Bester Lauf \(Int(($0 * 100).rounded())) %" } ?? "Station offen")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Konjugationstabelle mit Tempus-Umschalter — direkt aus der Grammatik-Engine.
struct ConjugationTable: View {
    let verb: VerbEntry
    let conjugator: Conjugator

    @State private var tense: Conjugator.Tense = .present

    private var availableTenses: [Conjugator.Tense] {
        Conjugator.Tense.allCases.filter { tense in
            conjugator.form(of: verb, tense: tense, person: 0) != nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(verb.infinitive)
                    .font(.title3.bold())
                Text(verb.de)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(groupLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if availableTenses.count > 1 {
                if availableTenses.count <= 3 {
                    tensePicker.pickerStyle(.segmented)
                } else {
                    HStack {
                        Text("Zeitform")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        tensePicker.pickerStyle(.menu)
                    }
                }
            }

            VStack(spacing: 0) {
                let rows = conjugator.table(for: verb, tense: tense)
                ForEach(rows.indices, id: \.self) { index in
                    HStack {
                        Text(rows[index].pronoun)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(width: 80, alignment: .trailing)
                        Text(rows[index].form)
                            .font(.body.weight(.semibold))
                        Spacer()
                    }
                    .padding(.vertical, 6)
                    if index < rows.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .card()
    }

    private var tensePicker: some View {
        Picker("Zeit", selection: $tense) {
            ForEach(availableTenses, id: \.self) { t in
                Text(t.label).tag(t)
            }
        }
    }

    private var groupLabel: String {
        switch verb.group {
        case 1: return "1. Gruppe (-er)"
        case 2: return "2. Gruppe (-ir)"
        default: return "unregelmäßig"
        }
    }
}

/// Konjugationstabelle des Deutsch-Kurses — gleicher Aufbau, eigene Engine.
struct GermanConjugationTable: View {
    let verb: GermanVerbEntry
    let conjugator: GermanConjugator

    @State private var tense: GermanConjugator.Tense = .praesens

    private var availableTenses: [GermanConjugator.Tense] {
        conjugator.availableTenses(for: verb)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(verb.infinitive)
                    .font(.title3.bold())
                Text(verb.fr)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(typeLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if availableTenses.count > 1 {
                if availableTenses.count <= 3 {
                    tensePicker.pickerStyle(.segmented)
                } else {
                    HStack {
                        Text("Zeitform")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        tensePicker.pickerStyle(.menu)
                    }
                }
            }

            VStack(spacing: 0) {
                let rows = conjugator.table(for: verb, tense: tense)
                ForEach(rows.indices, id: \.self) { index in
                    HStack {
                        Text(rows[index].pronoun)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(width: 80, alignment: .trailing)
                        Text(rows[index].form)
                            .font(.body.weight(.semibold))
                        Spacer()
                    }
                    .padding(.vertical, 6)
                    if index < rows.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .card()
    }

    private var tensePicker: some View {
        Picker("Zeit", selection: $tense) {
            ForEach(availableTenses, id: \.self) { t in
                Text(t.label).tag(t)
            }
        }
    }

    private var typeLabel: String {
        switch verb.type {
        case "weak": return String(localized: "regelmäßig")
        case "strong": return String(localized: "stark")
        case "mixed": return String(localized: "gemischt")
        case "modal": return String(localized: "Modalverb")
        default: return String(localized: "unregelmäßig")
        }
    }
}
