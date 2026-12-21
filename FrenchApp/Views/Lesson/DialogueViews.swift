import SwiftUI

private struct ScrollToEndKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    /// Rollt die Lektion ans Ende: für Gespräche, die nach unten wachsen.
    var scrollToEnd: () -> Void {
        get { self[ScrollToEndKey.self] }
        set { self[ScrollToEndKey.self] = newValue }
    }
}

/// Eine Sprechblase im Gespräch: andere Figuren links mit Kopf, man selbst rechts.
/// Antippen zeigt die Übersetzung und liest die Zeile vor.
struct DialogueBubble: View {
    let line: DialogueLine
    var level: CEFRLevel = .a1
    /// Textstellen zum Hervorheben (neue Wörter).
    var marks: [Range<String.Index>] = []
    /// Übersetzung immer zeigen (nach der eigenen Antwort).
    var alwaysTranslated = false
    var isSpeaking = false
    /// Wird die Blase angetippt, zusätzlich zur Übersetzung.
    var onTap: (() -> Void)?

    @State private var showsTranslation = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if line.isLearner {
                Spacer(minLength: 44)
            } else if !line.speaker.isEmpty {
                avatar
            }
            Button(action: tap) { bubble }
                .buttonStyle(.plain)
                .accessibilityHint("Zeigt die Übersetzung und liest vor")
            if !line.isLearner { Spacer(minLength: 32) }
        }
    }

    @ViewBuilder
    private var avatar: some View {
        if let member = line.member {
            CastHead(member: member, mood: isSpeaking ? .talking : line.mood, size: 40)
        } else {
            Text(line.speaker.prefix(1))
                .font(.headline.weight(.black))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(Theme.fox, in: Circle())
                .accessibilityHidden(true)
        }
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 3) {
            if !line.speaker.isEmpty {
                Text(line.isLearner ? "\(line.speaker) (du)" : line.speaker)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(line.isLearner ? Theme.accent : Color.secondary)
            }
            Text(markedText)
                .font(.body.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            if showsTranslation || alwaysTranslated, let translation = line.translation {
                Text(translation)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background {
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            shape.fill(Theme.surface)
            if line.isLearner { shape.fill(Theme.accent.opacity(0.14)) }
            shape.strokeBorder(
                isSpeaking ? Theme.accent : (line.isLearner ? Theme.accent.opacity(0.4) : Theme.surfaceEdge),
                lineWidth: 2
            )
        }
        .contentShape(Rectangle())
    }

    private var markedText: AttributedString {
        var text = AttributedString(line.text)
        for range in marks {
            guard let target = Range(range, in: text) else { continue }
            text[target].foregroundColor = Theme.accent
            text[target].underlineStyle = .single
        }
        return text
    }

    private func tap() {
        withAnimation(.easeOut(duration: 0.2)) { showsTranslation.toggle() }
        if let onTap {
            onTap()
        } else if let audio = line.audio {
            SpeechService.shared.speak(audio, level: level)
        }
    }
}

// MARK: - Szene

/// Szene der Geschichte: Die Zeilen werden nacheinander vorgelesen und erscheinen dabei.
struct SceneView: View {
    let scene: SceneExercise
    var level: CEFRLevel = .a1
    let onContinue: () -> Void

    @Environment(\.scrollToEnd) private var scrollToEnd

    /// So viele Zeilen sind schon zu sehen.
    @State private var shown = 1
    @State private var speakingIndex: Int?
    /// Ändert sich bei jedem Start/Stopp — alte Vorlese-Callbacks laufen dann ins Leere.
    @State private var playback = 0
    @State private var finishedOnce = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(scene.instruction)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(.secondary)
                if let title = scene.title {
                    Text(title)
                        .font(.title2.weight(.black))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let intro = scene.intro {
                    Text(intro)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(scene.lines.prefix(shown).enumerated()), id: \.offset) { index, line in
                    DialogueBubble(
                        line: line,
                        level: level,
                        marks: scene.markedRanges(in: line.text),
                        isSpeaking: speakingIndex == index
                    ) { play(from: index, chain: false) }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }

            if finishedOnce {
                Label("Tippe auf eine Zeile für die Übersetzung", systemImage: "hand.tap.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Button {
                    if speakingIndex != nil, !finishedOnce { reveal() } else { play(from: 0, chain: true) }
                } label: {
                    Label(
                        speakingIndex != nil && !finishedOnce ? "Alles zeigen" : "Nochmal hören",
                        systemImage: speakingIndex != nil && !finishedOnce ? "text.bubble" : "speaker.wave.2.fill"
                    )
                    .font(.subheadline.weight(.bold))
                    .padding(.vertical, 5)
                }
                .buttonStyle(.chunkyOutlined())

                Button(action: finish) {
                    Text("Weiter")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.chunky())
                .disabled(!finishedOnce)
            }
        }
        .onAppear { play(from: 0, chain: true) }
        .onDisappear(perform: stop)
    }

    private func play(from index: Int, chain: Bool) {
        playback += 1
        speak(index, chain: chain, token: playback)
    }

    private func speak(_ index: Int, chain: Bool, token: Int) {
        guard token == playback, scene.lines.indices.contains(index) else { return }
        if index + 1 > shown {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { shown = index + 1 }
            scrollToEnd()
        }
        speakingIndex = index
        guard let audio = scene.lines[index].audio else { return ended(index, chain: chain, token: token) }
        SpeechService.shared.speak(audio, level: level) { ended(index, chain: chain, token: token) }
    }

    private func ended(_ index: Int, chain: Bool, token: Int) {
        // `stop()` im SpeechService löst den Callback der alten Zeile ebenfalls aus.
        guard token == playback else { return }
        speakingIndex = nil
        guard chain else { return }
        if index + 1 < scene.lines.count {
            speakingIndex = index + 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { speak(index + 1, chain: true, token: token) }
        } else {
            withAnimation { finishedOnce = true }
        }
    }

    /// Wer nicht zuhören will oder kann, sieht sofort alles.
    private func reveal() {
        stop()
        withAnimation { shown = scene.lines.count; finishedOnce = true }
    }

    private func finish() {
        stop()
        onContinue()
    }

    private func stop() {
        playback += 1
        speakingIndex = nil
        SpeechService.shared.stop()
    }
}

