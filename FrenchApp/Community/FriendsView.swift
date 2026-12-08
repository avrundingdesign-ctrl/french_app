import SwiftUI

/// Freunde: Aus einem Tandem wird eine Freundschaft, wenn beide es wollen.
/// Freunde bleiben dauerhaft verbunden — mit Verlauf, Profil und Statistik.
struct FriendsView: View {
    let store: CommunityStore
    let openChat: (TandemMatch) -> Void

    @State private var detail: CommunityProfile?

    var body: some View {
        let requests = store.incomingFriendRequests
        let friends = store.friends
        let sent = store.sentFriendRequests
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !requests.isEmpty {
                    CommunitySectionTitle(text: "Freundschaftsanfragen", systemImage: "person.badge.plus")
                    ForEach(requests) { match in
                        if let partner = store.partner(for: match) {
                            requestRow(match, partner: partner)
                        }
                    }
                }

                if friends.isEmpty {
                    if store.hasLoaded { explainer }
                } else {
                    CommunitySectionTitle(text: "Deine Freunde (\(friends.count))", systemImage: "person.2.fill")
                        .padding(.top, requests.isEmpty ? 0 : 8)
                    ForEach(friends) { match in
                        if let partner = store.partner(for: match) {
                            friendRow(match, partner: partner)
                        }
                    }
                }

                if !sent.isEmpty {
                    CommunitySectionTitle(text: "Gesendet", systemImage: "clock")
                        .padding(.top, 8)
                    ForEach(sent) { match in
                        if let partner = store.partner(for: match) {
                            sentRow(match, partner: partner)
                        }
                    }
                }
            }
            .padding()
        }
        .refreshable { await store.reload() }
        .sheet(item: $detail) { profile in
            ProfileDetailView(store: store, profile: profile) { match in
                detail = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { openChat(match) }
            }
        }
    }

    private var explainer: some View {
        VStack(spacing: 14) {
            CommunityEmptyState(
                mood: .wave,
                title: "Aus Tandems werden Freunde",
                text: "Nach ein paar Nachrichten hin und her fragt dich die App, ob ihr Freunde werden wollt. Freunde bleiben verbunden, auch wenn das Lernen mal Pause macht."
            )
            VStack(alignment: .leading, spacing: 10) {
                Label("Wisch dich unter „Entdecken“ zu einem Tandem", systemImage: "1.circle.fill")
                Label("Unterhaltet euch — jeder in seiner Lernsprache", systemImage: "2.circle.fill")
                Label("Tippe im Chat auf „Freund werden“", systemImage: "3.circle.fill")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ComicPanel())
        }
    }

    private func requestRow(_ match: TandemMatch, partner: CommunityProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ProfileAvatar(profile: partner, size: 52, showsOnline: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(partner.nameAndAge)
                        .font(.headline)
                    Text("möchte mit dir befreundet sein")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .contentShape(Rectangle())
            .onTapGesture { detail = partner }
            HStack(spacing: 10) {
                Button {
                    withAnimation { store.declineFriendRequest(match) }
                } label: {
                    Text("Später").frame(maxWidth: .infinity)
                }
                .buttonStyle(.chunkyOutlined())
                Button {
                    Task { await store.requestFriendship(match) }
                } label: {
                    Label("Annehmen", systemImage: "person.2.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.chunky(Theme.fox))
            }
        }
        .padding(14)
        .background(ComicPanel(fill: Theme.fox.opacity(0.1), edge: Theme.fox.opacity(0.45)))
        .padding(.bottom, Theme.edgeDepth - 1)
    }

    private func friendRow(_ match: TandemMatch, partner: CommunityProfile) -> some View {
        HStack(spacing: 12) {
            ProfileAvatar(profile: partner, size: 56, showsOnline: true)
            VStack(alignment: .leading, spacing: 3) {
                Text(partner.nameAndAge)
                    .font(.body.weight(.bold))
                HStack(spacing: 6) {
                    LanguagePairBadge(profile: partner)
                        .font(.caption)
                    if !partner.details.city.isEmpty {
                        Text("· \(partner.details.city)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if let since = match.friendsSince {
                    Text("Freunde seit \(since.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "de_DE"))))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.fox)
                }
            }
            Spacer(minLength: 4)
            Button {
                openChat(match)
            } label: {
                Image(systemName: "bubble.left.fill")
                    .font(.headline)
                    .overlay(alignment: .topTrailing) {
                        if store.isUnread(match) {
                            Circle().fill(Theme.danger).frame(width: 9, height: 9).offset(x: 5, y: -4)
                        }
                    }
            }
            .buttonStyle(.chunky())
        }
        .padding(12)
        .background(ComicPanel(radius: Theme.tileRadius))
        .padding(.bottom, Theme.edgeDepth - 1)
        .contentShape(Rectangle())
        .onTapGesture { detail = partner }
    }

    private func sentRow(_ match: TandemMatch, partner: CommunityProfile) -> some View {
        HStack(spacing: 12) {
            ProfileAvatar(profile: partner, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(partner.firstName).font(.subheadline.weight(.semibold))
                Text("Freundschaft angefragt").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Zurückziehen") {
                Task { await store.removeFriendship(match) }
            }
            .font(.caption.weight(.bold))
            .buttonStyle(.chunkyGhost(Theme.danger))
        }
        .padding(10)
        .background(ComicPanel(radius: Theme.tileRadius))
    }
}
