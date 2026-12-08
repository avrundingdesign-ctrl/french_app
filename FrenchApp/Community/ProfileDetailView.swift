import SwiftUI

/// Vollständiges Profil im Bumble-Stil: Fotos im Wechsel mit Steckbrief,
/// Prompts, Tandem-Details und Interessen — Gemeinsamkeiten hervorgehoben.
/// Die Aktionsleiste unten richtet sich nach der Beziehung zum Profil.
struct ProfileDetailView: View {
    let store: CommunityStore
    let profile: CommunityProfile
    /// Vorschau des eigenen Profils: keine Aktionen, keine Moderation.
    var isPreview = false
    /// Gesetzt, wenn ein Chat geöffnet werden kann (sonst kein Knopf).
    var onOpenChat: ((TandemMatch) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var full: CommunityProfile?
    @State private var showNoteSheet = false
    @State private var showReport = false
    @State private var confirmBlock = false
    @State private var confirmUnfriend = false
    @State private var stats: ConversationStats?
    @State private var working = false

    private var shown: CommunityProfile { full ?? store.profiles[profile.id] ?? profile }
    private var isOwn: Bool { isPreview || profile.id == store.me.id }
    private var match: TandemMatch? { isOwn ? nil : store.match(with: profile.id) }
    private var compatibility: Compatibility? {
        isOwn ? nil : store.compatibility(with: shown)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    content
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) {
                if !isOwn { actionBar }
            }
            .navigationTitle(isPreview ? "Vorschau" : shown.firstName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .task { await load() }
        .sheet(isPresented: $showNoteSheet) {
            LikeNoteSheet(profile: shown) { note in
                Task {
                    await store.like(shown, note: note)
                    dismiss()
                }
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showReport) {
            ReportSheetView(service: store.service, reporter: store.me, reported: shown, matchID: match?.id)
        }
        .confirmationDialog("\(shown.firstName) blockieren?", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Blockieren", role: .destructive) {
                Task {
                    try? await store.block(shown.id)
                    dismiss()
                }
            }
        } message: {
            Text("Ihr seht euch nicht mehr; ein Tandem wird samt Verlauf beendet.")
        }
        .confirmationDialog("Freundschaft mit \(shown.firstName) beenden?", isPresented: $confirmUnfriend, titleVisibility: .visible) {
            Button("Freundschaft beenden", role: .destructive) {
                if let match { Task { await store.removeFriendship(match) } }
            }
        } message: {
            Text("Ihr bleibt Tandem-Partner, euer Verlauf bleibt erhalten.")
        }
    }

    private func load() async {
        if shown.hasUnloadedPhotos {
            full = await store.loadFullProfile(id: profile.id)
        }
        if let match, match.status == .accepted {
            let messages = await store.archive.messages(matchID: match.id)
            stats = ConversationStats.compute(messages: messages, viewerID: store.me.id)
        }
    }

    // MARK: - Inhalt

    @ViewBuilder
    private var content: some View {
        let photos = shown.photos
        let prompts = shown.details.prompts

        hero(photo: photos.first)

        if let compatibility, !compatibility.isEmpty {
            CommonGroundCard(compatibility: compatibility, name: shown.firstName)
        }
        if let match, let note = match.note, match.requesterID == shown.id {
            noteCard(note)
        }
        if !shown.bio.isEmpty {
            DetailCard(title: "Über mich", systemImage: "quote.opening") {
                Text(shown.bio)
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        BasicsCard(profile: shown)

        if photos.count > 1 { photo(photos[1]) }
        if let first = prompts.first { PromptCard(prompt: first) }

        TandemDetailsCard(profile: shown)

        if !shown.interests.isEmpty {
            DetailCard(title: "Interessen", systemImage: "sparkles") {
                FlowLayout(spacing: 8) {
                    ForEach(shown.interests, id: \.self) { key in
                        InfoChip(
                            text: InterestCatalog.chipText(for: key),
                            highlighted: compatibility?.sharedInterests.contains(key) ?? false
                        )
                    }
                }
            }
        }

        if photos.count > 2 { photo(photos[2]) }
        if prompts.count > 1 { PromptCard(prompt: prompts[1]) }

        MoreAboutCard(profile: shown)

        ForEach(Array(photos.dropFirst(3).enumerated()), id: \.offset) { _, data in
            photo(data)
        }
        if prompts.count > 2 { PromptCard(prompt: prompts[2]) }

        if shown.hasUnloadedPhotos {
            ProgressView("Lade weitere Fotos …")
                .padding()
        }

        if let match, match.status == .accepted {
            RelationshipCard(match: match, me: store.me, partner: shown, stats: stats)
        }

        footer
    }

    private func hero(photo data: Data?) -> some View {
        ProfilePhotoView(data: data, seed: shown.id, initials: shown.initials)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    if let activity = ActivityLabel.text(shown.lastActiveAt) {
                        Label(activity, systemImage: "circle.fill")
                            .font(.caption.weight(.bold))
                            .labelStyle(ActivityLabelStyle(isOnline: ActivityLabel.isOnline(shown.lastActiveAt)))
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(shown.nameAndAge)
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                        if let pronouns = shown.details.pronouns {
                            Text(pronouns.label)
                                .font(.subheadline.weight(.semibold))
                                .opacity(0.85)
                        }
                    }
                    LanguagePairBadge(profile: shown, onDark: true)
                    if !shown.details.jobTitle.isEmpty || !shown.details.city.isEmpty {
                        Text([shown.details.jobTitle, shown.details.city].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline.weight(.semibold))
                            .opacity(0.9)
                    }
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 24, bottomTrailingRadius: 24, style: .continuous))
                )
            }
            .overlay(alignment: .topTrailing) {
                if let match, match.isFriends {
                    FriendBadge().padding(14)
                }
            }
    }

    private func photo(_ data: Data) -> some View {
        ProfilePhotoView(data: data, seed: shown.id, initials: shown.initials)
    }

    private func noteCard(_ note: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "envelope.open.fill")
                .foregroundStyle(Theme.fox)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(shown.firstName) hat dir geschrieben")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Text(note)
                    .font(.body.weight(.medium))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(ComicPanel(fill: Theme.sun.opacity(0.18), edge: Theme.sun.edge.opacity(0.6)))
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Text("Dabei seit \(shown.createdAt.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "de_DE"))))")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !isOwn {
                HStack(spacing: 20) {
                    Button { showReport = true } label: {
                        Label("Melden", systemImage: "flag")
                    }
                    Button(role: .destructive) { confirmBlock = true } label: {
                        Label("Blockieren", systemImage: "hand.raised")
                    }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 8)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.body.weight(.bold))
            }
            .accessibilityLabel("Schließen")
        }
        if !isOwn {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if let match, match.isFriends {
                        Button(role: .destructive) { confirmUnfriend = true } label: {
                            Label("Freundschaft beenden …", systemImage: "person.2.slash")
                        }
                    }
                    Button { showReport = true } label: {
                        Label("Melden …", systemImage: "flag")
                    }
                    Button(role: .destructive) { confirmBlock = true } label: {
                        Label("Blockieren …", systemImage: "hand.raised")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
    }

    // MARK: - Aktionsleiste

    @ViewBuilder
    private var actionBar: some View {
        Group {
            if let match {
                switch match.status {
                case .pending where match.isIncoming(for: store.me.id):
                    incomingBar(match)
                case .pending:
                    outgoingBar(match)
                case .accepted:
                    tandemBar(match)
                }
            } else {
                discoverBar
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(.regularMaterial)
        .disabled(working)
    }

    private var discoverBar: some View {
        HStack(spacing: 18) {
            Spacer()
            RoundActionButton(systemImage: "xmark", color: Theme.danger, size: 60) {
                store.pass(shown)
                dismiss()
            }
            .accessibilityLabel("Weiter")
            RoundActionButton(systemImage: "text.bubble.fill", color: Theme.sun, size: 48) {
                showNoteSheet = true
            }
            .accessibilityLabel("Anfrage mit Nachricht")
            RoundActionButton(systemImage: "checkmark", color: Theme.success, size: 60) {
                perform { await store.like(shown) }
                dismiss()
            }
            .accessibilityLabel("Tandem anfragen")
            Spacer()
        }
    }

    private func incomingBar(_ match: TandemMatch) -> some View {
        HStack(spacing: 12) {
            Button {
                perform { await store.dismiss(match) }
                dismiss()
            } label: {
                Text("Ablehnen").frame(maxWidth: .infinity)
            }
            .buttonStyle(.chunkyOutlined(Theme.danger))
            Button {
                perform { await store.accept(match) }
                dismiss()
            } label: {
                Label("Annehmen", systemImage: "checkmark").frame(maxWidth: .infinity)
            }
            .buttonStyle(.chunky(Theme.success))
        }
    }

    private func outgoingBar(_ match: TandemMatch) -> some View {
        HStack(spacing: 12) {
            Label("Anfrage gesendet", systemImage: "clock.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Button("Zurückziehen") {
                perform { await store.dismiss(match) }
                dismiss()
            }
            .buttonStyle(.chunkyOutlined(Theme.danger))
        }
    }

    private func tandemBar(_ match: TandemMatch) -> some View {
        HStack(spacing: 12) {
            if let onOpenChat {
                Button {
                    onOpenChat(match)
                } label: {
                    Label("Nachricht", systemImage: "bubble.left.fill")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.chunky())
            }
            FriendshipButton(store: store, match: match, partnerName: shown.firstName)
        }
    }

    private func perform(_ action: @escaping () async -> Void) {
        working = true
        Task {
            await action()
            working = false
        }
    }
}

// MARK: - Freundschafts-Knopf

/// Ein Knopf, vier Zustände: anfragen, angefragt, annehmen, befreundet.
struct FriendshipButton: View {
    let store: CommunityStore
    let match: TandemMatch
    let partnerName: String

    var body: some View {
        switch match.friendship(for: store.me.id) {
        case .none:
            Button {
                Task { await store.requestFriendship(match) }
            } label: {
                Label("Freund werden", systemImage: "person.badge.plus")
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.chunky(Theme.fox))
        case .sent:
            Menu {
                Button("Anfrage zurückziehen", role: .destructive) {
                    Task { await store.removeFriendship(match) }
                }
            } label: {
                Label("Angefragt", systemImage: "clock").frame(maxWidth: .infinity)
            }
            .buttonStyle(.chunkyOutlined(Theme.fox))
        case .received:
            Button {
                Task { await store.requestFriendship(match) }
            } label: {
                Label("Annehmen", systemImage: "person.2.fill")
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.chunky(Theme.fox))
        case .friends:
            Label("Ihr seid Freunde", systemImage: "person.2.fill")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(Theme.fox)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
    }
}

// MARK: - Karten

struct DetailCard<Content: View>: View {
    let title: String
    var systemImage: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CommunitySectionTitle(text: title, systemImage: systemImage)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ComicPanel())
        .padding(.bottom, Theme.edgeDepth - 1)
    }
}

struct PromptCard: View {
    let prompt: ProfilePrompt

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(prompt.question)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.secondary)
            Text(prompt.answer)
                .font(.system(.title3, design: .rounded).weight(.heavy))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ComicPanel(fill: Theme.accent.opacity(0.1), edge: Theme.accent.opacity(0.35)))
        .padding(.bottom, Theme.edgeDepth - 1)
    }
}

