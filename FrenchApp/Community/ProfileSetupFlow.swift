import SwiftUI

/// Profil anlegen in fünf kurzen Schritten — wie das Onboarding bei Bumble:
/// Basics, Fotos, Tandem, Interessen, Über mich. Ab Schritt 2 lässt sich
/// alles überspringen und später im Editor ergänzen.
struct ProfileSetupFlow: View {
    let service: CommunityService
    let onCreated: (CommunityProfile) -> Void

    enum Step: Int, CaseIterable {
        case basics, photos, tandem, interests, about

        var title: String {
            switch self {
            case .basics: return "Willkommen im Tandem!"
            case .photos: return "Zeig dich"
            case .tandem: return "Dein Tandem"
            case .interests: return "Was magst du?"
            case .about: return "Über dich"
            }
        }

        var subtitle: String {
            switch self {
            case .basics: return "Ein paar Basics, dann findest du Menschen, die deine Lernsprache sprechen."
            case .photos: return "Profile mit Fotos bekommen viel mehr Anfragen. Bis zu sechs, das erste ist dein Hauptfoto."
            case .tandem: return "Damit Partner wissen, wie ihr am besten zusammen übt."
            case .interests: return "Bis zu fünf — Gemeinsamkeiten werden anderen hervorgehoben."
            case .about: return "Ein paar Sätze und ein Prompt — die besten Gesprächsstarter."
            }
        }
    }

    @State private var step: Step
    @State private var draft = ProfileDraft()
    @State private var saving = false
    @State private var errorMessage: String?

    init(service: CommunityService, initialStep: Step = .basics, onCreated: @escaping (CommunityProfile) -> Void) {
        self.service = service
        self.onCreated = onCreated
        _step = State(initialValue: initialStep)
    }

    private var isLast: Bool { step == Step.allCases.last }

    private var canContinue: Bool {
        switch step {
        case .basics: return draft.isValid
        default: return true
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(step.title)
                            .font(.system(.title, design: .rounded).weight(.heavy))
                        Text(step.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    page
                }
                .padding(20)
                .id(step)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            }
            footer
        }
        .background(Theme.background)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: step)
    }

    private var header: some View {
        HStack(spacing: 12) {
            if step != .basics {
                Button {
                    step = Step(rawValue: step.rawValue - 1) ?? .basics
                } label: {
                    Image(systemName: "chevron.left").font(.headline.weight(.heavy))
                }
                .accessibilityLabel("Zurück")
            }
            ChunkyProgressBar(value: Double(step.rawValue + 1) / Double(Step.allCases.count), height: 12)
                .frame(height: 12)
            Text("\(step.rawValue + 1)/\(Step.allCases.count)")
                .font(.caption.weight(.heavy).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case .basics: basicsPage
        case .photos:
            PhotoGridEditor(photos: $draft.photos)
        case .tandem: tandemPage
        case .interests:
            VStack(alignment: .leading, spacing: 8) {
                Text("\(draft.interests.count)/\(ProfileLimits.maxInterests) gewählt")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.accent)
                InterestPickerContent(selection: $draft.interests)
            }
        case .about: aboutPage
        }
    }

    private var basicsPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            field("Dein Vorname") {
                TextField("z. B. Anna", text: $draft.displayName)
                    .textInputAutocapitalization(.words)
                    .font(.title3.weight(.semibold))
                    .padding(14)
                    .background(ComicPanel(radius: 14))
            }
            field("Deine Muttersprache") {
                HStack(spacing: 12) {
                    ForEach(TandemLanguage.allCases) { language in
                        Button {
                            draft.nativeLanguage = language
                        } label: {
                            VStack(spacing: 6) {
                                FlagBadge(direction: language.courseFlag, height: 30)
                                Text(language.label).font(.subheadline.weight(.heavy))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(OptionTileStyle(state: draft.nativeLanguage == language ? .selected : .idle))
                    }
                }
                Text("Du lernst \(draft.nativeLanguage.other.label) und triffst \(draft.nativeLanguage.other.label)-Muttersprachler.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            field("Geburtstag (optional)") {
                VStack(alignment: .leading, spacing: 6) {
                    BirthdayField(birthDate: $draft.details.birthDate)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ComicPanel(radius: 14))
            }
            field("Ich bin (optional)") {
                SingleOptionPicker(selection: $draft.details.gender)
            }
            if let issue = draft.validationIssue, !draft.displayName.isEmpty {
                Text(issue).font(.footnote.weight(.semibold)).foregroundStyle(Theme.danger)
            }
        }
    }

    private var tandemPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            field("Mein \(draft.nativeLanguage.other.label)-Niveau") {
                SingleOptionPicker(selection: $draft.details.learningLevel)
            }
            field("Ich suche") {
                MultiOptionPicker(selection: $draft.details.lookingFor)
            }
            field("Ich lerne für") {
                MultiOptionPicker(selection: $draft.details.goals)
            }
            field("Korrekturen") {
                SingleOptionPicker(selection: $draft.details.correction)
            }
        }
    }

    private var aboutPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            field("Über mich") {
                TextField("Wer bist du, warum lernst du, worüber redest du gern?", text: $draft.bio, axis: .vertical)
                    .lineLimit(4...8)
                    .padding(14)
                    .background(ComicPanel(radius: 14))
                HStack {
                    Spacer()
                    Text("\(draft.bio.count)/\(ProfileLimits.bioLength)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(draft.bio.count > ProfileLimits.bioLength ? Theme.danger : .secondary)
                }
            }
            field("Prompts") {
                PromptsEditor(prompts: $draft.details.prompts)
            }
            HStack(spacing: 12) {
                StrengthRing(score: ProfileStrength.score(draft), size: 52)
                Text("So vollständig ist dein Profil. Den Rest kannst du jederzeit im Editor ergänzen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content()
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if let errorMessage {
                Text(errorMessage).font(.footnote).foregroundStyle(Theme.danger)
            }
            HStack(spacing: 12) {
                if step != .basics && !isLast {
                    Button("Überspringen") { advance() }
                        .buttonStyle(.chunkyGhost())
                }
                Button {
                    advance()
                } label: {
                    if saving {
                        ProgressView().tint(.white).frame(maxWidth: .infinity)
                    } else {
                        Text(isLast ? "Profil erstellen" : "Weiter").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.chunky(isLast ? Theme.success : Theme.accent))
                .disabled(!canContinue || saving)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.regularMaterial)
    }

    private func advance() {
        if let next = Step(rawValue: step.rawValue + 1) {
            step = next
            return
        }
        guard draft.isValid else {
            errorMessage = draft.validationIssue
            return
        }
        saving = true
        errorMessage = nil
        Task {
            do {
                let profile = try await service.saveProfile(draft)
                Haptics.celebrate()
                SoundFX.play(.complete)
                onCreated(profile)
            } catch {
                errorMessage = error.localizedDescription
            }
            saving = false
        }
    }
}
