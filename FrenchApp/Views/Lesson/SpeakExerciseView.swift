import SwiftUI

/// Laut sprechen: ein einzelner Satz oder eine Rolle im Gespräch.
///
/// Beliebig viele Versuche, und „Überspringen“ geht immer — es zählt dann nur nicht.
/// Die Ansicht liegt im ScrollView der Elternansicht und bringt selbst weder
/// ScrollView noch Hintergrund mit.
struct SpeakExerciseView: View {
    let exercise: SpeakExercise
    let level: CEFRLevel
    /// BCP-47, z. B. "fr-FR".
    let language: String
    /// true = alle eigenen Zeilen verstanden, false = übersprungen (zählt nicht).
    let onDone: (Bool) -> Void

    @State private var service = PronunciationService()
    /// Wie viele Zeilen schon zu sehen sind; die letzte davon ist die aktuelle.
    @State private var shownCount = 0
    @State private var assessment: PronunciationScorer.Assessment?
    /// Die aktuelle eigene Zeile wurde verstanden.
    @State private var passed = false
    /// `onDone` wurde gerufen — danach passiert nichts mehr.
    @State private var finished = false
    /// Zählt bei Abbruch und Verschwinden hoch; ältere Callbacks laufen dann ins Leere.
    @State private var generation = 0
    @State private var requestingAccess = false
    @State private var demoRecording = false

    @Environment(\.scrollToEnd) private var scrollToEnd

    /// Pause, bevor es nach einer vorgelesenen Zeile weitergeht.
    private static let pauseAfterSpeech = 0.3
    /// Pause, nachdem die eigene Zeile verstanden wurde.
    private static let pauseAfterPass = 0.6
    /// Erst vorlesen, wenn die vorige Übung weg ist — ihr Verschwinden stoppt die Sprachausgabe.
    private static let startDelay = 0.45