struct CommonGroundCard: View {
    let compatibility: Compatibility
    let name: String

    private var items: [String] {
        var result: [String] = []
        if compatibility.sameCity { result.append("📍 Gleiche Stadt") }
        result += compatibility.sharedInterests.map(InterestCatalog.chipText(for:))
        result += compatibility.sharedGoals.map(\.chipText)
        result += compatibility.sharedLookingFor.map(\.chipText)
        result += compatibility.sharedLanguages.compactMap { OtherLanguageCatalog.language(for: $0)?.chipText }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Du und \(name) habt gemeinsam", systemImage: "heart.circle.fill")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(Theme.success)
            FlowLayout(spacing: 6) {
                ForEach(items, id: \.self) { item in
                    InfoChip(text: item, highlighted: true, tint: Theme.success)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ComicPanel(fill: Theme.success.opacity(0.1), edge: Theme.success.opacity(0.4)))
        .padding(.bottom, Theme.edgeDepth - 1)
    }
}

struct BasicsCard: View {
    let profile: CommunityProfile

    private var chips: [String] {
        let details = profile.details
        var result: [String] = []
        if !details.jobTitle.isEmpty {
            result.append("💼 " + (details.workplace.isEmpty ? details.jobTitle : "\(details.jobTitle) · \(details.workplace)"))
        }
        if !details.school.isEmpty { result.append("🎓 \(details.school)") }
        if let education = details.educationLevel { result.append("🎓 \(education.label)") }
        if !details.city.isEmpty { result.append("📍 Lebt in \(details.city)") }
        if !details.hometown.isEmpty { result.append("🏠 Aus \(details.hometown)") }
        if let gender = details.gender { result.append(gender.chipText) }
        return result
    }