// MARK: - Du bist Paul

/// Das Gespräch bis zur laufenden Antwort. Bleibt beim Weitergehen stehen und wächst.
struct ConversationView: View {
    let title: String?
    let lines: [DialogueLine]
    let level: CEFRLevel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.title2.weight(.black))
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                DialogueBubble(line: line, level: level)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: lines.count)
    }
}

/// Eine Antwort im Gespräch: auswählen oder tippen, danach reagiert der Partner.
struct RoleplayTurnView: View {
    let exercise: RoleplayExercise
    /// Was der Partner gerade gesagt hat — wird beim Erscheinen vorgelesen.
    let prompt: DialogueLine?
    let level: CEFRLevel
    let onAnswered: (AnswerOutcome) -> Void

    @State private var outcome: AnswerOutcome?
    @State private var isVisible = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch exercise.question {
            case .choice(let choice):
                MCExerciseView(exercise: choice, showsHeader: false, onAnswered: answered)
            case .typed(let input):
                TextInputExerciseView(exercise: input, autoFocus: false, showsHeader: false, onAnswered: answered)
            }

            if let outcome {
                if let spoken = exercise.spoken(for: outcome) {
                    DialogueBubble(line: spoken, level: level, alwaysTranslated: true)
                        .bounceIn()
                }
                if let reaction = exercise.reaction(to: outcome) {
                    DialogueBubble(line: reaction, level: level, alwaysTranslated: true)
                        .bounceIn(delay: 0.35)
                }
            }
        }
        .onAppear {
            isVisible = true
            if let audio = prompt?.audio { SpeechService.shared.speak(audio, level: level) }
        }
        .onDisappear { isVisible = false }
    }

    private func answered(_ result: AnswerOutcome) {
        // Erst melden, dann animieren: Andersherum zeichnet SwiftUI mitten in der
        // Meldung neu, verpasst das Ergebnis, und das Banner mit „Weiter“ bleibt aus.
        onAnswered(result)
        withAnimation { outcome = result }
        guard let audio = exercise.reaction(to: result)?.audio else { return }
        // Erst der Ton für richtig/falsch, dann die Reaktion.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            guard isVisible else { return }
            SpeechService.shared.speak(audio, level: level)
        }
    }
}