    private var isDemo: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--demo-speak")
        #else
        return false
        #endif
    }

    private var currentIndex: Int { shownCount - 1 }

    private var currentLine: DialogueLine? {
        exercise.lines.indices.contains(currentIndex) ? exercise.lines[currentIndex] : nil
    }

    /// Beim Einzelsatz ist die eine Zeile immer die eigene.
    private func isOwn(_ line: DialogueLine) -> Bool {
        !exercise.isRole || line.isLearner
    }

    private var awaitsRecording: Bool {
        guard !finished, !passed, let line = currentLine else { return false }
        return isOwn(line)
    }

    /// Alle eigenen Zeilen sind geschafft, es fehlen höchstens noch fremde.
    private var spokeEverything: Bool {
        guard exercise.isRole, shownCount > 0 else { return false }
        return !exercise.lines[(passed ? shownCount : currentIndex)...].contains(where: isOwn)
    }

    private var isRecording: Bool { demoRecording || service.status == .recording }

    private var isBusy: Bool { isRecording || service.status == .processing || requestingAccess }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading

            if exercise.isRole {
                conversation
            } else if let line = exercise.lines.first {
                sentenceCard(line)
            }

            if let assessment {
                resultView(assessment)
            }

            controls
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear(perform: start)
        .onDisappear {
            // Zuerst die Generation: `stop()` ruft ein offenes `onFinish` sofort auf.
            generation += 1
            demoRecording = false
            requestingAccess = false
            service.cancel()
            SpeechService.shared.stop()
        }
    }

    // MARK: - Aufgabe

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(exercise.instruction)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(.secondary)
            if let title = exercise.title, !title.isEmpty {
                Text(title)
                    .font(.title3.weight(.black))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let intro = exercise.intro, !intro.isEmpty {
                Text(intro)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func sentenceCard(_ line: DialogueLine) -> some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(line.text)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                SpeakerButton(speech: speech(for: line), level: level)
                    .disabled(isBusy)
            }
            .frame(maxWidth: .infinity)

            if let translation = line.translation {
                Text(translation)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .panelBackground(radius: 16)
    }

    // MARK: - Gespräch

    private var conversation: some View {
        VStack(spacing: 12) {
            ForEach(0..<min(shownCount, exercise.lines.count), id: \.self) { index in
                row(exercise.lines[index], isCurrent: index == currentIndex)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    @ViewBuilder
    private func row(_ line: DialogueLine, isCurrent: Bool) -> some View {
        if line.isLearner {
            ownRow(line, isActive: isCurrent && !finished)
        } else if line.speaker.isEmpty {
            narratorRow(line)
        } else {
            otherRow(line)
        }
    }

    private func otherRow(_ line: DialogueLine) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            avatar(line)

            VStack(alignment: .leading, spacing: 3) {
                Text(line.speaker)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                lineTexts(line)
            }
            .padding(.vertical, 10)
            .padding(.trailing, 14)
            .padding(.leading, 12 + SpeechBubbleShape.tailWidth)
            .background {
                ZStack {
                    SpeechBubbleShape().fill(Theme.surface)
                    SpeechBubbleShape().stroke(Theme.surfaceEdge, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                }
            }

            Spacer(minLength: 32)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func avatar(_ line: DialogueLine) -> some View {
        if let member = line.member {
            CastHead(member: member, mood: line.mood, size: 36)
        } else {
            Text(String(line.speaker.prefix(1)))
                .font(.headline.weight(.black))
                .foregroundStyle(.secondary)
                .frame(width: 36, height: 36)
                .background(Theme.surface, in: Circle())
                .overlay(Circle().stroke(Theme.surfaceEdge, lineWidth: 2))
                .accessibilityHidden(true)
        }
    }

    private func ownRow(_ line: DialogueLine, isActive: Bool) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: 44)

            VStack(alignment: .trailing, spacing: 3) {
                Text("Du")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    // Nur an der offenen Zeile: Ein Antippen während fremder Zeilen
                    // würde das Gespräch vorzeitig weiterschalten.
                    if isActive {
                        SpeakerButton(speech: speech(for: line), level: level, font: .body)
                            .disabled(isBusy)
                    }
                    lineTexts(line, alignment: .trailing)
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            .background(
                Theme.accent.opacity(isActive ? 0.2 : 0.1),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                if isActive {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Theme.accent, lineWidth: 2)
                }
            }
        }
    }

    private func narratorRow(_ line: DialogueLine) -> some View {
        lineTexts(line, alignment: .center)
            .italic()
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
    }

    private func lineTexts(_ line: DialogueLine, alignment: HorizontalAlignment = .leading) -> some View {
        let textAlignment: TextAlignment = alignment == .trailing ? .trailing
            : alignment == .center ? .center : .leading

        return VStack(alignment: alignment, spacing: 2) {
            Text(line.text)
                .font(.body.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
            if let translation = line.translation {
                Text(translation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(textAlignment)
    }

    // MARK: - Bewertung

    private func resultView(_ assessment: PronunciationScorer.Assessment) -> some View {
        let color = assessment.isPass ? Theme.success : Theme.warning

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: assessment.verdict.symbol)
                    .font(.title2)
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
                Text(assessment.isPass ? assessment.verdict.title : String(localized: "Fast! Versuch's nochmal"))
                    .font(.headline)
                Spacer(minLength: 0)
            }

            FlowLayout(spacing: 6) {
                ForEach(assessment.words) { word in
                    Text(word.word)
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            (word.matched ? Theme.success : Theme.danger).opacity(0.14),
                            in: Capsule()
                        )
                        .foregroundStyle(word.matched ? Theme.success : Theme.danger)
                        .accessibilityLabel(word.matched
                            ? String(localized: "\(word.word): verstanden")
                            : String(localized: "\(word.word): nicht verstanden"))
                }
            }

            if !assessment.isPass {
                if assessment.transcript.isEmpty {
                    Text("Nichts verstanden — sprich etwas lauter und deutlicher.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Verstanden: „\(assessment.transcript)“")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelBackground(radius: 16)
    }

    // MARK: - Steuerung

    @ViewBuilder
    private var controls: some View {
        if !finished {
            VStack(spacing: 10) {
                if service.status == .denied {
                    blockedCard(
                        message: String(localized: "Kein Mikrofon-Zugriff. In den iOS-Einstellungen kannst du ihn erlauben."),
                        showsSettings: true
                    )
                } else if service.status == .unavailable {
                    blockedCard(
                        message: String(localized: "Spracherkennung gerade nicht verfügbar."),
                        showsSettings: false
                    )
                } else if awaitsRecording {
                    recordingHint
                    micButton
                }

                Button {
                    // Wer nur noch die letzten fremden Zeilen überspringt, hat alles gesprochen.
                    finish(success: spokeEverything)
                } label: {
                    VStack(spacing: 2) {
                        Text("Überspringen")
                            .font(.subheadline.weight(.bold))
                        Text("Zählt dann nicht")
                            .font(.caption2)
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var recordingHint: some View {
        if isRecording {
            Text("Aufnahme läuft — tippe zum Beenden")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if !service.transcript.isEmpty {
                Text(service.transcript)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } else if service.status == .processing {
            Text("Wird ausgewertet …")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var micButton: some View {
        Button(action: micTapped) {
            HStack(spacing: 10) {
                if service.status == .processing {
                    ProgressView()
                } else {
                    Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                        .symbolEffect(.pulse, isActive: isRecording)
                }
                Text(micLabel)
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        .buttonStyle(.chunky(isRecording ? Theme.danger : Theme.accent))
        .disabled(service.status == .processing || requestingAccess || demoRecording)
        .accessibilityLabel(isRecording
            ? String(localized: "Aufnahme beenden")
            : String(localized: "Satz nachsprechen und aufnehmen"))
    }

    private var micLabel: String {
        if isRecording { return String(localized: "Stopp") }
        if service.status == .processing { return String(localized: "Auswerten …") }
        return assessment == nil
            ? String(localized: "Aufnehmen")
            : String(localized: "Nochmal versuchen")
    }

    private func blockedCard(message: String, showsSettings: Bool) -> some View {
        VStack(spacing: 12) {
            Label(message, systemImage: showsSettings ? "mic.slash.fill" : "waveform.slash")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            if showsSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Einstellungen öffnen", destination: url)
                    .font(.headline)
            }
            Button {
                finish(success: false)
            } label: {
                Text("Ohne Sprechen weiter")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.chunky())
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .panelBackground(radius: 16)
    }

    // MARK: - Ablauf

    private func speech(for line: DialogueLine) -> SpeechText {
        line.audio ?? SpeechText(text: line.text, language: language)
    }

    /// Erster Start — oder Wiederaufnahme, falls die Ansicht kurz weg war.
    private func start() {
        guard !finished else { return }
        if !exercise.isRole {
            guard shownCount == 0, let line = exercise.lines.first else { return }
            shownCount = 1
            after(Self.startDelay) {
                // Wer schon aufnimmt, soll nicht übertönt werden.
                guard !isBusy else { return }
                SpeechService.shared.speak(speech(for: line), level: level)
            }
        } else if shownCount == 0 {
            after(Self.startDelay) { showNext() }
        } else if passed {
            showNext()
        } else if let line = currentLine, !isOwn(line) {
            play(line)
        }
    }

    /// Führt `action` nach der Pause aus, sofern sich inzwischen nichts geändert hat.
    private func after(_ seconds: Double, perform action: @escaping @MainActor () -> Void) {
        let token = generation
        let index = shownCount
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard token == generation, index == shownCount, !finished else { return }
            action()
        }
    }

    private func showNext() {
        guard !finished else { return }
        guard shownCount < exercise.lines.count else {
            finish(success: true)
            return
        }
        assessment = nil
        passed = false
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            shownCount += 1
        }
        scrollToEnd()
        let line = exercise.lines[shownCount - 1]
        if !isOwn(line) { play(line) }
    }

    /// Liest eine fremde Zeile vor und geht danach von selbst weiter.
    private func play(_ line: DialogueLine) {
        let token = generation
        let index = shownCount
        SpeechService.shared.speak(speech(for: line), level: level) {
            Task { @MainActor in
                guard token == generation, index == shownCount else { return }
                after(Self.pauseAfterSpeech) { showNext() }
            }
        }
    }

    private func micTapped() {
        guard awaitsRecording, let line = currentLine else { return }

        if isDemo {
            runDemoRecording(line)
            return
        }

        switch service.status {
        case .recording:
            let token = generation
            let index = shownCount
            service.stopRecording { transcript in
                guard token == generation, index == shownCount, !finished else { return }
                handle(PronunciationScorer.assess(target: line.text, transcript: transcript, language: language))
            }
        case .idle:
            // Berechtigung erst jetzt anfragen; ist sie erteilt, kommt keine Abfrage mehr.
            guard !requestingAccess else { return }
            requestingAccess = true
            let token = generation
            Task { @MainActor in
                let granted = await service.requestAccess()
                guard token == generation, !finished else { return }
                requestingAccess = false
                guard granted else { return }
                SpeechService.shared.stop()
                assessment = nil
                service.startRecording(language: language, target: line.text)
            }
        default:
            break
        }
    }

    /// Für Screenshots (`--demo-speak`): ohne Mikrofon, nach 1 s bestanden.
    private func runDemoRecording(_ line: DialogueLine) {
        guard !demoRecording else { return }
        SpeechService.shared.stop()
        assessment = nil
        demoRecording = true
        after(1) {
            demoRecording = false
            handle(PronunciationScorer.assess(target: line.text, transcript: line.text, language: language))
        }
    }

    private func handle(_ result: PronunciationScorer.Assessment) {
        assessment = result
        if exercise.isRole { scrollToEnd() }
        guard result.isPass else {
            Haptics.wrong()
            SoundFX.play(.wrong)
            return
        }
        passed = true
        if exercise.isRole {
            // Beim Einzelsatz spielt das Feedback-Banner den Ton.
            Haptics.correct()
            SoundFX.play(.correct)
            after(Self.pauseAfterPass) { showNext() }
        } else {
            finish(success: true)
        }
    }

    /// Ruft `onDone` genau einmal.
    private func finish(success: Bool) {
        guard !finished else { return }
        finished = true
        generation += 1
        demoRecording = false
        service.cancel()
        SpeechService.shared.stop()
        onDone(success)
    }
}
