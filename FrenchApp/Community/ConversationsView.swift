import SwiftUI

/// Chats: oben die frischen Tandems als runde Leiste (wie bei Bumble),
/// darunter alle Gespräche — mit Suche über Namen und Nachrichtenverläufe.
struct ConversationsView: View {
    let store: CommunityStore
    let showsAIPartner: Bool
    let openChat: (TandemMatch) -> Void

    enum Filter: String, CaseIterable, Identifiable {
        case all = "Alle"
        case friends = "Freunde"
        case unread = "Ungelesen"
        var id: String { rawValue }
    }

    @State private var search = ""
    @State private var filter: Filter = .all
    @State private var hits: [(match: TandemMatch, message: ChatMessage)] = []
    @State private var detail: CommunityProfile?
    @State private var endTarget: TandemMatch?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                searchField
                if search.trimmingCharacters(in: .whitespaces).isEmpty {
                    overview
                } else {
                    searchResults
                }
            }
            .padding()
        }
        .refreshable { await store.reload() }
        .task(id: search) {
            try? await Task.sleep(for: .milliseconds(200))
            hits = await store.archive.search(search)
        }
        .sheet(item: $detail) { profile in
            ProfileDetailView(store: store, profile: profile)
        }
        .confirmationDialog(
            "Tandem beenden?",
            isPresented: .init(get: { endTarget != nil }, set: { if !$0 { endTarget = nil } }),
            titleVisibility: .visible
        ) {
            Button("Tandem beenden", role: .destructive) {
                if let endTarget { Task { try? await store.endMatch(endTarget) } }
            }
        } message: {
            Text("Der Verlauf wird für beide Seiten gelöscht — auch eine Freundschaft endet damit.")
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Namen oder Nachrichten suchen", text: $search)
                .textInputAutocapitalization(.never)
            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .background(ComicPanel(radius: 14))
    }

    // MARK: Übersicht

    @ViewBuilder
    private var overview: some View {
        let fresh = store.newMatches
        if !fresh.isEmpty {
            CommunitySectionTitle(text: "Neue Tandems", systemImage: "sparkles")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(fresh) { match in
                        if let partner = store.partner(for: match) {
                            Button {
                                openChat(match)
                            } label: {
                                VStack(spacing: 6) {
                                    ProfileAvatar(profile: partner, size: 68, showsOnline: true)
                                        .padding(3)
                                        .overlay(Circle().strokeBorder(Theme.fox, lineWidth: 3))
                                    Text(partner.firstName)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .frame(width: 80)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }

        if showsAIPartner { aiPartnerRow }

        HStack(spacing: 8) {
            ForEach(Filter.allCases) { option in
                SelectableChip(
                    text: label(for: option),
                    isSelected: filter == option
                ) { filter = option }
            }
        }

        let rows = filteredConversations
        if rows.isEmpty {
            if store.hasLoaded {
                CommunityEmptyState(
                    mood: .thinking,
                    title: emptyTitle,
                    text: emptyText
                )
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
            }
        } else {
            ForEach(rows) { match in
                conversationRow(match)
            }
        }
    }

    private func label(for option: Filter) -> String {
        switch option {
        case .all: return "Alle"
        case .friends: return "Freunde (\(store.friends.count))"
        case .unread:
            let count = store.unreadCount
            return count > 0 ? "Ungelesen (\(count))" : "Ungelesen"
        }
    }

    private var filteredConversations: [TandemMatch] {
        let base = store.conversations
        switch filter {
        case .all: return base
        case .friends: return base.filter(\.isFriends)
        case .unread: return base.filter(store.isUnread)
        }
    }

    private var emptyTitle: String {
        switch filter {
        case .all: return "Noch keine Gespräche"
        case .friends: return "Noch keine Freunde"
        case .unread: return "Alles gelesen"
        }
    }

    private var emptyText: String {
        switch filter {
        case .all:
            return store.newMatches.isEmpty
                ? "Wisch unter „Entdecken“ nach rechts — sobald es passt, könnt ihr hier schreiben."
                : "Schreib deinem neuen Tandem oben die erste Nachricht!"
        case .friends:
            return "Hattet ihr ein schönes Gespräch? Dann frag im Chat, ob ihr Freunde werden wollt."
        case .unread:
            return "Keine neuen Nachrichten."
        }
    }

    private func conversationRow(_ match: TandemMatch) -> some View {
        let partner = store.partner(for: match)
        let latest = store.latestMessages[match.id]
        let unread = store.isUnread(match)
        return Button {
            openChat(match)
        } label: {
            HStack(spacing: 12) {
                ProfileAvatar(profile: partner, size: 54, showsOnline: true)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(partner?.firstName ?? "Unbekannt")
                            .font(.body.weight(unread ? .heavy : .semibold))
                        if match.isFriends { FriendBadge(compact: true) }
                        if case .received = match.friendship(for: store.me.id) {
                            Image(systemName: "person.badge.plus")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.fox)
                        }
                    }
                    if let latest {
                        Text((latest.senderProfileID == store.me.id ? "Du: " : "") + latest.text)
                            .font(.subheadline)
                            .fontWeight(unread ? .semibold : .regular)
                            .foregroundStyle(unread ? .primary : .secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 6) {
                    if let latest {
                        Text(shortTime(latest.sentAt))
                            .font(.caption2)
                            .foregroundStyle(unread ? Theme.accent : .secondary)
                    }
                    if unread {
                        Circle().fill(Theme.accent).frame(width: 10, height: 10)
                    }
                }
            }
            .padding(12)
            .background(ComicPanel(radius: Theme.tileRadius))
            .padding(.bottom, Theme.edgeDepth - 1)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let partner {
                Button {
                    detail = partner
                } label: {
                    Label("Profil ansehen", systemImage: "person.crop.circle")
                }
            }
            Button(role: .destructive) {
                endTarget = match
            } label: {
                Label("Tandem beenden …", systemImage: "person.2.slash")
            }
        }
    }

    private func shortTime(_ date: Date) -> String {
        let calendar = Calendar.current
        let locale = Locale(identifier: "de_DE")
        if calendar.isDateInToday(date) {
            return date.formatted(.dateTime.hour().minute().locale(locale))
        }
        if calendar.isDateInYesterday(date) { return "Gestern" }
        if let days = calendar.dateComponents([.day], from: date, to: .now).day, days < 7 {
            return date.formatted(.dateTime.weekday(.abbreviated).locale(locale))
        }
        return date.formatted(.dateTime.day().month(.twoDigits).locale(locale))
    }

    // MARK: Suche

    @ViewBuilder
    private var searchResults: some View {
        let query = search.trimmingCharacters(in: .whitespaces)
        let people = store.tandems.filter {
            store.partner(for: $0)?.displayName.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        if !people.isEmpty {
            CommunitySectionTitle(text: "Personen", systemImage: "person.2")
            ForEach(people) { match in
                conversationRow(match)
            }
        }
        if !hits.isEmpty {
            CommunitySectionTitle(text: "Nachrichten", systemImage: "text.bubble")
            ForEach(hits, id: \.message.id) { hit in
                if let match = store.match(id: hit.match.id) {
                    Button {
                        openChat(match)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            ProfileAvatar(profile: store.partner(for: match), size: 40)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(hit.message.senderProfileID == store.me.id ? "Du" : (store.partner(for: match)?.firstName ?? ""))
                                        .font(.subheadline.weight(.bold))
                                    Spacer()
                                    Text(shortTime(hit.message.sentAt))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Text(hit.message.text)
                                    .font(.subheadline)
                                    .lineLimit(2)
                            }
                        }
                        .padding(12)
                        .background(ComicPanel(radius: Theme.tileRadius))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if people.isEmpty && hits.isEmpty {
            CommunityEmptyState(mood: .oops, title: "Nichts gefunden", text: "Weder ein Name noch eine Nachricht passt zu „\(query)“.")
        }
    }

    // MARK: KI-Partner

    private var aiPartnerRow: some View {
        let persona = AIPersona(language: store.me.learningLanguage, level: .a1)
        return NavigationLink {
            AIChatView(profile: store.me, isDemo: store.isDemo)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Theme.accent.opacity(0.15))
                    Image(systemName: "sparkles")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(persona.displayName)
                        .font(.body.weight(.semibold))
                    Text("KI-Partner · immer verfügbar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(ComicPanel(radius: Theme.tileRadius))
            .padding(.bottom, Theme.edgeDepth - 1)
        }
        .buttonStyle(.plain)
    }
}
