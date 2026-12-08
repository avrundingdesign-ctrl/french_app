import SwiftUI

/// Ziele innerhalb der Community-Navigation.
enum CommunityRoute: Hashable {
    case chat(String)
    case myProfile
    case blocked
}

enum CommunitySection: Int, CaseIterable, Identifiable {
    case discover, likes, chats, friends

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .discover: return "Entdecken"
        case .likes: return "Likes"
        case .chats: return "Chats"
        case .friends: return "Freunde"
        }
    }

    var icon: String {
        switch self {
        case .discover: return "rectangle.stack.fill"
        case .likes: return "heart.fill"
        case .chats: return "bubble.left.and.bubble.right.fill"
        case .friends: return "person.2.fill"
        }
    }
}

/// Hauptansicht der Community: Entdecken, Likes, Chats und Freunde.
struct CommunityHomeView: View {
    let store: CommunityStore
    let onProfileDeleted: () -> Void

    @State private var section: CommunitySection = DevFlags.communitySection ?? .discover
    @State private var path: [CommunityRoute] = []
    @State private var showFilters = false
    @State private var showEditor = false
    @State private var profileSheet: CommunityProfile?
    @State private var confetti = 0
    @State private var toast: String?
    @State private var appliedDevFlags = false

    /// Zeigt diese App den KI-Partner überhaupt? Nur auf Geräten, die Apple
    /// Intelligence grundsätzlich können — Tandem mit echten Menschen
    /// funktioniert überall vollständig.
    private var showsAIPartner: Bool {
        store.isDemo || AppleAIPartnerService.availability.isPossibleOnThisDevice
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                CommunitySectionBar(selection: $section, badges: badges)
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .padding(.bottom, 4)
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Theme.background)
            .navigationTitle("Tandem")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .navigationDestination(for: CommunityRoute.self) { route in
                switch route {
                case .chat(let matchID):
                    ChatView(store: store, matchID: matchID)
                case .myProfile:
                    MyTandemProfileView(
                        store: store,
                        onEdit: { showEditor = true },
                        onShowFilters: { showFilters = true }
                    )
                case .blocked:
                    BlockedProfilesView(store: store)
                }
            }
        }
        .overlay(alignment: .top) { toastView }
        .overlay {
            ConfettiView(trigger: confetti)
                .ignoresSafeArea()
        }
        .fullScreenCover(item: Binding(get: { store.celebration }, set: { store.celebration = $0 })) { match in
            MatchCelebrationView(store: store, match: match) { match in
                openChat(match)
            }
        }
        .sheet(isPresented: $showFilters) {
            DiscoveryFilterSheet(store: store)
        }
        .sheet(isPresented: $showEditor) {
            ProfileEditorView(store: store, onDeleted: onProfileDeleted)
        }
        .sheet(item: $profileSheet) { profile in
            ProfileDetailView(store: store, profile: profile) { match in
                profileSheet = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { openChat(match) }
            }
        }
        .onChange(of: store.friendCelebration) { _, match in
            guard let match else { return }
            confetti += 1
            let name = store.partner(for: match)?.firstName ?? "ihr"
            showToast("🎉 Du und \(name) seid jetzt Freunde!")
            store.friendCelebration = nil
        }
        .task {
            await store.reload()
            applyDevFlags()
            // Im Hintergrund frisch halten: neue Likes, Antworten, Freundschaften.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(store.isDemo ? 5 : 30))
                await store.reload()
            }
        }
    }

    private var badges: [CommunitySection: Int] {
        [
            .likes: store.incomingRequests.count,
            .chats: store.unreadCount + store.newMatches.count,
            .friends: store.incomingFriendRequests.count,
        ]
    }

    @ViewBuilder
    private var content: some View {
        switch section {
        case .discover:
            DiscoverView(store: store, showsAIPartner: showsAIPartner) { showFilters = true }
        case .likes:
            LikesView(store: store)
        case .chats:
            ConversationsView(store: store, showsAIPartner: showsAIPartner, openChat: openChat)
        case .friends:
            FriendsView(store: store, openChat: openChat)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if store.isDemo {
            ToolbarItem(placement: .topBarLeading) {
                Text("DEMO")
                    .font(.caption2.bold())
                    .fixedSize()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.warning, in: Capsule())
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if section == .discover {
                Button {
                    showFilters = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .overlay(alignment: .topTrailing) {
                            if store.filter.activeCount > 0 {
                                Text("\(store.filter.activeCount)")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundStyle(.white)
                                    .frame(width: 15, height: 15)
                                    .background(Circle().fill(Theme.danger))
                                    .offset(x: 8, y: -7)
                            }
                        }
                }
                .accessibilityLabel("Filter")
            }
            Button {
                path.append(.myProfile)
            } label: {
                ProfileAvatar(profile: store.me, size: 30)
                    .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 2))
            }
            .accessibilityLabel("Mein Profil")
        }
    }

    @ViewBuilder
    private var toastView: some View {
        if let toast {
            Text(toast)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Capsule().fill(Theme.fox))
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.spring) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            withAnimation(.easeOut) { if toast == text { toast = nil } }
        }
    }

    private func openChat(_ match: TandemMatch) {
        section = .chats
        path = [.chat(match.id)]
    }

    /// Dev-Flags für Screenshots ohne Tippen.
    private func applyDevFlags() {
        guard !appliedDevFlags else { return }
        appliedDevFlags = true
        if let partnerID = DevFlags.value(after: "--community-open-chat"),
           let match = store.match(with: partnerID), match.status == .accepted {
            openChat(match)
        }
        if let partnerID = DevFlags.value(after: "--community-open-profile") {
            profileSheet = store.profiles[partnerID] ?? store.candidates.first { $0.id == partnerID }
        }
        if DevFlags.has("--community-my-profile") { path = [.myProfile] }
        if DevFlags.has("--community-editor") { showEditor = true }
        if DevFlags.has("--community-filters") { showFilters = true }
        if DevFlags.has("--community-match"), let first = store.tandems.first {
            store.celebration = first
        }
    }
}

/// Reiter-Leiste der Community mit Zähl-Badges.
struct CommunitySectionBar: View {
    @Binding var selection: CommunitySection
    let badges: [CommunitySection: Int]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(CommunitySection.allCases) { section in
                let isSelected = selection == section
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selection = section }
                    Haptics.tap()
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: section.icon)
                            .font(.system(size: 16, weight: .bold))
                        Text(section.title)
                            .font(.caption2.weight(.heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? .white : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? Theme.accent : Theme.surface)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isSelected ? Theme.accent.edge : Theme.surfaceEdge, lineWidth: 1.5)
                    }
                    .overlay(alignment: .topTrailing) {
                        if let count = badges[section], count > 0 {
                            Text(count > 9 ? "9+" : "\(count)")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 17, minHeight: 17)
                                .background(Capsule().fill(Theme.danger))
                                .offset(x: 3, y: -5)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(section.title)
            }
        }
    }
}

/// Startargumente für Screenshots und Tests.
enum DevFlags {
    static var arguments: [String] { ProcessInfo.processInfo.arguments }

    static func has(_ flag: String) -> Bool { arguments.contains(flag) }

    static func value(after flag: String) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    static var communitySection: CommunitySection? {
        value(after: "--community-section").flatMap(Int.init).flatMap(CommunitySection.init(rawValue:))
    }
}
