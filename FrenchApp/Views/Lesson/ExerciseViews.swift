import SwiftUI

// MARK: - Multiple Choice

struct MCExerciseView: View {
    let exercise: MCExercise
    /// Im Prüfungsmodus false: die Auswahl wird markiert, aber nicht aufgelöst.
    var revealsSolution = true
    /// Ohne Figur und Sprechblase, nur der Auftrag — im Gespräch steht die Frage darüber.
    var showsHeader = true
    let onAnswered: (AnswerOutcome) -> Void

    @State private var selectedIndex: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: showsHeader ? 20 : 12) {
            if showsHeader {
                ExerciseHeader(
                    instruction: exercise.instruction,
                    prompt: exercise.prompt,
                    detail: exercise.promptDetail,
                    audio: exercise.promptAudio,
                    mood: reactionMood
                )
            } else {
                Text(exercise.instruction)
                    .font(.headline.weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 12) {
                ForEach(exercise.options.indices, id: \.self) { index in
                    let state = tileState(index)
                    Button {
                        select(index)
                    } label: {
                        HStack(spacing: 10) {
                            Text(exercise.options[index])
                                .font(.body.weight(.bold))
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            switch state {
                            case .correct:
                                Image(systemName: "checkmark.circle.fill").bounceIn()
                            case .wrong:
                                Image(systemName: "xmark.circle.fill").bounceIn()
                            case .selected:
                                Image(systemName: "checkmark.circle.fill").bounceIn()
                            default:
                                EmptyView()
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(OptionTileStyle(state: state))
                    .disabled(selectedIndex != nil)
                    .pop(trigger: state == .correct, scale: 1.05)
                    .shake(trigger: state == .wrong ? 1 : 0)
                    .bounceIn(delay: Double(index) * 0.06)
                }
            }
        }
        #if DEBUG
        .task {
            // Für Screenshots: tippt wie ein Mensch eine falsche Antwort an.
            guard ProcessInfo.processInfo.arguments.contains("--demo-tap-wrong") else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            select((exercise.correctIndex + 1) % exercise.options.count)
        }
        #endif
    }

    private func select(_ index: Int) {
        guard selectedIndex == nil else { return }
        selectedIndex = index
        onAnswered(AnswerOutcome(
            correct: index == exercise.correctIndex,
            userAnswer: exercise.options[index]
        ))
    }

    private var reactionMood: FoxMood {
        guard revealsSolution, let selected = selectedIndex else { return .idle }
        return selected == exercise.correctIndex ? .happy : .oops
    }

    private func tileState(_ index: Int) -> TileState {
        guard let selected = selectedIndex else { return .idle }
        if !revealsSolution {
            return index == selected ? .selected : .idle
        }
        if index == exercise.correctIndex { return .correct }
        if index == selected { return .wrong }
        return .dimmed
    }
}

// MARK: - Vorstellkarte (neues Wort zeigen, bevor es abgefragt wird)

struct VocabCardView: View {
    let card: VocabCard
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ExerciseHeader(
                instruction: card.instruction,
                prompt: card.word,
                detail: card.detail,
                audio: card.wordAudio
            )

            VStack(alignment: .leading, spacing: 14) {
                Text(card.translation)
                    .font(.title2.weight(.black))
                    .fixedSize(horizontal: false, vertical: true)

                if !card.forms.isEmpty {
                    Divider()
                    formsTable
                } else if let example = card.example {
                    Divider()
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(example)
                            .font(.body.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if let audio = card.exampleAudio {
                            SpeakerButton(speech: audio, level: .a1, font: .body)
                        }
                    }
                    if let translation = card.exampleTranslation {
                        Text(translation)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if let note = card.note, !note.isEmpty {
                    Divider()
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panelBackground()
            .bounceIn(delay: 0.12)

            Button(action: onContinue) {
                Text("Weiter")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.chunky())
            .bounceIn(delay: 0.2)
        }
        .onAppear {
            // Ein neues Wort hört man gleich einmal.
            if let audio = card.wordAudio {
                SpeechService.shared.speak(audio, level: .a1)
            }
        }
    }

    /// Tabellenkarte: Pronomen rechtsbündig, Form fett, jede Zeile zum Anhören.
    private var formsTable: some View {
        VStack(spacing: 0) {
            ForEach(card.forms.indices, id: \.self) { index in
                let row = card.forms[index]
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(row.pronoun)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 84, alignment: .trailing)
                    Text(row.form)
                        .font(.body.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if let audio = row.audio {
                        SpeakerButton(speech: audio, level: .a1, font: .body)
                    }
                }
                .padding(.vertical, 6)
                if index < card.forms.count - 1 {
                    Divider()
                }
            }
        }
    }
}

// MARK: - Matching (Wortpaare zuordnen)

struct MatchingExerciseView: View {
    struct Item: Identifiable, Equatable {
        let id: String
        let pairID: String
        let text: String
    }

    let exercise: MatchingExercise
    let onAnswered: (AnswerOutcome) -> Void

    @State private var leftItems: [Item] = []
    @State private var rightItems: [Item] = []
    @State private var matched: Set<String> = []
    @State private var selectedLeft: Item?
    @State private var selectedRight: Item?
    @State private var wrongPair: (String, String)?
    @State private var shakes: [String: Int] = [:]
    @State private var hadMistake = false
    @State private var finished = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ExerciseHeader(
                instruction: exercise.instruction,
                prompt: "Französisch ↔ Deutsch",
                detail: nil,
                mood: finished ? .cheer : (wrongPair != nil ? .oops : .idle)
            )

            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 12) {
                    ForEach(Array(leftItems.enumerated()), id: \.element.id) { index, item in
                        matchButton(item, isLeft: true)
                            .bounceIn(delay: Double(index) * 0.05)
                    }
                }
                VStack(spacing: 12) {
                    ForEach(Array(rightItems.enumerated()), id: \.element.id) { index, item in
                        matchButton(item, isLeft: false)
                            .bounceIn(delay: 0.03 + Double(index) * 0.05)
                    }
                }
            }
        }
        .onAppear(perform: setup)
    }

    private func setup() {
        guard leftItems.isEmpty else { return }
        leftItems = exercise.pairs
            .map { Item(id: "l_\($0.id)", pairID: $0.id, text: $0.fr) }
            .shuffled()
        rightItems = exercise.pairs
            .map { Item(id: "r_\($0.id)", pairID: $0.id, text: $0.de) }
            .shuffled()
    }

    private func matchButton(_ item: Item, isLeft: Bool) -> some View {
        let isMatched = matched.contains(item.pairID)
        let isSelected = (isLeft ? selectedLeft : selectedRight)?.id == item.id
        let isWrong = wrongPair.map { isLeft ? $0.0 == item.id : $0.1 == item.id } ?? false
        let state: TileState = isMatched ? .correct : isWrong ? .wrong : isSelected ? .selected : .idle

        return Button {
            select(item, isLeft: isLeft)
        } label: {
            Text(item.text)
                .font(.callout.weight(.bold))
                .multilineTextAlignment(.center)
                .padding(.vertical, 13)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(OptionTileStyle(state: state))
        .opacity(isMatched ? 0.5 : 1)
        .animation(.easeOut(duration: 0.3).delay(0.25), value: isMatched)
        .pop(trigger: isMatched, scale: 1.1)
        .shake(trigger: shakes[item.id, default: 0])
        .disabled(isMatched || finished)
    }

    private func select(_ item: Item, isLeft: Bool) {
        guard wrongPair == nil else { return }
        if isLeft {
            selectedLeft = selectedLeft?.id == item.id ? nil : item
        } else {
            selectedRight = selectedRight?.id == item.id ? nil : item
        }
        checkPair()
    }

    private func checkPair() {
        guard let left = selectedLeft, let right = selectedRight else { return }
        if left.pairID == right.pairID {
            matched.insert(left.pairID)
            selectedLeft = nil
            selectedRight = nil
            Haptics.thump()
            // Gefundenes Paar vorlesen — passives Hörtraining beim Zuordnen.
            if let pair = exercise.pairs.first(where: { $0.id == left.pairID }),
               let speech = exercise.speech(for: pair) {
                SpeechService.shared.speak(speech)
            } else {
                SoundFX.play(.pop)
            }
            if matched.count == exercise.pairs.count {
                finished = true
                onAnswered(AnswerOutcome(correct: !hadMistake))
            }
        } else {
            hadMistake = true
            wrongPair = (left.id, right.id)
            shakes[left.id, default: 0] += 1
            shakes[right.id, default: 0] += 1
            Haptics.wrong()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                wrongPair = nil
                selectedLeft = nil
                selectedRight = nil
            }
        }
    }
}

