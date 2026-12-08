import SwiftUI
import PhotosUI

// MARK: - Fotos

/// Sechs Foto-Plätze wie bei Bumble; das erste ist das Hauptfoto.
struct PhotoGridEditor: View {
    @Binding var photos: [Data]

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var processing = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
    private var remaining: Int { max(0, ProfileLimits.maxPhotos - photos.count) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(0..<ProfileLimits.maxPhotos, id: \.self) { index in
                    if index < photos.count {
                        filledSlot(index)
                    } else {
                        emptySlot(isNext: index == photos.count)
                    }
                }
            }
            HStack {
                if processing {
                    ProgressView().controlSize(.small)
                    Text("Fotos werden vorbereitet …")
                } else {
                    Text("Tippe auf ein Foto zum Sortieren oder Entfernen.")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            processing = true
            Task {
                for item in items.prefix(remaining) {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        let prepared = await Task.detached { PhotoProcessing.prepareForUpload(data) }.value
                        photos.append(prepared ?? data)
                    }
                }
                pickerItems = []
                processing = false
            }
        }
    }

    private func filledSlot(_ index: Int) -> some View {
        Menu {
            if index > 0 {
                Button {
                    withAnimation { photos.insert(photos.remove(at: index), at: 0) }
                } label: {
                    Label("Als Hauptfoto", systemImage: "star")
                }
                Button {
                    withAnimation { photos.swapAt(index, index - 1) }
                } label: {
                    Label("Nach vorne", systemImage: "arrow.left")
                }
            }
            if index < photos.count - 1 {
                Button {
                    withAnimation { photos.swapAt(index, index + 1) }
                } label: {
                    Label("Nach hinten", systemImage: "arrow.right")
                }
            }
            Button(role: .destructive) {
                withAnimation { _ = photos.remove(at: index) }
            } label: {
                Label("Entfernen", systemImage: "trash")
            }
        } label: {
            Color.clear
                .aspectRatio(4 / 5, contentMode: .fit)
                .overlay {
                    if let image = UIImage(data: photos[index]) {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if index == 0 {
                        Text("Hauptfoto")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Theme.accent))
                            .padding(6)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(index == 0 ? Theme.accent : Theme.surfaceEdge, lineWidth: 2)
                )
        }
    }

    private func emptySlot(isNext: Bool) -> some View {
        PhotosPicker(
            selection: $pickerItems,
            maxSelectionCount: max(1, remaining),
            matching: .images
        ) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                .foregroundStyle(isNext ? Theme.accent : Theme.surfaceEdge)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(isNext ? Theme.accent.opacity(0.08) : Theme.surface.opacity(0.6))
                )
                .aspectRatio(4 / 5, contentMode: .fit)
                .overlay {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(isNext ? Theme.accent : Theme.surfaceEdge)
                }
        }
        .disabled(processing)
    }
}

// MARK: - Interessen

/// Interessen nach Kategorien, mit Suche, max. fünf — wie bei Bumble.
struct InterestPickerContent: View {
    @Binding var selection: [String]
    @State private var search = ""

    private var categories: [InterestCategory] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return InterestCatalog.categories }
        return InterestCatalog.categories.compactMap { category in
            let hits = category.interests.filter {
                $0.label.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
            return hits.isEmpty ? nil : InterestCategory(name: category.name, interests: hits)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Interessen suchen", text: $search)
            }
            .padding(12)
            .background(ComicPanel(radius: 14))

            // Freie Hobbys aus älteren Profilen bleiben sichtbar und abwählbar.
            let legacy = selection.filter { InterestCatalog.interest(for: $0) == nil }
            if !legacy.isEmpty {
                section("Eigene") {
                    ForEach(legacy, id: \.self) { key in
                        SelectableChip(text: InterestCatalog.chipText(for: key), isSelected: true) {
                            selection.removeAll { $0 == key }
                        }
                    }
                }
            }

            ForEach(categories) { category in
                section(category.name) {
                    ForEach(category.interests) { interest in
                        let isSelected = selection.contains(interest.id)
                        SelectableChip(
                            text: interest.chipText,
                            isSelected: isSelected,
                            isDisabled: selection.count >= ProfileLimits.maxInterests
                        ) {
                            if isSelected {
                                selection.removeAll { $0 == interest.id }
                            } else {
                                selection.append(interest.id)
                            }
                        }
                    }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(.secondary)
            FlowLayout(spacing: 8) { content() }
        }
    }
}

struct InterestPickerSheet: View {
    @Binding var selection: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                InterestPickerContent(selection: $selection)
                    .padding()
            }
            .background(Theme.background)
            .navigationTitle("Interessen \(selection.count)/\(ProfileLimits.maxInterests)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }.fontWeight(.heavy)
                }
            }
        }
    }
}

// MARK: - Prompts

