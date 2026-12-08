import SwiftUI

/// Das eigene Tandem-Profil: Profilstärke, Vorschau, Bearbeiten,
/// Statistik, Filter und blockierte Profile.
struct MyTandemProfileView: View {
    let store: CommunityStore
    let onEdit: () -> Void
    let onShowFilters: () -> Void

    @State private var showPreview = false
    @State private var stats: (sent: Int, received: Int) = (0, 0)

    private var me: CommunityProfile { store.me }

    var body: some View {
        let score = ProfileStrength.score(me)
        ScrollView {
            VStack(spacing: 16) {
                header(score: score)
                strengthCard(score: score)
                statsGrid
                settingsList
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Mein Profil")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPreview) {
            ProfileDetailView(store: store, profile: me, isPreview: true)
        }
        .task { stats = await store.messageStats() }
    }

    private func header(score: Int) -> some View {
        VStack(spacing: 10) {
            ZStack {
                ProgressRing(progress: Double(score) / 100, color: Theme.success, lineWidth: 6)
                    .frame(width: 128, height: 128)
                ProfileAvatar(profile: me, size: 112)
            }
            Text(me.nameAndAge)
                .font(.system(.title2, design: .rounded).weight(.heavy))
            LanguagePairBadge(profile: me)
            if !me.details.city.isEmpty || !me.details.jobTitle.isEmpty {
                Text([me.details.jobTitle, me.details.city].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Button(action: onEdit) {
                    Label("Bearbeiten", systemImage: "pencil").frame(maxWidth: .infinity)
                }
                .buttonStyle(.chunky())
                Button {
                    showPreview = true
                } label: {
                    Label("Vorschau", systemImage: "eye").frame(maxWidth: .infinity)
                }
                .buttonStyle(.chunkyOutlined())
            }
            .padding(.top, 4)
        }
    }

    private func strengthCard(score: Int) -> some View {
        let tips = ProfileStrength.tips(ProfileDraft(profile: me)).prefix(3)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Profilstärke")
                    .font(.headline)
                Spacer()
                Text("\(score) % · \(ProfileStrength.label(for: score))")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(score >= 70 ? Theme.success : Theme.warning)
            }
            ChunkyProgressBar(value: Double(score) / 100, color: score >= 70 ? Theme.success : Theme.warning, height: 12)
                .frame(height: 12)
            if tips.isEmpty {
                Text("Dein Profil ist komplett — so wirst du am ehesten gefunden.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(tips), id: \.text) { tip in
                    Button(action: onEdit) {
                        HStack {
                            Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                            Text(tip.text).foregroundStyle(.primary)
                            Spacer()
                            Text("+\(tip.points) %")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(Theme.success)
                        }
                        .font(.subheadline)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(ComicPanel())
    }

    private var statsGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            statTile(value: store.tandems.count, label: "Tandems", icon: "bubble.left.and.bubble.right.fill", color: Theme.accent)
            statTile(value: store.friends.count, label: "Freunde", icon: "person.2.fill", color: Theme.fox)
            statTile(value: stats.sent, label: "Nachrichten geschrieben", icon: "paperplane.fill", color: Theme.success)
            statTile(value: store.incomingRequests.count, label: "Offene Likes", icon: "heart.fill", color: Theme.danger)
        }
    }

    private func statTile(value: Int, label: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).foregroundStyle(color)
            Text("\(value)")
                .font(.system(.title, design: .rounded).weight(.heavy))
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ComicPanel(radius: Theme.tileRadius))
    }

    private var settingsList: some View {
        VStack(spacing: 0) {
            Button(action: onShowFilters) {
                settingsRow(
                    icon: "slider.horizontal.3",
                    title: "Entdecken-Filter",
                    detail: store.filter.activeCount > 0 ? "\(store.filter.activeCount) aktiv" : "Keine"
                )
            }
            Divider().padding(.leading, 48)
            NavigationLink(value: CommunityRoute.blocked) {
                settingsRow(icon: "hand.raised.fill", title: "Blockierte Profile", detail: "\(store.blockedByMe.count)")
            }
            Divider().padding(.leading, 48)
            Link(destination: URL(string: "https://trin.studio/datenschutz.html")!) {
                settingsRow(icon: "lock.shield.fill", title: "Datenschutz", detail: "")
            }
        }
        .buttonStyle(.plain)
        .background(ComicPanel(radius: Theme.tileRadius))
    }

    private func settingsRow(icon: String, title: String, detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .foregroundStyle(Theme.accent)
                .frame(width: 22)
            Text(title).foregroundStyle(.primary)
            Spacer()
            Text(detail).foregroundStyle(.secondary)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .contentShape(Rectangle())
    }
}

/// Verwaltung blockierter Profile — Entblocken macht sie wieder auffindbar.
struct BlockedProfilesView: View {
    let store: CommunityStore
    @State private var blocked: [CommunityProfile] = []
    @State private var loaded = false

    var body: some View {
        List {
            if blocked.isEmpty && loaded {
                Text("Du hast niemanden blockiert.")
                    .foregroundStyle(.secondary)
            }
            ForEach(blocked) { profile in
                HStack(spacing: 12) {
                    ProfileAvatar(profile: profile, size: 40)
                    Text(profile.displayName)
                    Spacer()
                    Button("Entblocken") {
                        Task {
                            await store.unblock(profile.id)
                            blocked.removeAll { $0.id == profile.id }
                        }
                    }
                    .buttonStyle(.chunkyOutlined())
                    .font(.caption.weight(.bold))
                }
            }
        }
        .themedList()
        .navigationTitle("Blockierte Profile")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            blocked = await store.blockedProfiles()
            loaded = true
        }
    }
}