    var body: some View {
        if !chips.isEmpty {
            DetailCard(title: "Steckbrief", systemImage: "person.text.rectangle") {
                FlowLayout(spacing: 8) {
                    ForEach(chips, id: \.self) { InfoChip(text: $0) }
                }
            }
        }
    }
}

struct TandemDetailsCard: View {
    let profile: CommunityProfile

    var body: some View {
        let details = profile.details
        DetailCard(title: "Im Tandem", systemImage: "bubble.left.and.bubble.right.fill") {
            VStack(alignment: .leading, spacing: 14) {
                row("Sprachen") {
                    InfoChip(text: "\(profile.nativeLanguage.flag) \(profile.nativeLanguage.label) · Muttersprache")
                    InfoChip(text: "\(profile.learningLanguage.flag) \(profile.learningLanguage.label)"
                        + (details.learningLevel.map { " · \($0.short)" } ?? " · lernt"))
                    ForEach(details.otherLanguages, id: \.self) { key in
                        if let language = OtherLanguageCatalog.language(for: key) {
                            InfoChip(text: language.chipText)
                        }
                    }
                }
                if !details.lookingFor.isEmpty {
                    row("Sucht") { ForEach(details.lookingFor) { InfoChip(text: $0.chipText) } }
                }
                if !details.goals.isEmpty {
                    row("Lernziele") { ForEach(details.goals) { InfoChip(text: $0.chipText) } }
                }
                if let correction = details.correction {
                    row("Korrekturen") { InfoChip(text: correction.chipText) }
                }
                if !details.availability.isEmpty {
                    row("Schreibt meist") { ForEach(details.availability) { InfoChip(text: $0.chipText) } }
                }
                if !details.chatStyles.isEmpty {
                    row("Übt am liebsten") { ForEach(details.chatStyles) { InfoChip(text: $0.chipText) } }
                }
            }
        }
    }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            FlowLayout(spacing: 6) { content() }
        }
    }
}