// MARK: - Freitext (Cloze & Konjugation)

struct TextInputExerciseView: View {
    let exercise: TextInputExercise
    /// Bei Lesetexten aus: die Tastatur würde sonst sofort den Text verdecken.
    var autoFocus = true
    /// Ohne Figur und Sprechblase — im Gespräch steht die Frage darüber.
    var showsHeader = true
    let onAnswered: (AnswerOutcome) -> Void

    @State private var text = ""
    @State private var answered = false
    @State private var wasCorrect: Bool?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if showsHeader {
                ExerciseHeader(
                    instruction: exercise.instruction,
                    prompt: promptLine,
                    detail: exercise.translation,
                    mood: wasCorrect.map { $0 ? .happy : .oops } ?? (focused ? .thinking : .idle),
                    character: .plume
                )
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.instruction)
                        .font(.headline.weight(.heavy))
                    if let prompt = exercise.promptText {
                        Text(prompt)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            if let hint = exercise.hint {
                Label(hint, systemImage: "lightbulb.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.warning.edge)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Theme.sun.opacity(0.22), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .bounceIn(delay: 0.05)
            }

            TextField("Antwort", text: $text)
                .textFieldStyle(ChunkyFieldStyle(isFocused: focused))
                .font(.title3.weight(.semibold))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .keyboardType(.default)
                .submitLabel(.done)
                .focused($focused)
                .onSubmit(submit)
                .disabled(answered)
                .accentBar(text: $text, isActive: focused && !answered)
                .bounceIn(delay: 0.1)

            Button(action: submit) {
                Text("Prüfen")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.chunky())
            .disabled(answered || text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .onAppear { if autoFocus { focused = true } }
    }

    private var promptLine: String {
        exercise.promptText ?? (exercise.prefix + "___" + exercise.suffix)
    }

    private func submit() {
        guard !answered, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        answered = true
        focused = false
        let result = exercise.check(text)
        wasCorrect = result != .wrong
        switch result {
        case .correct:
            onAnswered(AnswerOutcome(correct: true, userAnswer: text))
        case .correctWithAccentHint:
            onAnswered(AnswerOutcome(correct: true, accentHint: true, userAnswer: text))
        case .wrong:
            onAnswered(AnswerOutcome(correct: false, userAnswer: text))
        }
    }
}

// MARK: - Satzbau (Wörter ordnen)

struct WordOrderExerciseView: View {
    struct Token: Identifiable, Equatable {
        let id: Int
        let text: String
    }

    let exercise: WordOrderExercise
    let onAnswered: (AnswerOutcome) -> Void

    @State private var pool: [Token] = []
    @State private var chosen: [Token] = []
    @State private var answered = false
    @State private var wasCorrect: Bool?
    @Namespace private var chips

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ExerciseHeader(
                instruction: exercise.instruction,
                prompt: "„\(exercise.de)“",
                detail: nil,
                mood: wasCorrect.map { $0 ? .happy : .oops } ?? .idle
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Dein Satz:")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                FlowLayout(spacing: 8) {
                    ForEach(chosen) { token in
                        tokenChip(token, filled: true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
                .padding(10)
                .background {
                    RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                        .fill(Theme.surface.opacity(0.6))
                    RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                        .strokeBorder(Theme.surfaceEdge, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                }
            }

            FlowLayout(spacing: 8) {
                ForEach(pool) { token in
                    tokenChip(token, filled: false)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)

            Button(action: submit) {
                Text("Prüfen")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.chunky())
            .disabled(answered || !pool.isEmpty || chosen.isEmpty)
        }
        .onAppear(perform: setup)
    }

    private func setup() {
        guard pool.isEmpty && chosen.isEmpty else { return }
        let tokens = exercise.tokens.enumerated().map { Token(id: $0.offset, text: $0.element) }
        var shuffled = tokens.shuffled()
        var attempts = 0
        while shuffled.map(\.text) == exercise.tokens && attempts < 5 && tokens.count > 2 {
            shuffled = tokens.shuffled()
            attempts += 1
        }
        pool = shuffled
    }

    private func tokenChip(_ token: Token, filled: Bool) -> some View {
        Button {
            move(token, toChosen: !filled)
        } label: {
            Text(token.text)
                .font(.body.weight(.bold))
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
        }
        .buttonStyle(OptionTileStyle(state: filled ? .selected : .idle, radius: 12))
        // Derselbe Chip in Vorrat und Satz: er fliegt beim Antippen hinüber.
        .matchedGeometryEffect(id: token.id, in: chips)
        .disabled(answered)
    }

    private func move(_ token: Token, toChosen: Bool) {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.74)) {
            if toChosen {
                pool.removeAll { $0.id == token.id }
                chosen.append(token)
            } else {
                chosen.removeAll { $0.id == token.id }
                pool.append(token)
            }
        }
    }

    private func submit() {
        guard !answered else { return }
        answered = true
        let built = chosen.map(\.text).joined(separator: " ")
        let target = exercise.tokens.joined(separator: " ")
        let result = AnswerChecker.check(input: built, answer: target)
        wasCorrect = result != .wrong
        onAnswered(AnswerOutcome(
            correct: result != .wrong,
            accentHint: result == .correctWithAccentHint,
            userAnswer: built
        ))
    }
}

// MARK: - Gemeinsame Bausteine

struct ExerciseHeader: View {
    let instruction: String
    let prompt: String
    let detail: String?
    /// Lautsprecher neben dem Prompt, wenn er in der Lernsprache steht.
    var audio: SpeechText?
    /// Reaktion der Figur auf die Antwort.
    var mood: FoxMood = .idle
    /// Feste Figur; ohne Angabe wechseln sie sich je nach Aufgabe ab.
    var character: CastMember?

    @Environment(\.exerciseReactions) private var reactions
    @State private var speaking = false

    /// Die Figur „sagt" Aufgaben in der Lernsprache kurz an und reagiert dann
    /// auf die Antwort — in Prüfungen bleibt sie neutral.
    private var shownMood: FoxMood {
        if reactions, mood != .idle { return mood }
        return speaking ? .talking : .idle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(instruction)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(.secondary)

            HStack(alignment: .bottom, spacing: 0) {
                CharacterView(member: character ?? CastMember.pick(for: prompt), mood: shownMood, size: 84)
                    .bounceIn()

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(prompt)
                            .font(.title3.weight(.black))
                            .fixedSize(horizontal: false, vertical: true)
                        if let audio {
                            SpeakerButton(speech: audio)
                        }
                    }
                    if let detail, !detail.isEmpty {
                        Text(detail)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 13)
                .padding(.trailing, 14)
                .padding(.leading, 14 + SpeechBubbleShape.tailWidth)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    ZStack {
                        SpeechBubbleShape().fill(Theme.surfaceEdge).offset(y: 3)
                        SpeechBubbleShape().fill(Theme.surface)
                        SpeechBubbleShape().stroke(Theme.surfaceEdge, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                    }
                }
                .padding(.bottom, 16)
                .bounceIn(delay: 0.08)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            guard audio != nil else { return }
            speaking = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { speaking = false }
        }
    }
}

/// Sprechblase mit Zipfel nach links unten — zeigt auf die Figur daneben.
struct SpeechBubbleShape: Shape {
    static let tailWidth: CGFloat = 12
    var radius: CGFloat = 18

