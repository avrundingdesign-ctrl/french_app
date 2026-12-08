import SwiftUI

/// Tandem-Chat: Du schreibst und liest in deiner Lernsprache.
/// Nachrichten des Partners (in seiner Lernsprache = deiner Muttersprache)
/// werden on-device übersetzt — das Original ist per Tipp einsehbar.
///
/// Der Verlauf liegt dauerhaft im lokalen `ChatArchive` und öffnet sofort;
/// vom Server kommen nur die Nachrichten seit der letzten bekannten.
struct ChatView: View {
    let store: CommunityStore
    let matchID: String

    @Environment(\.dismiss) private var dismiss
    @State private var messages: [ChatMessage] = []
    @State private var translations: [String: String] = [:]
    /// Nachrichten, die gerade in der *anderen* als ihrer Standardsprache
    /// angezeigt werden.
    @State private var flipped: Set<String> = []
    /// Angetippt und noch nicht übersetzt — nur diese werden on demand geholt.
    @State private var requested: Set<String> = []
    @State private var translating: Set<String> = []
    @State private var unavailable: Set<String> = []
    @State private var input = ""
    @State private var sending = false
    @State private var loaded = false
    @State private var showProfile = false
    @State private var showReportSheet = false
    @State private var confirmBlock = false
    @State private var confirmEnd = false
    @State private var confirmUnfriend = false
    @State private var showFilterWarning = false
    @State private var errorMessage: String?
    @State private var suggestionDismissedAt: Int?
    @State private var tick = 0

    private let refreshTimer = Timer.publish(every: 4, on: .main, in: .common).autoconnect()

    private var profile: CommunityProfile { store.me }
    private var match: TandemMatch? { store.match(id: matchID) }
    private var partner: CommunityProfile? { match.flatMap(store.partner(for:)) }

    /// Rückfallebene fürs Übersetzen, wenn Apple Translation nicht kann.
    /// `nil` auf Geräten ohne Apple Intelligence — dort bleibt es beim
    /// Original mit Hinweis, statt fremden Text aus dem Haus zu geben.
    private var aiService: AIPartnerService? {
        if store.isDemo { return MockAIPartnerService() }
        return AppleAIPartnerService.isAvailable ? AppleAIPartnerService() : nil
    }

    var body: some View {
        Group {
            if let match, let partner {
                chat(match: match, partner: partner)
            } else {
                CommunityEmptyState(
                    mood: .oops,
                    title: "Dieses Tandem gibt es nicht mehr",
                    text: "Es wurde beendet. Unter „Entdecken“ findest du neue Partner."
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background)
            }
        }
        .task { await initialLoad() }
        .onReceive(refreshTimer) { _ in
            tick += 1
            Task {
                await refresh()
                // Freundschaftsstand seltener abgleichen als Nachrichten.
                if tick % 3 == 0 { await store.refreshRelationships() }
            }
        }
    }