struct MoreAboutCard: View {
    let profile: CommunityProfile

    private var chips: [String] {
        let details = profile.details
        return [
            details.starSign?.chipText,
            details.pets?.chipText,
            details.personality?.chipText,
            details.exercise?.chipText,
        ].compactMap { $0 }
    }

    var body: some View {
        if !chips.isEmpty {
            DetailCard(title: "Mehr über mich", systemImage: "star.fill") {
                FlowLayout(spacing: 8) {
                    ForEach(chips, id: \.self) { InfoChip(text: $0) }
                }
            }
        }
    }
}

struct RelationshipCard: View {
    let match: TandemMatch
    let me: CommunityProfile
    let partner: CommunityProfile
    let stats: ConversationStats?

    private let locale = Locale(identifier: "de_DE")

    var body: some View {
        DetailCard(title: match.isFriends ? "Eure Freundschaft" : "Euer Tandem", systemImage: "link") {
            HStack(spacing: -12) {
                ProfileAvatar(profile: me, size: 52)
                    .overlay(Circle().strokeBorder(Theme.surface, lineWidth: 3))
                ProfileAvatar(profile: partner, size: 52)
                    .overlay(Circle().strokeBorder(Theme.surface, lineWidth: 3))
            }
            VStack(alignment: .leading, spacing: 6) {
                if let matchedAt = match.matchedAt {
                    Label("Tandem seit \(matchedAt.formatted(.dateTime.day().month(.wide).year().locale(locale)))", systemImage: "calendar")
                }
                if let since = match.friendsSince {
                    Label("Freunde seit \(since.formatted(.dateTime.day().month(.wide).year().locale(locale)))", systemImage: "person.2.fill")
                        .foregroundStyle(Theme.fox)
                }
                if let stats, stats.total > 0 {
                    Label("\(stats.total) Nachrichten an \(stats.activeDays) \(stats.activeDays == 1 ? "Tag" : "Tagen")", systemImage: "bubble.left.and.bubble.right")
                    Label("Du: \(stats.mine) · \(partner.firstName): \(stats.theirs)", systemImage: "chart.bar.fill")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline.weight(.semibold))
        }
    }
}

/// Punkt + Text, grün wenn gerade online.
struct ActivityLabelStyle: LabelStyle {
    let isOnline: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon
                .font(.system(size: 7))
                .foregroundStyle(isOnline ? Theme.success : Theme.sun)
            configuration.title
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(.black.opacity(0.35)))
    }
}