    func path(in rect: CGRect) -> Path {
        let body = CGRect(
            x: rect.minX + Self.tailWidth, y: rect.minY,
            width: rect.width - Self.tailWidth, height: rect.height
        )
        var path = Path(roundedRect: body, cornerRadius: min(radius, body.height / 2), style: .continuous)
        // Zipfel auf Mundhöhe der Figur
        let y = max(body.minY + 14, body.maxY - 26)
        var tail = Path()
        tail.move(to: CGPoint(x: body.minX + 1, y: y - 9))
        tail.addLine(to: CGPoint(x: rect.minX, y: y + 3))
        tail.addLine(to: CGPoint(x: body.minX + 1, y: y + 7))
        tail.closeSubpath()
        path = path.union(tail)
        return path
    }
}

private struct ExerciseReactionsKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// Ob die Figuren in den Übungen zeigen, ob eine Antwort stimmt.
    /// In Prüfungen aus — dort gibt es bis zum Ende kein Feedback.
    var exerciseReactions: Bool {
        get { self[ExerciseReactionsKey.self] }
        set { self[ExerciseReactionsKey.self] = newValue }
    }
}

/// Eingabehilfe für französische Sonderzeichen, direkt über der Tastatur.
///
/// Nicht unter dem Feld: Dort sah die Leiste aus wie die Wortkacheln der
/// Satzbau-Aufgaben, also wie eine Auswahl, aus der die Antwort zu bauen sei —
/// und weil dieselben Zeichen immer dastehen, wirkte die Aufgabe kaputt.
/// Über der Tastatur ist sie unmissverständlich Eingabehilfe.
struct AccentBar: ViewModifier {
    @Binding var text: String
    /// Nur einblenden, solange die Eingabe offen ist.
    let isActive: Bool

    private static let accents = ["é", "è", "ê", "à", "ç", "ù", "â", "î", "ô", "û", "ë", "ï", "œ", "'"]

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if isActive {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Self.accents, id: \.self) { accent in
                                Button(accent) { text.append(accent) }
                                    .font(.title3)
                                    .frame(minWidth: 34, minHeight: 34)
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                }
            }
        }
    }
}

extension View {
    /// Hängt die Sonderzeichen-Leiste an die Tastatur des Feldes.
    func accentBar(text: Binding<String>, isActive: Bool) -> some View {
        modifier(AccentBar(text: text, isActive: isActive))
    }
}

/// Einfaches Fluss-Layout für Wort-Chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            totalWidth = max(totalWidth, x - spacing)
        }
        return CGSize(width: proposal.width ?? totalWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
