import SwiftUI

/// Profil bearbeiten — aufgebaut wie der Bumble-Editor: Fotos, Profilstärke,
/// Über mich, Prompts, Interessen, Steckbrief, Tandem-Angaben, „Mehr über mich".
struct ProfileEditorView: View {
    let store: CommunityStore
    let onDeleted: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: ProfileDraft
    @State private var showInterests = false
    @State private var showPreview = false
    @State private var saving = false
    @State private var errorMessage: String?
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    @State private var deleting = false

    init(store: CommunityStore, onDeleted: @escaping () -> Void) {
        self.store = store
        self.onDeleted = onDeleted
        _draft = State(initialValue: ProfileDraft(profile: store.me))
    }

    private var hasChanges: Bool { draft != ProfileDraft(profile: store.me) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PhotoGridEditor(photos: $draft.photos)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                } header: {
                    Text("Fotos")
                } footer: {
                    Text("Bis zu \(ProfileLimits.maxPhotos) Fotos. Profile mit mehreren Fotos bekommen deutlich mehr Tandem-Anfragen.")
                }

                strengthSection

                Section {
                    TextField("Erzähl, wer du bist und warum du lernst …", text: $draft.bio, axis: .vertical)
                        .lineLimit(4...8)
                    HStack {
                        Spacer()
                        Text("\(draft.bio.count)/\(ProfileLimits.bioLength)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(draft.bio.count > ProfileLimits.bioLength ? Theme.danger : .secondary)
                    }
                } header: {
                    Text("Über mich")
                }

                Section {
                    PromptsEditor(prompts: $draft.details.prompts)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                } header: {
                    Text("Prompts (\(draft.details.prompts.count)/\(ProfileLimits.maxPrompts))")
                } footer: {
                    Text("Prompts sind die besten Gesprächsstarter — viele Tandems beginnen mit einer Antwort darauf.")
                }

                Section {
                    if draft.interests.isEmpty {
                        Text("Noch keine Interessen gewählt").foregroundStyle(.secondary)
                    } else {
                        FlowLayout(spacing: 8) {
                            ForEach(draft.interests, id: \.self) { InfoChip(text: InterestCatalog.chipText(for: $0)) }
                        }
                        .padding(.vertical, 4)
                    }
                    Button(draft.interests.isEmpty ? "Interessen wählen" : "Interessen bearbeiten") {
                        showInterests = true
                    }
                } header: {
                    Text("Interessen (\(draft.interests.count)/\(ProfileLimits.maxInterests))")
                }

                basicsSection
                tandemSection
                moreSection

                Section {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        if deleting {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Text("Profil endgültig löschen").frame(maxWidth: .infinity)
                        }
                    }
                    .disabled(deleting)
                } footer: {
                    Text("Löscht dein Tandem-Profil, alle Tandems, Freundschaften und sämtliche Nachrichtenverläufe. Dein Lernfortschritt in der App bleibt erhalten.")
                }
            }
            .themedList()
            .navigationTitle("Profil bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .safeAreaInset(edge: .bottom) {
                if let message = errorMessage ?? draft.validationIssue {
                    Text(message)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(10)
                        .frame(maxWidth: .infinity)
                        .background(Theme.danger)
                }
            }
            .sheet(isPresented: $showInterests) {
                InterestPickerSheet(selection: $draft.interests)
            }
            .sheet(isPresented: $showPreview) {
                ProfileDetailView(
                    store: store,
                    profile: draft.previewProfile(id: store.me.id, createdAt: store.me.createdAt),
                    isPreview: true
                )
            }
            .confirmationDialog("Profil wirklich löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Endgültig löschen", role: .destructive) { deleteProfile() }
            } message: {
                Text("Das kann nicht rückgängig gemacht werden.")
            }
            .confirmationDialog("Änderungen verwerfen?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Verwerfen", role: .destructive) { dismiss() }
            }
        }
        .interactiveDismissDisabled(hasChanges)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Abbrechen") {
                if hasChanges { confirmDiscard = true } else { dismiss() }
            }
        }
        ToolbarItem(placement: .principal) {
            Button {
                showPreview = true
            } label: {
                Label("Vorschau", systemImage: "eye")
                    .font(.subheadline.weight(.bold))
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            if saving {
                ProgressView()
            } else {
                Button("Sichern") { save() }
                    .fontWeight(.heavy)
                    .disabled(!draft.isValid || !hasChanges)
            }
        }
    }

    private var strengthSection: some View {
        let score = ProfileStrength.score(draft)
        let tips = ProfileStrength.tips(draft).prefix(3)
        return Section {
            HStack(spacing: 14) {
                StrengthRing(score: score, size: 58)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Profilstärke: \(ProfileStrength.label(for: score))")
                        .font(.headline)
                    if tips.isEmpty {
                        Text("Alles drin — dein Profil ist komplett!")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(tips), id: \.text) { tip in
                            Text("• \(tip.text) (+\(tip.points) %)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var basicsSection: some View {
        Section {
            TextField("Vorname", text: $draft.displayName)
                .textInputAutocapitalization(.words)
            BirthdayField(birthDate: $draft.details.birthDate)
            Picker("Geschlecht", selection: $draft.details.gender) {
                Text("Keine Angabe").tag(Gender?.none)
                ForEach(Gender.allCases) { Text($0.label).tag(Optional($0)) }
            }
            Picker("Pronomen", selection: $draft.details.pronouns) {
                Text("Keine Angabe").tag(Pronouns?.none)
                ForEach(Pronouns.allCases) { Text($0.label).tag(Optional($0)) }
            }
            Picker("Muttersprache", selection: $draft.nativeLanguage) {
                ForEach(TandemLanguage.allCases) { Text("\($0.flag) \($0.label)").tag($0) }
            }
            TextField("Wohnort (Stadt)", text: $draft.details.city)
            TextField("Herkunft", text: $draft.details.hometown)
            TextField("Beruf", text: $draft.details.jobTitle)
            TextField("Arbeitgeber", text: $draft.details.workplace)
            TextField("Schule / Uni", text: $draft.details.school)
            Picker("Abschluss", selection: $draft.details.educationLevel) {
                Text("Keine Angabe").tag(EducationLevel?.none)
                ForEach(EducationLevel.allCases) { Text($0.label).tag(Optional($0)) }
            }
        } header: {
            Text("Steckbrief")
        } footer: {
            if draft.nativeLanguage != store.me.nativeLanguage {
                Text("Achtung: Mit der Muttersprache wechselt auch, wen du beim Entdecken siehst.")
            }
        }
    }

    private var tandemSection: some View {
        Section {
            Picker("Mein \(draft.nativeLanguage.other.label)-Niveau", selection: $draft.details.learningLevel) {
                Text("Keine Angabe").tag(LanguageLevel?.none)
                ForEach(LanguageLevel.allCases) { Text($0.label).tag(Optional($0)) }
            }
            labeled("Ich suche") { MultiOptionPicker(selection: $draft.details.lookingFor) }
            labeled("Meine Lernziele") { MultiOptionPicker(selection: $draft.details.goals) }
            labeled("Korrekturen") { SingleOptionPicker(selection: $draft.details.correction) }
            labeled("Ich schreibe meist") { MultiOptionPicker(selection: $draft.details.availability) }
            labeled("Am liebsten übe ich per") { MultiOptionPicker(selection: $draft.details.chatStyles) }
            labeled("Weitere Sprachen") { OtherLanguagesPicker(selection: $draft.details.otherLanguages) }
        } header: {
            Text("Im Tandem")
        }
    }

    private var moreSection: some View {
        Section {
            Picker("Sternzeichen", selection: $draft.details.starSign) {
                Text("Keine Angabe").tag(StarSign?.none)
                ForEach(StarSign.allCases) { Text($0.chipText).tag(Optional($0)) }
            }
            labeled("Haustiere") { SingleOptionPicker(selection: $draft.details.pets) }
            labeled("Persönlichkeit") { SingleOptionPicker(selection: $draft.details.personality) }
            labeled("Sport") { SingleOptionPicker(selection: $draft.details.exercise) }
        } header: {
            Text("Mehr über mich")
        }
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            content()
        }
        .padding(.vertical, 4)
    }

    private func save() {
        saving = true
        errorMessage = nil
        Task {
            do {
                let profile = try await store.service.saveProfile(draft)
                store.updateMe(profile)
                Haptics.correct()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            saving = false
        }
    }

    private func deleteProfile() {
        deleting = true
        errorMessage = nil
        Task {
            do {
                try await store.service.deleteMyProfile(store.me)
                await store.archive.wipe()
                dismiss()
                onDeleted()
            } catch {
                errorMessage = error.localizedDescription
            }
            deleting = false
        }
    }
}