/// Runder Aktionsknopf mit 3D-Kante (✕ / ✓ beim Entdecken).
struct RoundActionButton: View {
    let systemImage: String
    let color: Color
    var size: CGFloat = 60
    var filled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.4, weight: .heavy))
                .foregroundStyle(filled ? .white : color)
                .frame(width: size, height: size)
        }
        .buttonStyle(RoundChunkyStyle(color: color, filled: filled))
    }
}

private struct RoundChunkyStyle: ButtonStyle {
    let color: Color
    let filled: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .background(Circle().fill(filled ? color : Theme.surface))
            .overlay(Circle().strokeBorder(filled ? color.edge : Theme.surfaceEdge, lineWidth: 2))
            .offset(y: pressed ? Theme.edgeDepth : 0)
            .background(Circle().fill(filled ? color.edge : Theme.surfaceEdge).offset(y: Theme.edgeDepth))
            .padding(.bottom, Theme.edgeDepth)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(.spring(response: 0.16, dampingFraction: 0.65), value: pressed)
            .onChange(of: pressed) { _, isPressed in
                if isPressed { Haptics.tap() }
            }
    }
}

// MARK: - Anfrage mit Nachricht

/// „Kompliment" wie bei Bumble: eine kurze Nachricht zur Tandem-Anfrage.
struct LikeNoteSheet: View {
    let profile: CommunityProfile
    let onSend: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var blocked = false

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ProfileAvatar(profile: profile, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Anfrage an \(profile.firstName)")
                            .font(.headline)
                        Text("Mit ein paar Worten fällst du auf — z. B. eine Frage zu einem Prompt.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                TextField("Deine Nachricht …", text: $text, axis: .vertical)
                    .lineLimit(3...5)
                    .padding(12)
                    .background(ComicPanel(radius: 14))
                    .onChange(of: text) { _, value in
                        if value.count > ProfileLimits.noteLength {
                            text = String(value.prefix(ProfileLimits.noteLength))
                        }
                    }
                HStack {
                    if blocked {
                        Text("Bitte formuliere das freundlicher.")
                            .font(.caption)
                            .foregroundStyle(Theme.danger)
                    }
                    Spacer()
                    Text("\(text.count)/\(ProfileLimits.noteLength)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Button {
                    guard ContentFilter.isAcceptable(trimmed) else {
                        blocked = true
                        return
                    }
                    onSend(trimmed)
                    dismiss()
                } label: {
                    Label("Anfrage senden", systemImage: "paperplane.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.chunky(Theme.success))
                .disabled(trimmed.isEmpty)
                Spacer()
            }
            .padding(20)
            .background(Theme.background)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
            }
        }
    }
}