    private func chat(match: TandemMatch, partner: CommunityProfile) -> some View {
        VStack(spacing: 0) {
            languageBanner(partner: partner)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ChatIntroCard(
                            match: match,
                            me: profile,
                            partner: partner,
                            compatibility: store.compatibility(with: partner),
                            showsStarter: messages.count < 6
                        )
                        .onTapGesture { showProfile = true }

                        ForEach(ChatTimeline.days(messages)) { day in
                            DaySeparator(text: ChatTimeline.label(for: day.date))
                            ForEach(day.messages) { message in
                                bubble(message)
                                    .id(message.id)
                            }
                        }

                        friendshipBanner(match: match, partner: partner)

                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.count) {
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
                .onChange(of: loaded) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }

            inputBar
        }
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button {
                    showProfile = true
                } label: {
                    ChatTitle(partner: partner, isFriend: match.isFriends)
                }
                .buttonStyle(.plain)
            }
            ToolbarItem(placement: .topBarTrailing) {
                menu(match: match)
            }
        }
        // Automatisch: Partner-Nachrichten in meine Lernsprache (Immersion).
        .background {
            ChatTranslationBridge(
                messages: messages,
                viewer: profile,
                translations: $translations,
                onUnavailable: translateWithAI
            )
        }
        // Auf Anfrage: alles in meiner Lernsprache Geschriebene — also meine
        // eigenen Nachrichten — in meine Muttersprache. Nur angetippte, damit
        // nicht prophylaktisch der ganze Verlauf doppelt übersetzt wird.
        .background {
            TranslationBridge(
                requests: messages
                    .filter {
                        requested.contains($0.id)
                            && !ChatDisplay.needsTranslation($0, for: profile)
                    }
                    .map { TranslationRequest(id: $0.id, text: $0.text) },
                source: profile.learningLanguage,
                target: profile.nativeLanguage,
                translations: $translations,
                onUnavailable: translateWithAI
            )
        }
        .sheet(isPresented: $showProfile) {
            ProfileDetailView(store: store, profile: partner)
        }
        .sheet(isPresented: $showReportSheet) {
            ReportSheetView(service: store.service, reporter: profile, reported: partner, matchID: match.id)
        }
        .confirmationDialog(
            "\(partner.firstName) blockieren?",
            isPresented: $confirmBlock,
            titleVisibility: .visible
        ) {
            Button("Blockieren", role: .destructive) { blockPartner(partner) }
        } message: {
            Text("Das Tandem wird beendet, der Verlauf gelöscht und ihr seht euch nicht mehr.")
        }
        .confirmationDialog(
            "Tandem mit \(partner.firstName) beenden?",
            isPresented: $confirmEnd,
            titleVisibility: .visible
        ) {
            Button("Tandem beenden", role: .destructive) { endTandem(match) }
        } message: {
            Text(match.isFriends
                ? "Damit endet auch eure Freundschaft, und der Verlauf wird für beide gelöscht."
                : "Der Nachrichtenverlauf wird für beide Seiten gelöscht.")
        }
        .confirmationDialog(
            "Freundschaft mit \(partner.firstName) beenden?",
            isPresented: $confirmUnfriend,
            titleVisibility: .visible
        ) {
            Button("Freundschaft beenden", role: .destructive) {
                Task { await store.removeFriendship(match) }
            }
        } message: {
            Text("Ihr bleibt Tandem-Partner, euer Verlauf bleibt erhalten.")
        }
        .alert("Nachricht nicht gesendet", isPresented: $showFilterWarning) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Deine Nachricht enthält Wörter, die hier nicht erlaubt sind. Bitte formuliere sie um.")
        }
        .alert("Fehler", isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func menu(match: TandemMatch) -> some View {
        Menu {
            Button {
                showProfile = true
            } label: {
                Label("Profil ansehen", systemImage: "person.crop.circle")
            }
            switch match.friendship(for: profile.id) {
            case .none:
                Button {
                    Task { await store.requestFriendship(match) }
                } label: {
                    Label("Freundschaft anfragen", systemImage: "person.badge.plus")
                }
            case .sent:
                Button {
                    Task { await store.removeFriendship(match) }
                } label: {
                    Label("Freundschaftsanfrage zurückziehen", systemImage: "person.badge.minus")
                }
            case .received:
                Button {
                    Task { await store.requestFriendship(match) }
                } label: {
                    Label("Freundschaft annehmen", systemImage: "person.2.fill")
                }
            case .friends:
                Button(role: .destructive) {
                    confirmUnfriend = true
                } label: {
                    Label("Freundschaft beenden …", systemImage: "person.2.slash")
                }
            }
            Divider()
            Button {
                showReportSheet = true
            } label: {
                Label("Melden …", systemImage: "flag")
            }
            Button {
                confirmEnd = true
            } label: {
                Label("Tandem beenden …", systemImage: "xmark.bin")
            }
            Button(role: .destructive) {
                confirmBlock = true
            } label: {
                Label("Blockieren …", systemImage: "hand.raised")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    private func languageBanner(partner: CommunityProfile) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "globe")
                .font(.caption)
            Text("Du schreibst auf \(profile.learningLanguage.label) — \(partner.firstName) liest alles auf \(partner.learningLanguage.label).")
                .font(.caption)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(.regularMaterial)
    }

    // MARK: - Freundschaft

    @ViewBuilder
    private func friendshipBanner(match: TandemMatch, partner: CommunityProfile) -> some View {
        switch match.friendship(for: profile.id) {
        case .none:
            if FriendshipSuggestion.shouldSuggest(
                match: match,
                messages: messages,
                viewerID: profile.id,
                dismissedAtCount: suggestionDismissedAt
            ) {
                FriendshipPromptCard(
                    title: "Ihr versteht euch gut!",
                    text: "Möchtest du mit \(partner.firstName) befreundet sein? Freunde bleiben dauerhaft verbunden — auch wenn das Lernen mal Pause macht.",
                    primary: "Freund werden",
                    secondary: "Später",
                    onPrimary: { Task { await store.requestFriendship(match) } },
                    onSecondary: {
                        store.friendshipPrefs.dismissSuggestion(matchID: match.id, atCount: messages.count)
                        withAnimation { suggestionDismissedAt = messages.count }
                    }
                )
                .bounceIn()
            }
        case .received(let date):
            if !store.friendshipPrefs.isDeclined(matchID: match.id, requestDate: date) {
                FriendshipPromptCard(
                    title: "\(partner.firstName) möchte mit dir befreundet sein",
                    text: "Als Freunde seht ihr euch dauerhaft in eurer Freundesliste — mit eurem ganzen Verlauf.",
                    primary: "Annehmen",
                    secondary: "Später",
                    onPrimary: { Task { await store.requestFriendship(match) } },
                    onSecondary: { withAnimation { store.declineFriendRequest(match) } }
                )
                .bounceIn()
            }
        case .sent:
            Label("Freundschaftsanfrage gesendet — \(partner.firstName) entscheidet noch", systemImage: "clock")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.surface))
        case .friends:
            EmptyView()
        }
    }

    // MARK: - Laden & Senden

    private func initialLoad() async {
        guard let match else { return }
        messages = await store.archive.messages(matchID: match.id)
        suggestionDismissedAt = store.friendshipPrefs.suggestionDismissedAtCount(matchID: match.id)
        loaded = true
        await refresh()
    }

    private func refresh() async {
        guard let match else { return }
        // Etwas Überlappung, falls Uhren der Geräte nicht exakt gleich gehen —
        // Dubletten fängt das Zusammenführen per ID ab.
        let since = messages.last.map { $0.sentAt.addingTimeInterval(-300) }
        guard let incoming = try? await store.service.messages(for: match, since: since) else { return }
        let merged = await store.archive.merge(incoming, match: match, partner: partner)
        if merged != messages { messages = merged }
        if let last = merged.last {
            store.markRead(match, at: last.sentAt)
            store.noteLatest(last)
        }
    }

    private func blockPartner(_ partner: CommunityProfile) {
        Task {
            do {
                try await store.block(partner.id)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func endTandem(_ match: TandemMatch) {
        Task {
            do {
                try await store.endMatch(match)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Nachrichten-Blase

    @ViewBuilder
    private func bubble(_ message: ChatMessage) -> some View {
        let isMine = message.senderProfileID == profile.id
        let translated = isShowingTranslation(message)

        VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                Text(translated ? (translations[message.id] ?? message.text) : message.text)
                translationFooter(for: message, showsTranslation: translated)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                isMine ? Theme.accent : Theme.surface,
                in: RoundedRectangle(cornerRadius: 16)
            )
            .foregroundStyle(isMine ? .white : .primary)
            .contentShape(RoundedRectangle(cornerRadius: 16))
            .onTapGesture { toggleTranslation(message) }
            .contextMenu {
                Button {
                    UIPasteboard.general.string = message.text
                } label: {
                    Label("Kopieren", systemImage: "doc.on.doc")
                }
            }

            Text(message.sentAt.formatted(date: .omitted, time: .shortened))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
        .padding(isMine ? .leading : .trailing, 48)
    }

    /// Partner-Nachrichten zeigen standardmäßig die Übersetzung (Immersion),
    /// alles in meiner Lernsprache Geschriebene das Original. `flipped` kehrt
    /// das jeweils um.
    private func isShowingTranslation(_ message: ChatMessage) -> Bool {
        guard translations[message.id] != nil else { return false }
        let defaultsToTranslation = ChatDisplay.needsTranslation(message, for: profile)
        return flipped.contains(message.id) ? !defaultsToTranslation : defaultsToTranslation
    }

    /// Dauerhaft sichtbar — vorher war nicht erkennbar, dass Blasen antippbar
    /// sind, weil der Hinweis erst *nach* erfolgreicher Übersetzung erschien.
    @ViewBuilder
    private func translationFooter(for message: ChatMessage, showsTranslation: Bool) -> some View {
        if translating.contains(message.id) {
            Label("Übersetze …", systemImage: "globe")
                .font(.caption2)
                .opacity(0.7)
        } else if unavailable.contains(message.id) {
            Label(
                TranslationBridge.isSupported
                    ? "Übersetzung nicht verfügbar"
                    : "Übersetzung ab iOS 18",
                systemImage: "info.circle"
            )
            .font(.caption2)
            .opacity(0.7)
        } else if showsTranslation {
            Label("Original zeigen", systemImage: "globe")
                .font(.caption2)
                .opacity(0.7)
        } else {
            Label(
                translations[message.id] != nil ? "Übersetzung zeigen" : "Übersetzen",
                systemImage: "globe"
            )
            .font(.caption2)
            .opacity(0.7)
        }
    }

    // MARK: - Übersetzen

    private func toggleTranslation(_ message: ChatMessage) {
        if translations[message.id] != nil {
            if flipped.contains(message.id) {
                flipped.remove(message.id)
            } else {
                flipped.insert(message.id)
            }
            return
        }
        guard !translating.contains(message.id) else { return }

        // Damit die Übersetzung nach dem Eintreffen auch zu sehen ist: Bei
        // eigenen Nachrichten muss umgeschaltet werden, bei Partner-
        // Nachrichten ist sie ohnehin die Standardanzeige.
        if !ChatDisplay.needsTranslation(message, for: profile) {
            flipped.insert(message.id)
        }

        if unavailable.contains(message.id) || !TranslationBridge.isSupported {
            // On-device hat schon abgewinkt → direkt zur KI.
            unavailable.remove(message.id)
            translateWithAI([TranslationRequest(id: message.id, text: message.text)])
        } else {
            requested.insert(message.id)
        }
    }

    /// Rückfallebene, wenn Apple Translation nicht kann (iOS 17, oder das
    /// Sprachmodell ist nicht geladen).
    ///
    /// Ohne Dienst wird nicht übersetzt: Die betroffenen Nachrichten landen
    /// direkt in `unavailable` und zeigen den Hinweis, statt auf einen
    /// Fernzugang auszuweichen.
    private func translateWithAI(_ open: [TranslationRequest]) {
        guard let aiService else {
            for request in open { unavailable.insert(request.id) }
            return
        }
        for request in open where !translating.contains(request.id) {
            guard let message = messages.first(where: { $0.id == request.id }) else { continue }
            let target = ChatDisplay.translationTarget(for: message, viewer: profile)
            translating.insert(request.id)
            Task {
                do {
                    translations[request.id] = try await aiService.translate(
                        request.text,
                        from: message.language,
                        to: target
                    )
                } catch {
                    unavailable.insert(request.id)
                }
                translating.remove(request.id)
            }
        }
    }

    // MARK: - Eingabe

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField(
                "Auf \(profile.learningLanguage.label) schreiben …",
                text: $input,
                axis: .vertical
            )
            .lineLimit(1...4)
            .textFieldStyle(.roundedBorder)
            .onSubmit(send)

            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(canSend ? Theme.accent : Color.secondary)
            }
            .disabled(!canSend)
        }
        .padding(12)
        .background(.regularMaterial)
    }

    private var canSend: Bool {
        !sending && match != nil && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending, let match else { return }
        guard ContentFilter.isAcceptable(text) else {
            showFilterWarning = true
            return
        }
        sending = true
        input = ""
        Task {
            do {
                let message = try await store.service.send(
                    text: text,
                    language: profile.learningLanguage,
                    in: match,
                    from: profile
                )
                messages = await store.archive.merge([message], match: match, partner: partner)
                store.markRead(match, at: message.sentAt)
                store.noteLatest(message)
                SoundFX.play(.pop)
            } catch {
                input = text
                errorMessage = error.localizedDescription
            }
            sending = false
        }
    }
}

// MARK: - Bausteine

/// Kopfzeile des Chats: Bild, Name, Freundes-Abzeichen, Aktivität.
private struct ChatTitle: View {
    let partner: CommunityProfile
    let isFriend: Bool

    var body: some View {
        HStack(spacing: 8) {
            ProfileAvatar(profile: partner, size: 32, showsOnline: true)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(partner.firstName)
                        .font(.headline)
                    if isFriend { FriendBadge(compact: true) }
                }
                if let activity = ActivityLabel.text(partner.lastActiveAt) {
                    Text(activity)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Kopf jedes Verlaufs: seit wann ihr verbunden seid, was euch verbindet,
/// und — solange der Chat jung ist — ein Gesprächsstarter aus dem Profil.
private struct ChatIntroCard: View {
    let match: TandemMatch
    let me: CommunityProfile
    let partner: CommunityProfile
    let compatibility: Compatibility
    let showsStarter: Bool

    private let locale = Locale(identifier: "de_DE")

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: -14) {
                ProfileAvatar(profile: me, size: 56)
                    .overlay(Circle().strokeBorder(Theme.surface, lineWidth: 3))
                ProfileAvatar(profile: partner, size: 56)
                    .overlay(Circle().strokeBorder(Theme.surface, lineWidth: 3))
            }
            if let matchedAt = match.matchedAt {
                Text("Ihr seid seit \(matchedAt.formatted(.dateTime.day().month(.wide).year().locale(locale))) ein Tandem")
                    .font(.subheadline.weight(.bold))
            }
            if let since = match.friendsSince {
                Label("Freunde seit \(since.formatted(.dateTime.day().month(.wide).locale(locale)))", systemImage: "person.2.fill")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Theme.fox)
            }
            if !compatibility.sharedInterests.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(compatibility.sharedInterests, id: \.self) { key in
                        Text(InterestCatalog.chipText(for: key))
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Theme.success.opacity(0.15)))
                    }
                }
            }
            if let note = match.note {
                let author = match.requesterID == me.id ? "Du" : partner.firstName
                Text("\(author) zur Anfrage: „\(note)“")
                    .font(.caption)
                    .italic()
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if showsStarter, let prompt = partner.details.prompts.first {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Gesprächsstarter", systemImage: "lightbulb.fill")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Theme.sun.edge)
                    Text(prompt.question)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(prompt.answer)
                        .font(.subheadline.weight(.semibold))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.sun.opacity(0.15)))
            }
            Text("Tippe hier für \(partner.firstName)s Profil")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(ComicPanel(radius: Theme.tileRadius))
        .padding(.bottom, 8)
    }
}

