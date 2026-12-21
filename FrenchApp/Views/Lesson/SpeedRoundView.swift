import SwiftUI

/// Blitzrunde: 45 Sekunden, nur bekannte Wörter, eigener Rekord.
struct SpeedRoundView: View {
    let content: ContentStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var game: SpeedRoundGame
    @State private var best: Int
    @State private var isRecord = false
    /// Gewählte Antwort, solange kurz zu sehen ist, ob sie stimmt.
    @State private var selected: Int?
    @State private var confetti = 0

    init(content: ContentStore, snapshot: ProgressSnapshot) {
        self.content = content
        _game = State(initialValue: SpeedRoundGame(content: content, snapshot: snapshot))
        _best = State(initialValue: SpeedRound.best(content.direction))
    }

    var body: some View {
        VStack(spacing: 0) {
            SessionHeader(
                progress: Double(game.remaining) / Double(SpeedRound.duration),
                counter: game.phase == .running ? "\(game.remaining) s" : nil,
                color: game.remaining <= 10 && game.phase == .running ? Theme.danger : Theme.sun
            ) { dismiss() }
            .padding(.horizontal)
            .padding(.top, 12)

            switch game.phase {
            case .ready: readyView
            case .running: runningView
            case .finished: finishedView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SessionBackdrop())
        .overlay { ConfettiView(trigger: confetti) }
        .interactiveDismissDisabled(game.phase == .running)
        .task(id: game.phase == .running) {
            while game.phase == .running, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                // Im Hintergrund läuft die Zeit nicht weiter.
                if scenePhase == .active { game.tick() }
            }
        }
        .onChange(of: game.phase) { _, phase in
            guard phase == .finished else { return }
            isRecord = SpeedRound.saveBest(game.correct, direction: content.direction)
            best = SpeedRound.best(content.direction)
            if isRecord { confetti += 1 }
            SoundFX.play(.complete)
            Haptics.celebrate()
        }
        #if DEBUG
        .task {
            // `--demo-speed-result`: spielt sofort 14 Antworten und beendet die Runde.
            guard ProcessInfo.processInfo.arguments.contains("--demo-speed-result") else { return }
            game.start()
            for index in 0..<14 {
                if let current = game.current { game.answer(index % 5 == 4 ? current.correctIndex + 1 : current.correctIndex) }
                game.next()
            }
            for _ in 0..<SpeedRound.duration { game.tick() }
        }
        #endif
    }

    private var readyView: some View {
        VStack(spacing: 18) {
            Spacer()
            FoxView(mood: .wave, size: 130)
            Text("Blitzrunde")
                .font(.largeTitle.weight(.black))
            Text("\(SpeedRound.duration) Sekunden, nur Wörter, die du schon kennst. Wie viele schaffst du?")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            if best > 0 {
                Label("Dein Rekord: \(best)", systemImage: "trophy.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.sun.edge)
            }
            Spacer()
            bigButton("Los!", color: Theme.success) { game.start() }
        }
        .padding(20)
    }

    private var runningView: some View {
        VStack(spacing: 22) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill").foregroundStyle(Theme.sun)
                Text("\(game.correct)")
                    .font(.title.weight(.black).monospacedDigit())
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(game.correct) richtig"))
            .padding(.top, 18)

            if let question = game.current {
                Text(question.prompt)
                    .font(.system(.largeTitle, design: .rounded, weight: .black))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: 120)

                VStack(spacing: 12) {
                    ForEach(question.options.indices, id: \.self) { index in
                        Button { choose(index, question: question) } label: {
                            Text(question.options[index])
                                .font(.title3.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                        }
                        .buttonStyle(OptionTileStyle(state: tileState(index, question: question)))
                        .disabled(selected != nil)
                    }
                }
                .id(game.round)
                .transition(.opacity)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
    }

    private var finishedView: some View {
        VStack(spacing: 18) {
            Spacer()
            FoxCarView(mood: .cheer, isDriving: true, size: 170)
            Text(isRecord ? "Neuer Rekord!" : "Zeit um!")
                .font(.largeTitle.weight(.black))
            Text("\(game.correct)")
                .font(.system(size: 76, weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.success)
            Text(game.wrong == 0 ? "richtig, ohne einen Fehler" : "richtig, \(game.wrong) daneben")
                .font(.headline)
                .foregroundStyle(.secondary)
            if !isRecord, best > 0 {
                Label("Dein Rekord: \(best)", systemImage: "trophy.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.sun.edge)
            }
            Spacer()
            Button("Nochmal") { game.start() }
                .font(.headline)
                .padding(.vertical, 6)
            bigButton("Fertig", color: Theme.success) { dismiss() }
        }
        .padding(20)
    }

    private func bigButton(_ title: LocalizedStringKey, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.chunky(color))
    }

    private func tileState(_ index: Int, question: SpeedRound.Question) -> TileState {
        guard let selected else { return .idle }
        if index == question.correctIndex { return .correct }
        return index == selected ? .wrong : .dimmed
    }

    private func choose(_ index: Int, question: SpeedRound.Question) {
        guard selected == nil else { return }
        selected = index
        let correct = game.answer(index)
        if correct { Haptics.correct(); SoundFX.play(.pop) } else { Haptics.wrong() }
        // Bei einem Fehler kurz länger stehen lassen: So sieht man die Lösung.
        DispatchQueue.main.asyncAfter(deadline: .now() + (correct ? 0.25 : 0.9)) {
            withAnimation(.easeOut(duration: 0.15)) {
                selected = nil
                game.next()
            }
        }
    }
}
