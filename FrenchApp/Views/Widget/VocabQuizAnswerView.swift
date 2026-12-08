import SwiftUI
import WidgetKit

/// Die Widget-Frage in der App. Öffnet sich, wenn ein Tipp aufs Widget die App
/// startet statt die Antwort zu zählen (iOS schaltet Widget-Knöpfe ab, solange
/// das iPhone gesperrt ist). Die Antwort landet im selben Zustand wie ein Tipp
/// im Widget — das Widget zeigt danach Haken/Kreuz und in 10 Minuten die nächste Vokabel.
struct VocabQuizAnswerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var snapshot: VocabQuizSnapshot?

    private let store = VocabQuizStore.shared

    var body: some View {
        VStack(spacing: 18) {
            if let snapshot {
                FoxView(mood: mood(snapshot), size: 96)
                    .padding(.top, 12)
                VStack(spacing: 6) {
                    Text("Was heißt …?")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Text(snapshot.question.prompt)
                        .font(.system(size: 34, weight: .heavy))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                }
                VStack(spacing: 10) {
                    ForEach(Array(snapshot.question.options.enumerated()), id: \.offset) { index, option in
                        optionButton(option, index: index, snapshot: snapshot)
                    }
                }
                if snapshot.isAnswered {
                    result(snapshot)
                }
                Spacer(minLength: 0)
                Button {
                    dismiss()
                } label: {
                    Text(snapshot.isAnswered ? "Fertig" : "Später")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(snapshot.isAnswered ? ChunkyButtonStyle.chunky() : ChunkyButtonStyle.chunkyGhost())
            } else {
                Spacer()
                ProgressView()
                Spacer()
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .fontDesign(.rounded)
        .presentationDragIndicator(.visible)
        .onAppear(perform: load)
    }

    private func optionButton(_ option: String, index: Int, snapshot: VocabQuizSnapshot) -> some View {
        let mark = snapshot.mark(for: index)
        return Button {
            answer(index)
        } label: {
            HStack {
                Text(option)
                    .font(.body.weight(.bold))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if mark == .correct {
                    Image(systemName: "checkmark.circle.fill").bounceIn()
                } else if mark == .wrongChoice {
                    Image(systemName: "xmark.circle.fill").bounceIn()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(OptionTileStyle(state: tileState(mark)))
        .disabled(snapshot.isAnswered)
        .shake(trigger: mark == .wrongChoice ? 1 : 0)
    }

    private func result(_ snapshot: VocabQuizSnapshot) -> some View {
        VStack(spacing: 4) {
            Text(snapshot.wasCorrect ? "Richtig!" : "Leider falsch")
                .font(.title3.weight(.heavy))
                .foregroundStyle(snapshot.wasCorrect ? Theme.success : Theme.danger)
            if let next = snapshot.nextQuestionDate {
                Text("Nächste Vokabel um \(next, style: .time)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .bounceIn()
    }

    private func mood(_ snapshot: VocabQuizSnapshot) -> FoxMood {
        guard snapshot.isAnswered else { return .thinking }
        return snapshot.wasCorrect ? .cheer : .oops
    }

    private func tileState(_ mark: VocabQuizOptionMark) -> TileState {
        switch mark {
        case .open: return .idle
        case .correct: return .correct
        case .wrongChoice: return .wrong
        case .faded: return .dimmed
        }
    }

    /// Dieselbe Frage wie im Widget — `refreshedTimeline` zieht den Zustand
    /// auf jetzt (nach Ablauf der 10 Minuten ist schon die nächste dran).
    private func load() {
        snapshot = store.refreshedTimeline().first
        // Dev-Flags für Screenshots: Antwort ohne Tippen.
        let arguments = ProcessInfo.processInfo.arguments
        if let snapshot, !snapshot.isAnswered {
            if arguments.contains("--demo-answer") {
                answer(snapshot.question.correctIndex)
            } else if arguments.contains("--demo-wrong") {
                answer((snapshot.question.correctIndex + 1) % snapshot.question.options.count)
            }
        }
    }

    private func answer(_ index: Int) {
        guard let current = snapshot, !current.isAnswered else { return }
        store.update { $0.answer(questionID: current.question.id, choice: index, now: .now) }
        let updated = store.refreshedTimeline().first
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            snapshot = updated
        }
        if updated?.wasCorrect == true {
            Haptics.correct()
            SoundFX.play(.correct)
        } else {
            Haptics.wrong()
            SoundFX.play(.wrong)
        }
        WidgetCenter.shared.reloadTimelines(ofKind: VocabQuizStore.widgetKind)
    }
}