private struct DaySeparator: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Capsule().fill(Theme.surface))
            .overlay(Capsule().strokeBorder(Theme.surfaceEdge, lineWidth: 1))
            .padding(.vertical, 4)
    }
}

private struct FriendshipPromptCard: View {
    let title: String
    let text: String
    let primary: String
    let secondary: String
    let onPrimary: () -> Void
    let onSecondary: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                FoxView(mood: .happy, size: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                    Text(text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button(action: onSecondary) {
                    Text(secondary).frame(maxWidth: .infinity)
                }
                .buttonStyle(.chunkyOutlined())
                Button(action: onPrimary) {
                    Label(primary, systemImage: "person.2.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.chunky(Theme.fox))
            }
        }
        .padding(14)
        .background(ComicPanel(fill: Theme.fox.opacity(0.1), edge: Theme.fox.opacity(0.45)))
        .padding(.top, 6)
    }
}

// MARK: - Melde-Formular

/// Meldung eines Profils (Guideline 1.2): Grund wählen, optional Details —
/// geht als Report-Record an den Betreiber, nicht an den Gemeldeten.
struct ReportSheetView: View {
    let service: CommunityService
    let reporter: CommunityProfile
    let reported: CommunityProfile
    var matchID: String?

    @Environment(\.dismiss) private var dismiss
    @State private var reason: ReportReason = .inappropriate
    @State private var details = ""
    @State private var sending = false
    @State private var sent = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Grund") {
                    Picker("Grund", selection: $reason) {
                        ForEach(ReportReason.allCases) { reason in
                            Text(reason.rawValue).tag(reason)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    TextField("Was ist passiert? (optional)", text: $details, axis: .vertical)
                        .lineLimit(3...6)
                } footer: {
                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(Theme.danger)
                    } else {
                        Text("Deine Meldung geht an das FrenchApp-Team und wird zeitnah geprüft. \(reported.displayName) erfährt nichts davon.")
                    }
                }
            }
            .themedList()
            .navigationTitle("\(reported.displayName) melden")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Senden") { submit() }
                        .disabled(sending)
                }
            }
            .alert("Danke für deine Meldung", isPresented: $sent) {
                Button("OK") { dismiss() }
            } message: {
                Text("Wir schauen uns das an.")
            }
        }
    }

    private func submit() {
        sending = true
        errorMessage = nil
        Task {
            do {
                try await service.report(
                    profileID: reported.id,
                    matchID: matchID,
                    reason: reason,
                    details: details.trimmingCharacters(in: .whitespacesAndNewlines),
                    by: reporter
                )
                sent = true
            } catch {
                errorMessage = error.localizedDescription
            }
            sending = false
        }
    }
}