/// Bis zu drei beantwortete Profilfragen.
struct PromptsEditor: View {
    @Binding var prompts: [ProfilePrompt]
    @State private var composer: PromptComposerTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(prompts) { prompt in
                Button {
                    composer = PromptComposerTarget(questionID: prompt.id, answer: prompt.answer, isEditing: true)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(prompt.question)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Image(systemName: "pencil")
                                .font(.caption)
                                .foregroundStyle(Theme.accent)
                        }
                        Text(prompt.answer)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ComicPanel(fill: Theme.accent.opacity(0.08), edge: Theme.accent.opacity(0.3), radius: 14))
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(role: .destructive) {
                        prompts.removeAll { $0.id == prompt.id }
                    } label: {
                        Label("Entfernen", systemImage: "trash")
                    }
                }
            }
            if prompts.count < ProfileLimits.maxPrompts {
                Button {
                    composer = PromptComposerTarget(questionID: nil, answer: "", isEditing: false)
                } label: {
                    Label(prompts.isEmpty ? "Prompt auswählen" : "Weiteren Prompt hinzufügen", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.chunkyOutlined())
            }
        }
        .sheet(item: $composer) { target in
            PromptComposerSheet(
                target: target,
                usedIDs: Set(prompts.map(\.id)),
                onSave: { prompt in save(prompt, replacing: target.isEditing ? target.questionID : nil) },
                onDelete: target.isEditing ? { prompts.removeAll { $0.id == target.questionID } } : nil
            )
        }
    }

    private func save(_ prompt: ProfilePrompt, replacing oldID: String?) {
        if let oldID, let index = prompts.firstIndex(where: { $0.id == oldID }) {
            prompts[index] = prompt
        } else if let index = prompts.firstIndex(where: { $0.id == prompt.id }) {
            prompts[index] = prompt
        } else if prompts.count < ProfileLimits.maxPrompts {
            prompts.append(prompt)
        }
    }
}

struct PromptComposerTarget: Identifiable {
    var questionID: String?
    var answer: String
    var isEditing: Bool
    var id: String { (questionID ?? "new") + (isEditing ? "-edit" : "") }
}

/// Frage wählen, dann beantworten.
struct PromptComposerSheet: View {
    let target: PromptComposerTarget
    let usedIDs: Set<String>
    let onSave: (ProfilePrompt) -> Void
    var onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var questionID: String?
    @State private var answer = ""

    var body: some View {
        NavigationStack {
            Group {
                if let questionID {
                    answerStep(questionID)
                } else {
                    questionList
                }
            }
            .background(Theme.background)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
            }
        }
        .onAppear {
            questionID = target.questionID
            answer = target.answer
        }
    }

    private var questionList: some View {
        List {
            ForEach(PromptCatalog.categories, id: \.self) { category in
                Section(category) {
                    ForEach(PromptCatalog.questions.filter { $0.category == category }) { question in
                        let used = usedIDs.contains(question.id)
                        Button {
                            questionID = question.id
                        } label: {
                            HStack {
                                Text(question.text)
                                    .foregroundStyle(used ? .secondary : .primary)
                                Spacer()
                                if used { Image(systemName: "checkmark").foregroundStyle(.secondary) }
                            }
                        }
                        .disabled(used)
                    }
                }
            }
        }
        .themedList()
        .navigationTitle("Prompt auswählen")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func answerStep(_ id: String) -> some View {
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let acceptable = ContentFilter.isAcceptable(trimmed)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    if !target.isEditing { questionID = nil }
                } label: {
                    HStack {
                        Text(PromptCatalog.question(for: id))
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        if !target.isEditing {
                            Text("Ändern").font(.caption.weight(.bold))
                        }
                    }
                }
                .buttonStyle(.plain)

                TextField("Deine Antwort …", text: $answer, axis: .vertical)
                    .lineLimit(3...6)
                    .padding(12)
                    .background(ComicPanel(radius: 14))
                    .onChange(of: answer) { _, value in
                        if value.count > ProfileLimits.promptAnswerLength {
                            answer = String(value.prefix(ProfileLimits.promptAnswerLength))
                        }
                    }
                HStack {
                    if !acceptable {
                        Text("Bitte ohne beleidigende Wörter.")
                            .foregroundStyle(Theme.danger)
                    }
                    Spacer()
                    Text("\(answer.count)/\(ProfileLimits.promptAnswerLength)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.caption)

                Button {
                    onSave(ProfilePrompt(id: id, answer: trimmed))
                    dismiss()
                } label: {
                    Text("Speichern").frame(maxWidth: .infinity)
                }
                .buttonStyle(.chunky())
                .disabled(trimmed.isEmpty || !acceptable)

                if let onDelete {
                    Button(role: .destructive) {
                        onDelete()
                        dismiss()
                    } label: {
                        Text("Prompt entfernen").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.chunkyGhost(Theme.danger))
                }
            }
            .padding(20)
        }
        .navigationTitle("Antworten")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Weitere Sprachen

struct OtherLanguagesPicker: View {
    @Binding var selection: [String]

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(OtherLanguageCatalog.all) { language in
                let isSelected = selection.contains(language.id)
                SelectableChip(text: language.chipText, isSelected: isSelected) {
                    if isSelected {
                        selection.removeAll { $0 == language.id }
                    } else {
                        selection.append(language.id)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Geburtstag

/// Optionaler Geburtstag mit Mindestalter.
struct BirthdayField: View {
    @Binding var birthDate: Date?

    private var latestAllowed: Date {
        Calendar.current.date(byAdding: .year, value: -ProfileLimits.minimumAge, to: .now) ?? .now
    }

    private var earliestAllowed: Date {
        Calendar.current.date(byAdding: .year, value: -100, to: .now) ?? .distantPast
    }

    var body: some View {
        if let birthDate {
            HStack {
                DatePicker(
                    "Geburtstag",
                    selection: Binding(get: { birthDate }, set: { self.birthDate = $0 }),
                    in: earliestAllowed...latestAllowed,
                    displayedComponents: .date
                )
                .environment(\.locale, Locale(identifier: "de_DE"))
                Button {
                    self.birthDate = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Geburtstag entfernen")
            }
            Text("Angezeigt wird nur dein Alter: \(ProfileAge.years(from: birthDate)).")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Button {
                birthDate = Calendar.current.date(byAdding: .year, value: -25, to: .now)
            } label: {
                Label("Geburtstag angeben", systemImage: "birthday.cake")
            }
        }
    }
}
